<#
  Сбор доказательств для протокола (Приложение Б) по тестам и статическому анализу.

  Запуск из корня проекта:
    powershell -NoProfile -ExecutionPolicy Bypass -File .\lab-scripts\quality-report.ps1 -Stage before
    powershell -NoProfile -ExecutionPolicy Bypass -File .\lab-scripts\quality-report.ps1 -Stage after

  before - исходное состояние (до исправлений):
           1) mvn -B -ntp clean test                     -> какие тесты падают;
           2) mvn ... compile checkstyle:checkstyle pmd:pmd spotbugs:spotbugs -> исходные отчёты.
  after  - после исправлений:
           mvn -B -ntp -Pquality-gate clean verify       -> тесты + все три анализатора.

  Результат: папка lab-evidence\ с журналами Maven, копиями XML/HTML-отчётов,
  файлами stage-<before|after>.md и сводным protocol-draft.md.
  Скрипт ничего не меняет в коде и конфигурации анализаторов.
#>
param(
    [ValidateSet('before', 'after')]
    [string] $Stage = 'before'
)

$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
if (-not (Test-Path (Join-Path $root 'pom.xml'))) {
    Write-Host "pom.xml не найден в $root. Скопируйте папку lab-scripts в корень проекта." -ForegroundColor Red
    exit 1
}
$ev = Join-Path $root 'lab-evidence'
New-Item -ItemType Directory -Force -Path $ev | Out-Null

function Write-Utf8([string] $path, $lines) {
    # UTF-8 без BOM: файл одинаково читается в Блокноте, IDEA и на GitHub.
    $enc = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllLines($path, [string[]]$lines, $enc)
}

function Invoke-Maven([string] $logName, [string[]] $mvnArgs) {
    $log = Join-Path $ev $logName
    Write-Host ''
    Write-Host ('> mvn ' + ($mvnArgs -join ' ')) -ForegroundColor Cyan
    $lines = New-Object System.Collections.Generic.List[string]
    & mvn @mvnArgs 2>&1 | ForEach-Object {
        $line = "$_"
        $lines.Add($line)
        Write-Host $line
    }
    $code = $LASTEXITCODE
    Write-Utf8 $log $lines
    Write-Host "Журнал Maven сохранён: $log (код завершения $code)" -ForegroundColor DarkGray
    return $code
}

function Get-JavaVersionText {
    $out = cmd /c "java -version 2>&1"
    return ($out | Where-Object { $_ -notmatch 'JAVA_TOOL_OPTIONS' }) -join ' | '
}

function Get-MavenVersionText {
    $out = cmd /c "mvn -version 2>&1"
    return ($out | Select-Object -First 3) -join ' | '
}

function Get-TestStats([string] $dir) {
    $r = [ordered]@{ tests = 0; failures = 0; errors = 0; skipped = 0; failed = @() }
    if (-not (Test-Path $dir)) { return $r }
    foreach ($f in Get-ChildItem -Path $dir -Filter 'TEST-*.xml' -ErrorAction SilentlyContinue) {
        [xml] $x = Get-Content -Path $f.FullName -Raw -Encoding UTF8
        $s = $x.testsuite
        $r.tests += [int]$s.tests
        $r.failures += [int]$s.failures
        $r.errors += [int]$s.errors
        $r.skipped += [int]$s.skipped
        foreach ($tc in $s.testcase) {
            $bad = $null
            if ($tc.failure) { $bad = $tc.failure }
            if ($tc.error) { $bad = $tc.error }
            if ($bad) {
                $cls = ($tc.classname -split '\.')[-1]
                $type = ''
                $msg = ''
                if ($bad -is [System.Xml.XmlElement]) {
                    $type = ($bad.type -split '\.')[-1]
                    $msg = "$($bad.message)"
                } elseif ($bad -is [System.Array]) {
                    $type = (($bad[0].type) -split '\.')[-1]
                    $msg = "$($bad[0].message)"
                }
                $msg = ($msg -replace '\s+', ' ')
                if ($msg.Length -gt 160) { $msg = $msg.Substring(0, 160) + '...' }
                $r.failed += "$cls.$($tc.name): $type $msg"
            }
        }
    }
    return $r
}

