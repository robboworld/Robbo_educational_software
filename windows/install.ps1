# Установка учебного ПО ROBBO на Windows 10/11 x64.
# Запускается через «Установить.cmd» (он сам запрашивает права администратора).
#
#   install.ps1            — установить всё
#   install.ps1 -Check     — только проверить комплектность дистрибутива
#   install.ps1 -Only RobboScratch,Inkscape — установить выбранное (имена — см. $Steps)
#
# Каждая программа ставится отдельно; ошибка одной не останавливает остальные.
# В конце — отчёт, полный журнал — install.log рядом со скриптом.

param(
    [switch]$Check,
    [string[]]$Only
)

$ErrorActionPreference = 'Stop'
$InstallerVersion = '2026.12.09'
$Root  = Split-Path -Parent $MyInvocation.MyCommand.Path
$Files = Join-Path $Root 'files'
$Dest  = Join-Path $env:ProgramFiles 'Robbo'          # переносные программы
$PublicDesktop = [Environment]::GetFolderPath('CommonDesktopDirectory')
$CommonPrograms = Join-Path ([Environment]::GetFolderPath('CommonPrograms')) 'Robbo'

# --- Состав дистрибутива (меняйте имена файлов здесь) -----------------------
$C = @{
    RobboScratch   = 'robboScratch-3.138.3-alpha-x64.exe'
    RobboJunior    = 'robboJunior-1.0.0-alpha.2-x64.exe'
    Arduino        = 'arduino-1.8.19-windows.exe'
    ArduinoCerts   = 'arduino-driver-certs'                # издатели драйверов Arduino/Adafruit
    Arduino105Dir  = 'arduino-1.0.5-r2'
    ArduBlockJar   = 'ardublock-russian-20130810.jar'
    ProcessingDir  = 'processing-3.5.4'
    FreeCAD        = 'FreeCAD_1.1.4-Windows-x86_64-py311-installer.exe'
    KiCad          = 'kicad-10.0.8-x86_64.exe'
    Inkscape       = 'inkscape-1.4.4-x64.msi'
    GcodetoolsRobbo = 'gcodetools_robbo_inkscape_1-3.zip'  # «Инструменты Gcode» для лазера Q-Fab
    GCompris       = 'gcompris-qt-26.2-win64-gcc.exe'
    VSCode         = 'VSCodeSetup-x64.exe'
    PrusaSlicerZip = 'PrusaSlicer-2.9.6.zip'               # Q-Fab, переносная версия
    QFabProfiles   = 'prusaslicer-qfab'                    # пресеты PrusaSlicer для Q-Fab
    RepetierHost   = 'setupRepetierHost_2_1_6.exe'         # Мини; 2.3.2 официально больше не раздаётся
    Slic3rSettings = 'Slic3r'                              # slic3r.ini для Slic3r из Repetier-Host
    MiniProfiles   = 'slic3r-mini'                         # пресеты Slic3r для Мини
    PrinterSettings = 'Printer Settings'                   # модели и скриншоты настроек
}

function Test-Bundle {
    $missing = 0
    $keys = foreach ($k in $Steps.Keys) { if (-not $Only -or $Only -contains $k) { $Steps[$k].Need } }
    foreach ($k in $keys | Sort-Object -Unique) {
        $p = Join-Path $Files $C[$k]
        if (Test-Path -LiteralPath $p) { Write-Host "  есть:  $($C[$k])" }
        else { Write-Host "  НЕТ:   $($C[$k])" -ForegroundColor Red; $missing++ }
    }
    if ($missing) {
        Write-Host "Не хватает файлов: $missing. Скопируйте дистрибутив заново целиком." -ForegroundColor Red
        return $false
    }
    Write-Host 'Дистрибутив полный.'
    return $true
}

