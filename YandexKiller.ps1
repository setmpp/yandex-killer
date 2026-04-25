#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Полное удаление всего, что связано с Яндексом, КРОМЕ Яндекс.Музыки.
.DESCRIPTION
    - Убивает процессы Яндекса (кроме Яндекс.Музыки)
    - Удаляет установленные программы через их официальные uninstall-строки
    - Чистит папки в Program Files / AppData / LocalAppData / ProgramData
    - Удаляет ключи реестра, запланированные задачи, службы и ярлыки
    - Чистит автозагрузку
.NOTES
    Запускать ОТ ИМЕНИ АДМИНИСТРАТОРА. Перед запуском желательно сделать точку восстановления.
#>

[CmdletBinding()]
param(
    [switch]$DryRun,        # Только показать, что было бы удалено
    [switch]$NoConfirm      # Не задавать вопрос перед началом
)

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference    = 'SilentlyContinue'

# UTF-8 в консоли, чтобы русский текст отображался корректно
try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $OutputEncoding           = [System.Text.Encoding]::UTF8
    chcp 65001 | Out-Null
} catch {}

# --- WHITELIST: всё, что содержит эти подстроки, НЕ ТРОГАЕМ ---
$Whitelist = @(
    'music',          # YandexMusic.exe, Yandex Music, и т.п.
    'музык'           # русские варианты "Яндекс Музыка"
)

# --- Триггеры: что считаем "яндексовым" ---
$YandexPatterns = @(
    'yandex',
    'яндекс',
    'ya\.ru',
    'yabrowser',
    'yadisk',
    'yadesk',
    'yandexbrowser',
    'punto'           # Punto Switcher — продукт Яндекса
)

$script:RemovedCount = 0
$script:SkippedCount = 0
$script:Errors       = @()

function Write-Step  { param($m) Write-Host "[*] $m" -ForegroundColor Cyan }
function Write-Ok    { param($m) Write-Host "    [+] $m" -ForegroundColor Green;  $script:RemovedCount++ }
function Write-Skip  { param($m) Write-Host "    [~] $m" -ForegroundColor Yellow; $script:SkippedCount++ }
function Write-Fail  { param($m) Write-Host "    [-] $m" -ForegroundColor Red;    $script:Errors += $m }

function Test-IsYandex {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $false }
    $t = $Text.ToLowerInvariant()
    foreach ($p in $YandexPatterns) {
        if ($t -match $p) { return $true }
    }
    return $false
}

function Test-IsWhitelisted {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $false }
    $t = $Text.ToLowerInvariant()
    foreach ($w in $Whitelist) {
        if ($t -match $w) { return $true }
    }
    return $false
}

function Should-Kill {
    param([string]$Text)
    return (Test-IsYandex $Text) -and -not (Test-IsWhitelisted $Text)
}

function Invoke-Safe {
    param(
        [string]$Description,
        [scriptblock]$Action
    )
    if ($DryRun) {
        Write-Skip "DRY-RUN: $Description"
        return
    }
    try {
        & $Action
        Write-Ok $Description
    } catch {
        Write-Fail "$Description -> $($_.Exception.Message)"
    }
}

# =========================================================================
# 0. Подтверждение
# =========================================================================
Write-Host ""
Write-Host "============================================================" -ForegroundColor Magenta
Write-Host "    YANDEX KILLER  -  полное удаление продуктов Яндекса"     -ForegroundColor Magenta
Write-Host "    (Яндекс.Музыка будет сохранена)"                         -ForegroundColor Magenta
Write-Host "============================================================" -ForegroundColor Magenta
if ($DryRun) { Write-Host "    РЕЖИМ: DRY-RUN (ничего не удаляется)" -ForegroundColor Yellow }
Write-Host ""

if (-not $NoConfirm -and -not $DryRun) {
    $ans = Read-Host "Продолжить? Введите YES для подтверждения"
    if ($ans -ne 'YES') {
        Write-Host "Отменено." -ForegroundColor Yellow
        return
    }
}

