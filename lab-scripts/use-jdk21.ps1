<#
  Включает JDK 21 в ТЕКУЩЕМ окне PowerShell (JAVA_HOME и PATH), не меняя системных настроек.
  Запускать через точку (dot-source), иначе настройки не сохранятся в окне:
    . .\lab-scripts\use-jdk21.ps1
  Можно указать путь явно:
    . .\lab-scripts\use-jdk21.ps1 -JdkPath 'C:\Program Files\Eclipse Adoptium\jdk-21.0.9.10-hotspot'
#>
param([string] $JdkPath)

if (-not $JdkPath) {
    $candidates = @()
    foreach ($dir in @('C:\Program Files\Eclipse Adoptium', 'C:\Program Files\Java',
                       'C:\Program Files\Microsoft', 'C:\Program Files\Zulu', 'C:\Program Files\Amazon Corretto',
                       'D:\Java', 'D:\jdk')) {
        if (Test-Path $dir) {
            $candidates += Get-ChildItem -Path $dir -Directory -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match '(jdk|zulu)[-_]?21' -and (Test-Path (Join-Path $_.FullName 'bin\javac.exe')) }
        }
    }
    if ($candidates.Count -eq 0) {
        Write-Host 'JDK 21 не найдена. Установите Temurin 21 (https://adoptium.net, MSI для Windows x64)' -ForegroundColor Red
        Write-Host "или укажите путь: . .\lab-scripts\use-jdk21.ps1 -JdkPath 'C:\путь\к\jdk-21'" -ForegroundColor Yellow
        return
    }
    $JdkPath = ($candidates | Sort-Object Name -Descending | Select-Object -First 1).FullName
}

$env:JAVA_HOME = $JdkPath
$env:Path = (Join-Path $JdkPath 'bin') + ';' + $env:Path
Write-Host "JAVA_HOME = $env:JAVA_HOME" -ForegroundColor Green
java -version