# --- Шаги установки ---------------------------------------------------------
$Steps = [ordered]@{
    RobboScratch = @{ Need = @('RobboScratch'); Title = 'Robbo Scratch (с драйверами)'; Do = {
        Run-ClosingZadig (F $C.RobboScratch) @('/S') } }

    RobboJunior = @{ Need = @('RobboJunior'); Title = 'Robbo Junior'; Do = {
        Run (F $C.RobboJunior) @('/S') } }

    Arduino = @{ Need = @('Arduino','ArduinoCerts'); Title = 'Arduino IDE 1.8.19'; Do = {
        # Доверяем издателям драйверов, иначе Windows спрашивает про каждый драйвер
        Get-ChildItem (F $C.ArduinoCerts) -Filter *.cer | ForEach-Object {
            & certutil.exe -f -addstore TrustedPublisher $_.FullName | Out-Null }
        Run (F $C.Arduino) @('/S') } }

    Arduino105 = @{ Need = @('Arduino105Dir','ArduBlockJar'); Title = 'Arduino IDE 1.0.5 + ArduBlock'; Do = {
        $d = Join-Path $Dest $C.Arduino105Dir
        Copy-Folder (F $C.Arduino105Dir) $d
        $tool = Join-Path $d 'tools\ArduBlockTool\tool'
        New-Item -ItemType Directory -Force -Path $tool | Out-Null
        Copy-Item (F $C.ArduBlockJar) (Join-Path $tool 'ardublock-all.jar') -Force
        Shortcut 'Arduino 1.0.5 + ArduBlock' (Join-Path $d 'arduino.exe') } }

    Processing = @{ Need = @('ProcessingDir'); Title = 'Processing 3.5.4'; Do = {
        $d = Join-Path $Dest $C.ProcessingDir
        Copy-Folder (F $C.ProcessingDir) $d
        Shortcut 'Processing 3.5.4' (Join-Path $d 'processing.exe') } }

    FreeCAD = @{ Need = @('FreeCAD'); Title = 'FreeCAD 1.1.4'; Do = {
        Run (F $C.FreeCAD) @('/S', '/AllUsers') } }

    KiCad = @{ Need = @('KiCad'); Title = 'KiCad 10'; Do = {
        Run (F $C.KiCad) @('/S', '/allusers') } }

    Inkscape = @{ Need = @('Inkscape','GcodetoolsRobbo'); Title = 'Inkscape 1.4.4 + «Инструменты Gcode» (лазер Q-Fab)'; Do = {
        Run 'msiexec.exe' @('/i', "`"$(F $C.Inkscape)`"", '/qn', '/norestart', 'ALLUSERS=1')
        # Наше расширение встаёт на место штатного Gcodetools (те же id)
        $ext = Join-Path $env:ProgramFiles 'Inkscape\share\inkscape\extensions\other\gcodetools'
        if (-not (Test-Path $ext)) { throw "не найдена папка Gcodetools в Inkscape: $ext" }
        $tmp = Join-Path $env:TEMP 'robbo-gcodetools'
        if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
        Expand-Archive -LiteralPath (F $C.GcodetoolsRobbo) -DestinationPath $tmp
        Get-ChildItem $ext -File | Remove-Item -Force
        Get-ChildItem $tmp -Recurse -File -Include 'gcodetools.py', '*.inx' | Copy-Item -Destination $ext -Force
        Remove-Item $tmp -Recurse -Force } }

    GCompris = @{ Need = @('GCompris'); Title = 'GCompris 26.2'; Do = {
        Run (F $C.GCompris) @('/S') } }

    VSCode = @{ Need = @('VSCode'); Title = 'Visual Studio Code'; Do = {
        Run (F $C.VSCode) @('/VERYSILENT', '/NORESTART', '/SUPPRESSMSGBOXES', '/MERGETASKS=!runcode,desktopicon,addtopath') } }

    Mini = @{ Need = @('RepetierHost','Slic3rSettings','MiniProfiles','PrinterSettings'); Title = 'Repetier-Host + Slic3r для принтера Мини'; Do = {
        Run (F $C.RepetierHost) @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/SP-', '/LANG=russian')
        $slic3r = Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'Slic3r'
        New-Item -ItemType Directory -Force -Path $slic3r | Out-Null
        Copy-Item (Join-Path (F $C.Slic3rSettings) '*') $slic3r -Recurse -Force
        Copy-Presets (F $C.MiniProfiles) $slic3r
        Copy-Folder (F $C.PrinterSettings) (Join-Path $PublicDesktop 'Printer Settings') } }

    QFab = @{ Need = @('PrusaSlicerZip','QFabProfiles','PrinterSettings'); Title = 'PrusaSlicer 2.9.6 для принтера Q-Fab'; Do = {
        $d = Join-Path $Dest 'PrusaSlicer-2.9.6'
        if (Test-Path $d) { Remove-Item $d -Recurse -Force }
        Expand-Archive -LiteralPath (F $C.PrusaSlicerZip) -DestinationPath $Dest -Force
        if (-not (Test-Path (Join-Path $d 'prusa-slicer.exe'))) { throw "нет prusa-slicer.exe в $d" }
        Shortcut 'PrusaSlicer 2.9.6' (Join-Path $d 'prusa-slicer.exe')
        # Пресеты Q-Fab сразу в настройки, вместо «Файл -> Импорт»
        Copy-Presets (F $C.QFabProfiles) (Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'PrusaSlicer')
        Copy-Folder (F $C.PrinterSettings) (Join-Path $PublicDesktop 'Printer Settings') } }
}

if ($Check) { if (Test-Bundle) { exit 0 } else { exit 1 } }

# --- Права и журнал -----------------------------------------------------------
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
           ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Write-Host 'Нужны права администратора. Запустите «Установить.cmd».'; exit 1 }
if (-not [Environment]::Is64BitOperatingSystem) { Write-Host 'Нужна 64-битная Windows.'; exit 1 }

$Log = Join-Path $Root 'install.log'
Start-Transcript -Path $Log -Force | Out-Null
Write-Host "=== Установка ПО ROBBO для Windows, версия установщика $InstallerVersion ==="
Write-Host "Начало: $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss')"
Write-Host "Windows: $((Get-CimInstance Win32_OperatingSystem).Caption) $([Environment]::OSVersion.Version)"
Write-Host "Пользователь: $env:USERNAME"

if (-not (Test-Bundle)) { Stop-Transcript | Out-Null; exit 1 }
New-Item -ItemType Directory -Force -Path $Dest, $CommonPrograms | Out-Null

# --- Вспомогательные функции --------------------------------------------------
function F([string]$name) { Join-Path $Files $name }

function Run([string]$exe, [string[]]$arguments, [int[]]$okCodes = @(0, 3010)) {
    Write-Host "  запуск: $(Split-Path -Leaf $exe) $($arguments -join ' ')"
    $p = Start-Process -FilePath $exe -ArgumentList $arguments -Wait -PassThru
    if ($okCodes -notcontains $p.ExitCode) { throw "код выхода $($p.ExitCode)" }
}

# Установщик Robbo Scratch даже в тихом режиме открывает Zadig (драйвер донгла
# Crazyradio) и ждёт его закрытия. Закрываем Zadig сами; ярлык «Установить драйвер
# Crazyradio» остаётся в меню Пуск -> Robbo.
function Run-ClosingZadig([string]$exe, [string[]]$arguments) {
    Write-Host "  запуск: $(Split-Path -Leaf $exe) $($arguments -join ' ')"
    $p = Start-Process -FilePath $exe -ArgumentList $arguments -PassThru
    while (-not $p.HasExited) {
        Get-Process -Name zadig* -ErrorAction SilentlyContinue | ForEach-Object {
            Write-Host '  закрываю Zadig (драйвер Crazyradio ставится позже из меню Пуск)'
            $_ | Stop-Process -Force
        }
        Start-Sleep -Seconds 2
    }
    if (@(0, 3010) -notcontains $p.ExitCode) { throw "код выхода $($p.ExitCode)" }
}

function Shortcut([string]$name, [string]$target, [string]$icon = $target, [string]$workdir = (Split-Path -Parent $target)) {
    $sh = New-Object -ComObject WScript.Shell
    foreach ($dir in @($PublicDesktop, $CommonPrograms)) {
        $lnk = $sh.CreateShortcut((Join-Path $dir "$name.lnk"))
        $lnk.TargetPath = $target
        $lnk.WorkingDirectory = $workdir
        $lnk.IconLocation = $icon
        $lnk.Save()
    }
}

function Copy-Presets([string]$src, [string]$dst) {
    foreach ($t in 'print', 'filament', 'printer') {
        $from = Join-Path $src $t
        if (-not (Test-Path $from)) { continue }
        $to = Join-Path $dst $t
        New-Item -ItemType Directory -Force -Path $to | Out-Null
        Copy-Item (Join-Path $from '*.ini') $to -Force
    }
}

function Copy-Folder([string]$src, [string]$dst) {
    if (Test-Path -LiteralPath $dst) { Remove-Item -LiteralPath $dst -Recurse -Force }
    Copy-Item -LiteralPath $src -Destination $dst -Recurse -Force
}

$ok = @(); $fail = @()
foreach ($key in $Steps.Keys) {
    if ($Only -and ($Only -notcontains $key)) { continue }
    $s = $Steps[$key]
    Write-Host ''
    Write-Host ('=' * 66)
    Write-Host ">>> $($s.Title)"
    try {
        & $s.Do
        $ok += $s.Title
        Write-Host "<<< $($s.Title) — готово" -ForegroundColor Green
    } catch {
        $fail += $s.Title
        Write-Host "<<< $($s.Title) — ОШИБКА: $($_.Exception.Message)" -ForegroundColor Red
    }
}

Write-Host ''
Write-Host ('=' * 66)
Write-Host "ИТОГ ($(Get-Date -Format 'dd.MM.yyyy HH:mm'))"
$ok   | ForEach-Object { Write-Host "  [ OK ]   $_" -ForegroundColor Green }
$fail | ForEach-Object { Write-Host "  [ОШИБКА] $_" -ForegroundColor Red }
Write-Host "Журнал: $Log"
if ($fail.Count -eq 0) {
    Write-Host 'Всё установлено. Перезагрузите компьютер.'
    $code = 0
} else {
    Write-Host 'Часть программ не установилась. Запустите «Установить.cmd» ещё раз;'
    Write-Host 'если ошибка повторится — пришлите install.log в отдел ПО ROBBO.'
    $code = 1
}
Stop-Transcript | Out-Null
exit $code