function Get-Findings {
    $f = [ordered]@{ checkstyle = @(); pmd = @(); spotbugs = @() }
    $cs = Join-Path $root 'target\checkstyle-result.xml'
    if (Test-Path $cs) {
        [xml] $x = Get-Content -Path $cs -Raw -Encoding UTF8
        foreach ($file in $x.checkstyle.file) {
            foreach ($e in $file.error) {
                if ($null -eq $e) { continue }
                $rule = (($e.source -split '\.')[-1]) -replace 'Check$', ''
                $f.checkstyle += [pscustomobject]@{
                    Rule = $rule; File = (Split-Path $file.name -Leaf); Line = $e.line; Message = $e.message }
            }
        }
    }
    $pm = Join-Path $root 'target\pmd.xml'
    if (Test-Path $pm) {
        [xml] $x = Get-Content -Path $pm -Raw -Encoding UTF8
        foreach ($file in $x.pmd.file) {
            foreach ($v in $file.violation) {
                if ($null -eq $v) { continue }
                $f.pmd += [pscustomobject]@{
                    Rule = $v.rule; File = (Split-Path $file.name -Leaf); Line = $v.beginline
                    Message = ("$($v.InnerText)" -replace '\s+', ' ').Trim() }
            }
        }
    }
    $sb = Join-Path $root 'target\spotbugsXml.xml'
    if (Test-Path $sb) {
        [xml] $x = Get-Content -Path $sb -Raw -Encoding UTF8
        foreach ($b in $x.BugCollection.BugInstance) {
            if ($null -eq $b) { continue }
            $cls = "$($b.Class.classname)"
            if ($b.Class -is [System.Array]) { $cls = "$($b.Class[0].classname)" }
            $line = ''
            if ($b.SourceLine -is [System.Array]) { $line = $b.SourceLine[0].start }
            elseif ($b.SourceLine) { $line = $b.SourceLine.start }
            $f.spotbugs += [pscustomobject]@{
                Rule = $b.type; File = ($cls -split '\.')[-1]; Line = $line
                Message = "category=$($b.category), priority=$($b.priority)" }
        }
    }
    return $f
}

function Copy-Reports([string] $dest) {
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    foreach ($n in @('checkstyle-result.xml', 'pmd.xml', 'spotbugsXml.xml')) {
        $p = Join-Path $root "target\$n"
        if (Test-Path $p) { Copy-Item $p $dest -Force }
    }
    foreach ($d in @('target\reports', 'target\site')) {
        $p = Join-Path $root $d
        if (Test-Path $p) {
            Get-ChildItem -Path $p -Filter '*.html' -File -ErrorAction SilentlyContinue |
                Copy-Item -Destination $dest -Force
        }
    }
}

function Format-Findings($findings) {
    $md = @()
    foreach ($tool in @('checkstyle', 'pmd', 'spotbugs')) {
        $items = @($findings[$tool])
        $md += ''
        $md += "### $tool - замечаний: $($items.Count)"
        if ($items.Count -gt 0) {
            $md += ''
            $md += '| Правило | Файл | Строка | Сообщение |'
            $md += '| --- | --- | --- | --- |'
            foreach ($i in $items) {
                $msg = ("$($i.Message)" -replace '\|', '/')
                $md += "| $($i.Rule) | $($i.File) | $($i.Line) | $msg |"
            }
        }
    }
    return $md
}

function Format-Tests([string] $title, $t) {
    $md = @('', "### $title", '',
        "Всего: $($t.tests), падений (failures): $($t.failures), ошибок (errors): $($t.errors), пропущено: $($t.skipped)")
    foreach ($x in $t.failed) { $md += "- $x" }
    return $md
}

# ---------------------------------------------------------------------------
$java = Get-JavaVersionText
$maven = Get-MavenVersionText
Write-Host "Java : $java"
Write-Host "Maven: $maven"
if ($java -notmatch 'version "21') {
    # Проект компилируется с maven.compiler.release=21 (байт-код Java 21) на любой JDK >= 21.
    Write-Host 'Примечание: сборка идёт на JDK, отличной от 21; байт-код всё равно Java 21 (release=21).' -ForegroundColor DarkYellow
}
$commit = (git rev-parse --short HEAD 2>$null)
$branch = (git rev-parse --abbrev-ref HEAD 2>$null)

$md = @("# Результаты: этап $Stage", '',
    "- Дата: $(Get-Date -Format 'yyyy-MM-dd HH:mm')",
    "- Компьютер: $env:COMPUTERNAME",
    "- Git: ветка $branch, commit $commit",
    "- Java: $java",
    "- Maven: $maven")

if ($Stage -eq 'before') {
    $testCode = Invoke-Maven 'before-1-mvn-test.txt' @('-B', '-ntp', 'clean', 'test')
    $unit = Get-TestStats (Join-Path $root 'target\surefire-reports')
    $surefireCopy = Join-Path $ev 'reports-before\surefire-reports'
    if (Test-Path (Join-Path $root 'target\surefire-reports')) {
        New-Item -ItemType Directory -Force -Path $surefireCopy | Out-Null
        Copy-Item (Join-Path $root 'target\surefire-reports\*') $surefireCopy -Force
    }
    $anCode = Invoke-Maven 'before-2-mvn-analysis.txt' @('-B', '-ntp', '-DskipTests', 'clean', 'compile',
        'checkstyle:checkstyle', 'pmd:pmd', 'spotbugs:spotbugs')
    $findings = Get-Findings
    Copy-Reports (Join-Path $ev 'reports-before')
    $md += "- mvn clean test: код $testCode; анализ: код $anCode"
    $md += Format-Tests 'Модульные тесты (mvn clean test)' $unit
    $md += Format-Findings $findings
    $stats = [ordered]@{ java = $java; maven = $maven; commit = $commit; branch = $branch
        unit = $unit
        checkstyle = @($findings.checkstyle).Count; pmd = @($findings.pmd).Count; spotbugs = @($findings.spotbugs).Count
        rules = @(@($findings.checkstyle) + @($findings.pmd) + @($findings.spotbugs) | ForEach-Object { "$($_.Rule) ($($_.File):$($_.Line))" }) }
} else {
    $gateCode = Invoke-Maven 'after-mvn-quality-gate.txt' @('-B', '-ntp', '-Pquality-gate', 'clean', 'verify')
    $unit = Get-TestStats (Join-Path $root 'target\surefire-reports')
    $it = Get-TestStats (Join-Path $root 'target\failsafe-reports')
    $findings = Get-Findings
    Copy-Reports (Join-Path $ev 'reports-after')
    $status = 'BUILD FAILURE'
    if ($gateCode -eq 0) { $status = 'BUILD SUCCESS' }
    $md += "- mvn -Pquality-gate clean verify: $status (код $gateCode)"
    $md += Format-Tests 'Модульные тесты (Surefire)' $unit
    $md += Format-Tests 'Интеграционные тесты (Failsafe)' $it
    $md += Format-Findings $findings
    $stats = [ordered]@{ java = $java; maven = $maven; commit = $commit; branch = $branch; status = $status
        unit = $unit; it = $it
        checkstyle = @($findings.checkstyle).Count; pmd = @($findings.pmd).Count; spotbugs = @($findings.spotbugs).Count }
}