# =========================================================================
# 1. Завершение процессов
# =========================================================================
Write-Step "Завершение процессов Яндекса"
$procs = Get-Process | Where-Object {
    $name = $_.ProcessName
    $path = $null
    try { $path = $_.Path } catch {}
    (Should-Kill $name) -or (Should-Kill $path)
}

foreach ($p in $procs) {
    $info = "$($p.ProcessName) (PID $($p.Id))"
    if ($p.Path -and (Test-IsWhitelisted $p.Path)) {
        Write-Skip "Сохранён (whitelist): $info  $($p.Path)"
        continue
    }
    Invoke-Safe "Killed: $info" { Stop-Process -Id $p.Id -Force -ErrorAction Stop }
}

# =========================================================================
# 2. Остановка и удаление служб
# =========================================================================
Write-Step "Удаление служб Яндекса"
Get-CimInstance Win32_Service | ForEach-Object {
    $svc = $_
    if ((Should-Kill $svc.Name) -or (Should-Kill $svc.DisplayName) -or (Should-Kill $svc.PathName)) {
        if (Test-IsWhitelisted $svc.PathName) {
            Write-Skip "Служба сохранена: $($svc.Name)"
            return
        }
        Invoke-Safe "Служба удалена: $($svc.Name) ($($svc.DisplayName))" {
            Stop-Service -Name $svc.Name -Force -ErrorAction SilentlyContinue
            sc.exe delete $svc.Name | Out-Null
        }
    }
}

# =========================================================================
# 3. Удаление запланированных задач
# =========================================================================
Write-Step "Удаление запланированных задач"
Get-ScheduledTask | ForEach-Object {
    $t = $_
    $haystack = "$($t.TaskName) $($t.TaskPath) $((($t.Actions | ForEach-Object { $_.Execute }) -join ' '))"
    if ((Should-Kill $haystack)) {
        if (Test-IsWhitelisted $haystack) {
            Write-Skip "Задача сохранена: $($t.TaskPath)$($t.TaskName)"
            return
        }
        Invoke-Safe "Задача удалена: $($t.TaskPath)$($t.TaskName)" {
            Unregister-ScheduledTask -TaskName $t.TaskName -TaskPath $t.TaskPath -Confirm:$false -ErrorAction Stop
        }
    }
}

# =========================================================================
# 4. Запуск штатных uninstaller'ов
# =========================================================================
Write-Step "Запуск штатных uninstaller'ов установленных программ"
$uninstallRoots = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
)

foreach ($root in $uninstallRoots) {
    Get-ItemProperty $root -ErrorAction SilentlyContinue | ForEach-Object {
        $app = $_
        $name = $app.DisplayName
        if (-not $name) { return }
        if (-not (Test-IsYandex $name) -and -not (Test-IsYandex $app.Publisher) -and -not (Test-IsYandex $app.InstallLocation)) {
            return
        }
        if (Test-IsWhitelisted $name) {
            Write-Skip "Программа сохранена: $name"
            return
        }

        $cmd = $app.QuietUninstallString
        if (-not $cmd) { $cmd = $app.UninstallString }
        if (-not $cmd) { Write-Skip "Нет uninstall-строки: $name"; return }

        if ($DryRun) {
            Write-Skip "DRY-RUN: $name -> $cmd"
            return
        }

        try {
            # Парсим: "C:\path\uninst.exe" /args
            $exe  = $null
            $args = ''
            if ($cmd -match '^\s*"([^"]+)"\s*(.*)$') {
                $exe  = $Matches[1]
                $args = $Matches[2]
            } elseif ($cmd -match '^\s*(\S+)\s*(.*)$') {
                $exe  = $Matches[1]
                $args = $Matches[2]
            }

            # Для MSI принудительно тихо
            if ($exe -match 'msiexec') {
                if ($args -notmatch '/qn|/quiet') { $args = "$args /qn /norestart" }
                if ($args -match '/I')            { $args = $args -replace '/I','/X' }
            } else {
                # Эвристика: добавим тихие флаги, если их нет
                if ($args -notmatch '/S|/silent|/quiet|/qn|--silent') { $args = "$args /S" }
            }

            Write-Host "    Запуск: $exe $args" -ForegroundColor DarkGray
            $p = Start-Process -FilePath $exe -ArgumentList $args -PassThru -Wait -ErrorAction Stop
            Write-Ok "Удалено через uninstaller: $name (exit=$($p.ExitCode))"
        } catch {
            Write-Fail "Uninstaller $name -> $($_.Exception.Message)"
        }
    }
}

