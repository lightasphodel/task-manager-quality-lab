<#
  Шаг 6 (отрицательный сценарий CI): временно возвращает дефект System.out.println в TaskService
  в отдельной ветке и отправляет её на GitHub. Workflow Java Quality Gate должен упасть на PMD.

    powershell -NoProfile -ExecutionPolicy Bypass -File .\lab-scripts\negative-gate.ps1
  После проверки (красный запуск в Actions) убрать дефект и вернуться в main:
    powershell -NoProfile -ExecutionPolicy Bypass -File .\lab-scripts\negative-gate.ps1 -Fix
#>
param(
    [switch] $Fix,
    [string] $Remote = 'origin',
    [string] $Branch = 'feature/negative-gate-test'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$service = 'src\main\java\by\edu\example\taskmanager\service\TaskService.java'

function Invoke-Git([string[]] $gitArgs) {
    Write-Host ('> git ' + ($gitArgs -join ' ')) -ForegroundColor Cyan
    & git @gitArgs
    if ($LASTEXITCODE -ne 0) { throw "git $($gitArgs -join ' ') завершился с кодом $LASTEXITCODE" }
}

$url = (git remote get-url $Remote) -replace '\.git$', ''
if ($url -match '^git@github\.com:(.+)$') { $url = "https://github.com/$($Matches[1])" }

if (-not $Fix) {
    if (git status --porcelain) {
        Write-Host 'Есть незакоммиченные изменения. Сначала выполните git add -A и git commit.' -ForegroundColor Red
        exit 1
    }
    $exists = git branch --list $Branch
    if ($exists) { Invoke-Git @('switch', $Branch) } else { Invoke-Git @('switch', '-c', $Branch) }

    $text = [System.IO.File]::ReadAllText((Join-Path $root $service))
    $anchor = 'log.debug("Creating task: requested priority={}", priority);'
    if (-not $text.Contains($anchor)) { throw "В $service не найдена строка: $anchor" }
    $nl = "`n"
    if ($text.Contains("`r`n")) { $nl = "`r`n" }
    $defect = $anchor + $nl + "        System.out.println(`"Negative gate test`"); // временный дефект для проверки CI"
    $text = $text.Replace($anchor, $defect)
    [System.IO.File]::WriteAllText((Join-Path $root $service), $text, (New-Object System.Text.UTF8Encoding($false)))

    Invoke-Git @('add', $service)
    Invoke-Git @('commit', '-m', 'Negative gate test: System.out.println in TaskService')
    Invoke-Git @('push', '-u', $Remote, $Branch)
    Write-Host ''
    Write-Host "Откройте $url/actions и дождитесь красного запуска в ветке $Branch." -ForegroundColor Green
    Write-Host 'Затем выполните этот же скрипт с ключом -Fix.'
} else {
    $current = git rev-parse --abbrev-ref HEAD
    if ($current -ne $Branch) { Invoke-Git @('switch', $Branch) }
    Invoke-Git @('revert', '--no-edit', 'HEAD')
    Invoke-Git @('push', $Remote, $Branch)
    Invoke-Git @('switch', 'main')
    Write-Host ''
    Write-Host "Дефект удалён. В $url/actions для ветки $Branch появится новый зелёный запуск." -ForegroundColor Green
}