Write-Utf8 (Join-Path $ev "stage-$Stage.md") $md
$json = $stats | ConvertTo-Json -Depth 5
Write-Utf8 (Join-Path $ev "stats-$Stage.json") @($json)

# --- Черновик протокола (Приложение Б) из обоих этапов ----------------------
$beforePath = Join-Path $ev 'stats-before.json'
$afterPath = Join-Path $ev 'stats-after.json'
$b = $null; $a = $null
if (Test-Path $beforePath) { $b = Get-Content $beforePath -Raw -Encoding UTF8 | ConvertFrom-Json }
if (Test-Path $afterPath) { $a = Get-Content $afterPath -Raw -Encoding UTF8 | ConvertFrom-Json }
$p = @('# Черновик протокола выполнения (Приложение Б)', '',
    '| Поле | Результат |', '| --- | --- |',
    "| Дата / рабочая станция | $(Get-Date -Format 'yyyy-MM-dd') / $env:COMPUTERNAME |")
if ($b) {
    $p += "| Версия Java | $($b.java) |"
    $p += "| Версия Maven | $($b.maven) |"
    $p += "| Исходная ветка / Git commit | $($b.branch) / $($b.commit) |"
    $csA = '-'; $pmA = '-'; $sbA = '-'
    if ($a) { $csA = $a.checkstyle; $pmA = $a.pmd; $sbA = $a.spotbugs }
    $p += "| Нарушения Checkstyle (до / после) | $($b.checkstyle) / $csA |"
    $p += "| Замечания PMD (до / после) | $($b.pmd) / $pmA |"
    $p += "| Замечания SpotBugs (до / после) | $($b.spotbugs) / $sbA |"
    $p += "| Найденные правила (до) | $((@($b.rules)) -join '; ') |"
    $p += "| Unit tests до исправлений (всего / неуспешных) | $($b.unit.tests) / $([int]$b.unit.failures + [int]$b.unit.errors) |"
    $p += "| Падающие тесты до исправлений | $((@($b.unit.failed)) -join '; ') |"
}
if ($a) {
    $p += "| Unit tests после (успешных / неуспешных) | $([int]$a.unit.tests - [int]$a.unit.failures - [int]$a.unit.errors - [int]$a.unit.skipped) / $([int]$a.unit.failures + [int]$a.unit.errors) |"
    $p += "| Integration tests после (успешных / неуспешных) | $([int]$a.it.tests - [int]$a.it.failures - [int]$a.it.errors - [int]$a.it.skipped) / $([int]$a.it.failures + [int]$a.it.errors) |"
    $p += "| Локальный quality gate | $($a.status) |"
}
Write-Utf8 (Join-Path $ev 'protocol-draft.md') $p

Write-Host ''
Write-Host '================ ИТОГ ================' -ForegroundColor Green
if ($Stage -eq 'before') {
    Write-Host "Модульные тесты: всего $($unit.tests), неуспешных $($unit.failures + $unit.errors)"
    foreach ($x in $unit.failed) { Write-Host "  - $x" -ForegroundColor Yellow }
} else {
    Write-Host "Quality gate: $status"
    Write-Host "Unit: всего $($unit.tests), неуспешных $($unit.failures + $unit.errors); IT: всего $($it.tests), неуспешных $($it.failures + $it.errors)"
}
Write-Host "Checkstyle: $(@($findings.checkstyle).Count)   PMD: $(@($findings.pmd).Count)   SpotBugs: $(@($findings.spotbugs).Count)"
foreach ($tool in @('checkstyle', 'pmd', 'spotbugs')) {
    foreach ($i in @($findings[$tool])) { Write-Host "  [$tool] $($i.Rule)  $($i.File):$($i.Line)" }
}
Write-Host "Подробности: lab-evidence\stage-$Stage.md, черновик протокола: lab-evidence\protocol-draft.md"
