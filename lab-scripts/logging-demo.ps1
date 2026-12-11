<#
  Шаги 4-5 лабораторной работы: JUL, SLF4J + Logback, MDC (X-Request-Id) и ротация логов.

  Запуск из корня проекта (порт 8080 должен быть свободен - остановите Jenkins):
    powershell -NoProfile -ExecutionPolicy Bypass -File .\lab-scripts\logging-demo.ps1

  Что делает:
    1) mvn -DskipTests package; запуск JulLoggingDemo -> lab-evidence\jul-output.txt;
    2) запускает приложение (java -jar), выполняет 4 запроса из инструкции + контрольный запрос,
       сохраняет ответы и выдержки из logs\task-manager.log;
    3) перезапускает приложение с LOG_DIR=logs-lab, LOG_MAX_FILE_SIZE=10KB, APP_LOG_LEVEL=DEBUG,
       отправляет 300 POST-запросов и ждёт появления архивов logs-lab\archive\*.gz;
    4) останавливает приложение и удаляет временные переменные окружения.
  Части можно запускать отдельно: -Part jul | api | rotation | all (по умолчанию all).
#>
param(
    [ValidateSet('all', 'jul', 'api', 'rotation')]
    [string] $Part = 'all',
    [int] $Port = 8080
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$ev = Join-Path $root 'lab-evidence'
New-Item -ItemType Directory -Force -Path $ev | Out-Null
$base = "http://localhost:$Port/api/tasks"
$jar = Join-Path $root 'target\task-manager-quality-lab-1.0.0.jar'
$report = New-Object System.Collections.Generic.List[string]

function Write-Utf8([string] $path, $lines) {
    $enc = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllLines($path, [string[]]$lines, $enc)
}

function Step([string] $text) {
    Write-Host ''
    Write-Host "=== $text" -ForegroundColor Cyan
}

function Get-JavaExe {
    if ($env:JAVA_HOME -and (Test-Path (Join-Path $env:JAVA_HOME 'bin\java.exe'))) {
        return (Join-Path $env:JAVA_HOME 'bin\java.exe')
    }
    return 'java'
}

function Stop-LeftoverApp {
    # Останавливает экземпляры учебного приложения, оставшиеся от прерванных запусков.
    $left = @(Get-CimInstance Win32_Process -Filter "Name='java.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -like '*task-manager-quality-lab-1.0.0.jar*' })
    foreach ($proc in $left) {
        Write-Host "Останавливаю оставшийся экземпляр приложения (PID $($proc.ProcessId))" -ForegroundColor Yellow
        Stop-Process -Id $proc.ProcessId -Force -ErrorAction SilentlyContinue
    }
    if ($left.Count -gt 0) { Start-Sleep -Seconds 2 }
}

function Assert-PortFree {
    Stop-LeftoverApp
    $busy = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
    if ($busy) {
        $procId = @($busy)[0].OwningProcess
        $name = (Get-Process -Id $procId -ErrorAction SilentlyContinue).ProcessName
        $cmd = (Get-CimInstance Win32_Process -Filter "ProcessId=$procId" -ErrorAction SilentlyContinue).CommandLine
        Write-Host "Порт $Port занят процессом $name (PID $procId)." -ForegroundColor Red
        Write-Host "Командная строка процесса: $cmd" -ForegroundColor Red
        Write-Host "Можно запустить на другом порту, например: .\lab-scripts\logging-demo.ps1 -Part rotation -Port 8081" -ForegroundColor Yellow
        Write-Host 'Если это Jenkins: откройте PowerShell от имени администратора и выполните  net stop jenkins' -ForegroundColor Yellow
        Write-Host 'После лабораторной запустите его снова:  net start jenkins' -ForegroundColor Yellow
        exit 1
    }
}

$script:jarBuilt = $false
function Build-Jar {
    if ($script:jarBuilt) { return }
    Step 'Сборка JAR: mvn -B -ntp -DskipTests package'
    & mvn -B -ntp -DskipTests package
    if ($LASTEXITCODE -ne 0) { throw 'Сборка JAR завершилась ошибкой' }
    $script:jarBuilt = $true
}

function Start-App([string] $consoleFile) {
    Assert-PortFree
    $java = Get-JavaExe
    $errFile = $consoleFile -replace '\.txt$', '-stderr.txt'
    $p = Start-Process -FilePath $java -ArgumentList @('-jar', "`"$jar`"", "--server.port=$Port") `
        -WorkingDirectory $root -RedirectStandardOutput $consoleFile -RedirectStandardError $errFile `
        -NoNewWindow -PassThru
    $deadline = (Get-Date).AddSeconds(90)
    while ((Get-Date) -lt $deadline) {
        if ($p.HasExited) { throw "Приложение завершилось при старте, см. $consoleFile" }
        try {
            $r = Invoke-WebRequest -Uri $base -UseBasicParsing -TimeoutSec 5
            if ($r.StatusCode -eq 200) {
                Write-Host "Приложение запущено (PID $($p.Id))" -ForegroundColor Green
                return ,$p
            }
        } catch {
            Start-Sleep -Seconds 2
        }
    }
    Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
    throw 'Приложение не ответило за 90 секунд'
}

function Stop-App($p) {
    foreach ($proc in @($p)) {
        if ($proc -is [System.Diagnostics.Process]) {
            Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
            Write-Host "Приложение остановлено (PID $($proc.Id))"
        }
    }
    # Подстраховка: если процесс не удалось остановить по PID, ищем его по командной строке.
    Stop-LeftoverApp
    Start-Sleep -Seconds 2
}

function Get-StatusCode([scriptblock] $request) {
    try {
        & $request | Out-Null
        return 200
    } catch {
        if ($_.Exception.Response) { return [int]$_.Exception.Response.StatusCode }
        throw
    }
}

# ---------------------------------------------------------------- JUL
if ($Part -in @('all', 'jul')) {
    Step 'JUL: mvn -B -ntp -DskipTests compile и запуск JulLoggingDemo'
    & mvn -B -ntp -DskipTests compile
    if ($LASTEXITCODE -ne 0) { throw 'Компиляция завершилась ошибкой' }
    $java = Get-JavaExe
    # JUL пишет в stderr; cmd /c собирает оба потока без служебных строк PowerShell.
    $jul = cmd /c "`"$java`" -cp target\classes by.edu.example.taskmanager.logging.JulLoggingDemo 2>&1"
    $jul = @($jul | Where-Object { $_ -notmatch 'JAVA_TOOL_OPTIONS' })
    $jul | ForEach-Object { Write-Host $_ }
    Write-Utf8 (Join-Path $ev 'jul-output.txt') $jul
    $levels = @('INFO', 'WARNING', 'SEVERE') | Where-Object { ($jul -join "`n") -match $_ }
    Write-Host "Найдены уровни: $($levels -join ', ')" -ForegroundColor Green
    $report.Add('## JUL'); $report.Add('')
    $report.Add("Вывод сохранён в lab-evidence/jul-output.txt; уровни: $($levels -join ', ').")
    $report.Add('')
}

# ---------------------------------------------------------------- API + MDC
if ($Part -in @('all', 'api')) {
    Build-Jar
    Remove-Item Env:LOG_DIR, Env:LOG_MAX_FILE_SIZE, Env:APP_LOG_LEVEL -ErrorAction SilentlyContinue
    Step 'Запуск приложения с настройками по умолчанию (logs\task-manager.log)'
    $app = Start-App (Join-Path $ev 'app-console-api.txt')
    try {
        Step '1) POST: создание задачи с кириллицей'
        $json = '{"title":"Проверка качества","description":"Статический анализ","priority":"HIGH"}'
        $task = Invoke-RestMethod -Method Post -Uri $base `
            -ContentType 'application/json; charset=utf-8' `
            -Body ([Text.Encoding]::UTF8.GetBytes($json))
        $task | Format-List | Out-String | Write-Host

        Step '2) Заголовок X-Request-Id в ответе GET'
        $rid = (Invoke-WebRequest -Uri $base -UseBasicParsing).Headers['X-Request-Id']
        Write-Host "X-Request-Id: $rid" -ForegroundColor Green

        Step '3) Неверный приоритет URGENT с собственным X-Request-Id=demo-req-400'
        $c400 = Get-StatusCode {
            Invoke-RestMethod -Uri "$base`?priority=URGENT" -Headers @{ 'X-Request-Id' = 'demo-req-400' }
        }
        Write-Host "HTTP $c400 (ожидается 400)" -ForegroundColor Green

        Step '4) Несуществующая задача 999999'
        $c404 = Get-StatusCode { Invoke-RestMethod -Uri "$base/999999" }
        Write-Host "HTTP $c404 (ожидается 404)" -ForegroundColor Green

        Step '5) Контрольный запрос после demo-req-400 (проверка очистки MDC)'
        $ridAfter = (Invoke-WebRequest -Uri $base -UseBasicParsing).Headers['X-Request-Id']
        Write-Host "X-Request-Id следующего запроса: $ridAfter"
    } finally {
        Stop-App $app
    }

    $logFile = Join-Path $root 'logs\task-manager.log'
    $all = @(Get-Content -Path $logFile -Encoding UTF8)
    $demo = @($all | Where-Object { $_ -match 'requestId=demo-req-400' })
    Copy-Item $logFile (Join-Path $ev 'task-manager.log.txt') -Force
    Write-Utf8 (Join-Path $ev 'log-demo-req-400.txt') $demo
    # Доказательство очистки MDC: после последней записи demo-req-400 следующие запросы
    # (404 и контрольный) пишут в журнал уже СВОЙ requestId, а не demo-req-400.
    $lastDemo = -1
    for ($i = 0; $i -lt $all.Count; $i++) { if ($all[$i] -match 'requestId=demo-req-400') { $lastDemo = $i } }
    $nextIds = @()
    if ($lastDemo -ge 0 -and $lastDemo -lt ($all.Count - 1)) {
        foreach ($l in $all[($lastDemo + 1)..($all.Count - 1)]) {
            if ($l -match 'requestId=([^\]]+)\]' -and $Matches[1] -ne 'none') { $nextIds += $Matches[1] }
        }
    }
    $nextIds = @($nextIds | Select-Object -Unique)
    Step 'Записи журнала по запросу demo-req-400'
    $demo | ForEach-Object { Write-Host $_ }
    $mdcOk = ($demo.Count -gt 0 -and $nextIds.Count -gt 0 -and -not ($nextIds -contains 'demo-req-400'))
    Write-Host "requestId следующих записей: $($nextIds -join ', ')"
    Write-Host "MDC очищен после запроса demo-req-400: $mdcOk" -ForegroundColor Green

    $report.Add('## REST API и MDC'); $report.Add('')
    $report.Add('| Проверка | Результат |'); $report.Add('| --- | --- |')
    $report.Add("| POST с кириллицей | id=$($task.id), title=$($task.title), priority=$($task.priority) |")
    $report.Add("| X-Request-Id в ответе | $rid |")
    $report.Add("| GET ?priority=URGENT, X-Request-Id=demo-req-400 | HTTP $c400 |")
    $report.Add("| GET /api/tasks/999999 | HTTP $c404 |")
    $report.Add("| X-Request-Id следующего запроса | $ridAfter |")
    $report.Add("| Записей с requestId=demo-req-400 | $($demo.Count) |")
    $report.Add("| requestId следующих записей журнала | $($nextIds -join ', ') |")
    $report.Add("| demo-req-400 не переходит в следующие запросы (MDC очищен) | $mdcOk |")
    $report.Add(''); $report.Add('Журнал: logs/task-manager.log (копия lab-evidence/task-manager.log.txt).')
    $report.Add('')
}

# ---------------------------------------------------------------- ротация
if ($Part -in @('all', 'rotation')) {
    Build-Jar
    $labDir = Join-Path $root 'logs-lab'
    if (Test-Path $labDir) { Remove-Item -Recurse -Force $labDir }
    $env:LOG_DIR = 'logs-lab'
    $env:LOG_MAX_FILE_SIZE = '10KB'
    $env:APP_LOG_LEVEL = 'DEBUG'
    Step 'Запуск с LOG_DIR=logs-lab, LOG_MAX_FILE_SIZE=10KB, APP_LOG_LEVEL=DEBUG'
    $app = Start-App (Join-Path $ev 'app-console-rotation.txt')
    $archive = Join-Path $labDir 'archive'
    $sent = 0
    try {
        Step 'Генерация 300 POST-запросов'
        1..300 | ForEach-Object {
            $body = @{ title = "Rotation test $_"; description = 'Generate log events'; priority = 'NORMAL' } |
                ConvertTo-Json
            Invoke-RestMethod -Method Post -Uri $base -ContentType 'application/json' -Body $body | Out-Null
            if ($_ % 50 -eq 0) { Write-Host "  отправлено $_" }
        }
        $sent = 300
        # Logback проверяет размер файла не на каждой записи, а периодически,
        # поэтому архив может появиться не сразу: досылаем небольшие пачки до 2,5 минут.
        $deadline = (Get-Date).AddSeconds(150)
        while (-not (Get-ChildItem -Path $archive -Filter '*.gz' -ErrorAction SilentlyContinue) -and
               (Get-Date) -lt $deadline) {
            Write-Host '  архив .gz ещё не создан, ждём и отправляем ещё 20 запросов...'
            Start-Sleep -Seconds 5
            1..20 | ForEach-Object {
                $body = @{ title = "Rotation extra $_"; description = 'Generate log events'; priority = 'NORMAL' } |
                    ConvertTo-Json
                Invoke-RestMethod -Method Post -Uri $base -ContentType 'application/json' -Body $body | Out-Null
            }
            $sent += 20
        }
        Start-Sleep -Seconds 3
    } finally {
        Stop-App $app
        Remove-Item Env:LOG_DIR, Env:LOG_MAX_FILE_SIZE, Env:APP_LOG_LEVEL -ErrorAction SilentlyContinue
    }
    $gz = @(Get-ChildItem -Path $archive -Filter '*.gz' -ErrorAction SilentlyContinue)
    Step "Архивы в logs-lab\archive (запросов отправлено: $sent)"
    $gz | Format-Table Name, Length -AutoSize | Out-String | Write-Host
    $listing = @($gz | ForEach-Object { "$($_.Name)  $($_.Length) bytes" })
    Write-Utf8 (Join-Path $ev 'rotation-archives.txt') $listing
    if ($gz.Count -eq 0) {
        Write-Host 'Архивы не появились. Запустите часть ещё раз: -Part rotation' -ForegroundColor Red
    }
    $report.Add('## Ротация журнала'); $report.Add('')
    $report.Add("Параметры: LOG_DIR=logs-lab, LOG_MAX_FILE_SIZE=10KB, APP_LOG_LEVEL=DEBUG; отправлено запросов: $sent.")
    $report.Add("Архивов .gz: $($gz.Count)")
    foreach ($l in $listing) { $report.Add("- logs-lab/archive/$l") }
    $report.Add('')
}

if ($report.Count -gt 0) {
    $out = Join-Path $ev "logging-$Part.md"
    Write-Utf8 $out (@("# Логирование: часть $Part", '') + $report)
    Write-Host ''
    Write-Host "Итог сохранён: $out" -ForegroundColor Green
}