# =========================================================================
# 5. Удаление файлов и папок
# =========================================================================
Write-Step "Удаление папок Яндекса"

$searchRoots = @(
    "$env:ProgramFiles",
    "${env:ProgramFiles(x86)}",
    "$env:ProgramData",
    "$env:LOCALAPPDATA",
    "$env:APPDATA",
    "$env:USERPROFILE\AppData\LocalLow",
    "$env:PUBLIC\Desktop",
    "$env:USERPROFILE\Desktop",
    "$env:APPDATA\Microsoft\Windows\Start Menu\Programs",
    "$env:ProgramData\Microsoft\Windows\Start Menu\Programs"
)

foreach ($root in $searchRoots) {
    if (-not (Test-Path $root)) { continue }
    Get-ChildItem -LiteralPath $root -Force -ErrorAction SilentlyContinue | ForEach-Object {
        $item = $_
        $full = $item.FullName
        if (-not (Test-IsYandex $item.Name) -and -not (Test-IsYandex $full)) { return }
        if (Test-IsWhitelisted $item.Name) {
            Write-Skip "Сохранено (whitelist): $full"
            return
        }
        Invoke-Safe "Удалено: $full" {
            Remove-Item -LiteralPath $full -Recurse -Force -ErrorAction Stop
        }
    }
}

# Поиск глубже — внутри уже найденных стандартных мест: ярлыки .lnk
Write-Step "Удаление ярлыков (.lnk / .url)"
$lnkRoots = @(
    "$env:USERPROFILE\Desktop",
    "$env:PUBLIC\Desktop",
    "$env:APPDATA\Microsoft\Windows\Start Menu",
    "$env:ProgramData\Microsoft\Windows\Start Menu",
    "$env:APPDATA\Microsoft\Internet Explorer\Quick Launch"
)
$shell = New-Object -ComObject WScript.Shell
foreach ($r in $lnkRoots) {
    if (-not (Test-Path $r)) { continue }
    Get-ChildItem -LiteralPath $r -Recurse -Force -Include *.lnk,*.url -ErrorAction SilentlyContinue | ForEach-Object {
        $lnk = $_
        $target = ''
        try {
            if ($lnk.Extension -ieq '.lnk') {
                $target = $shell.CreateShortcut($lnk.FullName).TargetPath
            } else {
                $target = (Get-Content -LiteralPath $lnk.FullName -ErrorAction SilentlyContinue) -join ' '
            }
        } catch {}
        $haystack = "$($lnk.FullName) $target"
        if (-not (Test-IsYandex $haystack)) { return }
        if (Test-IsWhitelisted $haystack)   { Write-Skip "Ярлык сохранён: $($lnk.FullName)"; return }
        Invoke-Safe "Ярлык удалён: $($lnk.FullName)" {
            Remove-Item -LiteralPath $lnk.FullName -Force -ErrorAction Stop
        }
    }
}

# =========================================================================
# 6. Очистка автозагрузки в реестре
# =========================================================================
Write-Step "Очистка автозагрузки"
$runKeys = @(
    'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
    'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce',
    'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run',
    'HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce',
    'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run',
    'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\RunOnce'
)
foreach ($k in $runKeys) {
    if (-not (Test-Path $k)) { continue }
    $props = Get-Item -LiteralPath $k | Select-Object -ExpandProperty Property
    foreach ($name in $props) {
        $val = (Get-ItemProperty -LiteralPath $k -Name $name).$name
        $haystack = "$name $val"
        if (-not (Test-IsYandex $haystack)) { continue }
        if (Test-IsWhitelisted $haystack) {
            Write-Skip "Автозагрузка сохранена: $name"
            continue
        }
        Invoke-Safe "Автозагрузка удалена: $k :: $name" {
            Remove-ItemProperty -LiteralPath $k -Name $name -Force -ErrorAction Stop
        }
    }
}

# =========================================================================
# 7. Чистка известных кустов реестра
# =========================================================================
Write-Step "Удаление ключей реестра Yandex"
$regRoots = @(
    'HKCU:\Software',
    'HKLM:\Software',
    'HKLM:\Software\WOW6432Node'
)
foreach ($root in $regRoots) {
    if (-not (Test-Path $root)) { continue }
    Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue | ForEach-Object {
        $key = $_
        if (-not (Test-IsYandex $key.PSChildName)) { return }
        if (Test-IsWhitelisted $key.PSChildName) {
            Write-Skip "Ключ реестра сохранён: $($key.PSPath)"
            return
        }
        Invoke-Safe "Ключ реестра удалён: $($key.Name)" {
            Remove-Item -LiteralPath $key.PSPath -Recurse -Force -ErrorAction Stop
        }
    }
}

# =========================================================================
# 8. Hosts: удалить строки с yandex (опционально — они там обычно не от вируса)
# =========================================================================
Write-Step "Проверка hosts-файла"
$hosts = "$env:WINDIR\System32\drivers\etc\hosts"
if (Test-Path $hosts) {
    $lines    = Get-Content -LiteralPath $hosts -Encoding UTF8
    $filtered = $lines | Where-Object {
        $l = $_.ToLowerInvariant()
        if ($l -match '^\s*#') { return $true }                # комментарии оставляем
        if ($l -match 'yandex|яндекс') {
            if (Test-IsWhitelisted $l) { return $true }
            return $false
        }
        return $true
    }
    if ($lines.Count -ne $filtered.Count) {
        Invoke-Safe "Очищен hosts ($($lines.Count - $filtered.Count) строк)" {
            Copy-Item -LiteralPath $hosts -Destination "$hosts.bak.$(Get-Date -Format yyyyMMddHHmmss)" -Force
            Set-Content -LiteralPath $hosts -Value $filtered -Encoding UTF8 -Force
        }
    } else {
        Write-Skip "В hosts ничего яндексового не найдено"
    }
}

# =========================================================================
# 9. Очистка переменных среды PATH от путей с yandex
# =========================================================================
Write-Step "Очистка PATH от путей Яндекса"
foreach ($scope in 'Machine','User') {
    $path = [Environment]::GetEnvironmentVariable('Path', $scope)
    if (-not $path) { continue }
    $parts = $path -split ';'
    $clean = $parts | Where-Object {
        if ([string]::IsNullOrWhiteSpace($_)) { return $false }
        if (-not (Test-IsYandex $_)) { return $true }
        if (Test-IsWhitelisted $_)   { return $true }
        return $false
    }
    if ($clean.Count -ne $parts.Count) {
        Invoke-Safe "PATH ($scope) очищен ($($parts.Count - $clean.Count) записей)" {
            [Environment]::SetEnvironmentVariable('Path', ($clean -join ';'), $scope)
        }
    }
}

# =========================================================================
# Итог
# =========================================================================
Write-Host ""
Write-Host "============================================================" -ForegroundColor Magenta
Write-Host "  Готово." -ForegroundColor Magenta
Write-Host "  Удалено / выполнено: $script:RemovedCount" -ForegroundColor Green
Write-Host "  Пропущено / whitelist: $script:SkippedCount" -ForegroundColor Yellow
Write-Host "  Ошибок: $($script:Errors.Count)" -ForegroundColor Red
if ($script:Errors.Count -gt 0) {
    Write-Host "  -- Ошибки --" -ForegroundColor Red
    $script:Errors | ForEach-Object { Write-Host "    $_" -ForegroundColor Red }
}
Write-Host "  РЕКОМЕНДУЕТСЯ ПЕРЕЗАГРУЗИТЬ КОМПЬЮТЕР." -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Magenta
Write-Host ""
Write-Host "Нажмите Enter чтобы закрыть окно..." -ForegroundColor Gray
[void](Read-Host)
