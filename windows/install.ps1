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
    [string[]]$Only,
    [string]$LogPath        # по умолчанию install.log рядом со скриптом
)

$ErrorActionPreference = 'Stop'
$Only = @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$InstallerVersion = '2026.12.09'
$Root  = Split-Path -Parent $MyInvocation.MyCommand.Path
$Files = Join-Path $Root 'files'
$Dest  = Join-Path $env:ProgramFiles 'Robbo'          # переносные программы
$PublicDesktop = [Environment]::GetFolderPath('CommonDesktopDirectory')
$CommonPrograms = Join-Path ([Environment]::GetFolderPath('CommonPrograms')) 'Robbo'

# --- Состав дистрибутива (меняйте имена файлов здесь) -----------------------
$C = @{
    RobboScratch   = 'robboScratch-3.138.3-alpha-x64.exe'
    RobboJunior    = 'robboJunior-1.0.0-alpha.4-x64.exe'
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

# Папки проверяем по файлу внутри: пустая или обрезанная папка не должна проходить проверку
$Markers = @{
    Arduino105Dir = 'lib\pde.jar'; ProcessingDir = 'lib\pde.jar'; ArduinoCerts = 'sert1.cer'
    MiniProfiles = 'printer\Robbo 3d MINI.ini'; QFabProfiles = 'printer\ROBBO_QFAB_LEFT_NF.ini'
    Slic3rSettings = 'slic3r.ini'; PrinterSettings = 'ROBBO_3D-PRINTER_MINI_Slic3r_config_bundle.ini'
}

function Test-Bundle {
    $missing = 0
    $keys = foreach ($k in $Steps.Keys) { if (-not $Only -or $Only -contains $k) { $Steps[$k].Need } }
    foreach ($k in $keys | Sort-Object -Unique) {
        $p = Join-Path $Files $C[$k]
        if ($Markers.ContainsKey($k)) { $p = Join-Path $p $Markers[$k] }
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
        Run-Unattended (F $C.RobboScratch) @('/S') 'Robbo Scratch' } }

    RobboJunior = @{ Need = @('RobboJunior'); Title = 'Robbo Junior'; Do = {
        Run-Unattended (F $C.RobboJunior) @('/S') 'Robbo Junior' } }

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
        $extRoot = Join-Path $env:ProgramFiles 'Inkscape\share\inkscape\extensions'
        $found = Get-ChildItem $extRoot -Recurse -Filter gcodetools.py -ErrorAction SilentlyContinue | Select-Object -First 1
        $ext = if ($found) { $found.DirectoryName } else { Join-Path $extRoot 'other\gcodetools' }
        New-Item -ItemType Directory -Force -Path $ext | Out-Null
        Write-Host "  папка расширения: $ext"
        $tmp = Join-Path $env:TEMP 'robbo-gcodetools'
        if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
        Expand-Archive -LiteralPath (F $C.GcodetoolsRobbo) -DestinationPath $tmp
        Get-ChildItem $ext -File | Remove-Item -Force
        Get-ChildItem $tmp -Recurse -File -Include 'gcodetools.py', '*.inx' | Copy-Item -Destination $ext -Force
        Remove-Item $tmp -Recurse -Force } }

    GCompris = @{ Need = @('GCompris'); Title = 'GCompris 26.2'; Do = {
        Run (F $C.GCompris) @('/S')
        Shortcut 'GCompris' (Find-Exe 'GCompris*' 'gcompris*.exe') } }

    VSCode = @{ Need = @('VSCode'); Title = 'Visual Studio Code'; Do = {
        Run (F $C.VSCode) @('/VERYSILENT', '/NORESTART', '/SUPPRESSMSGBOXES', '/MERGETASKS=!runcode,desktopicon,addtopath') } }

    Mini = @{ Need = @('RepetierHost','Slic3rSettings','MiniProfiles','PrinterSettings'); Title = 'Repetier-Host + Slic3r для принтера Мини'; Do = {
        Run (F $C.RepetierHost) @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/SP-', '/LANG=russian')
        Shortcut 'Repetier-Host' (Find-Exe 'Repetier*' 'RepetierHost.exe')
        foreach ($r in Roaming-Dirs) {
            $slic3r = Join-Path $r 'Slic3r'
            New-Item -ItemType Directory -Force -Path $slic3r | Out-Null
            Copy-Item (Join-Path (F $C.Slic3rSettings) '*') $slic3r -Recurse -Force
            Copy-Presets (F $C.MiniProfiles) $slic3r
        }
        Copy-Folder (F $C.PrinterSettings) (Join-Path $PublicDesktop 'Printer Settings') } }

    QFab = @{ Need = @('PrusaSlicerZip','QFabProfiles','PrinterSettings'); Title = 'PrusaSlicer 2.9.6 для принтера Q-Fab'; Do = {
        $d = Join-Path $Dest 'PrusaSlicer-2.9.6'
        if (Test-Path $d) { Remove-Item $d -Recurse -Force }
        Expand-Archive -LiteralPath (F $C.PrusaSlicerZip) -DestinationPath $Dest -Force
        if (-not (Test-Path (Join-Path $d 'prusa-slicer.exe'))) { throw "нет prusa-slicer.exe в $d" }
        Shortcut 'PrusaSlicer 2.9.6' (Join-Path $d 'prusa-slicer.exe')
        # Пресеты Q-Fab сразу в настройки, вместо «Файл -> Импорт»
        foreach ($r in Roaming-Dirs) { Copy-Presets (F $C.QFabProfiles) (Join-Path $r 'PrusaSlicer') }
        Copy-Folder (F $C.PrinterSettings) (Join-Path $PublicDesktop 'Printer Settings') } }
}

$unknown = $Only | Where-Object { -not $Steps.Contains($_) }
if ($unknown) { Write-Host "Нет таких шагов: $($unknown -join ', '). Есть: $($Steps.Keys -join ', ')"; exit 2 }

if ($Check) { if (Test-Bundle) { exit 0 } else { exit 1 } }

# --- Права и журнал -----------------------------------------------------------
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
           ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Write-Host 'Нужны права администратора. Запустите «Установить.cmd».'; exit 1 }
if (-not [Environment]::Is64BitOperatingSystem) { Write-Host 'Нужна 64-битная Windows.'; exit 1 }

$Log = if ($LogPath) { $LogPath } else { Join-Path $Root 'install.log' }
# Комплект может лежать на флешке только для чтения — тогда журнал во временную папку
try { [IO.File]::AppendAllText($Log, '') } catch { $Log = Join-Path $env:TEMP 'robbo-install.log' }
Start-Transcript -Path $Log -Force | Out-Null
Write-Host "=== Установка ПО ROBBO для Windows, версия установщика $InstallerVersion ==="
Write-Host "Начало: $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss')"
Write-Host "Windows: $((Get-CimInstance Win32_OperatingSystem).Caption) $([Environment]::OSVersion.Version)"
Write-Host "Пользователь: $env:USERNAME"

if (-not (Test-Bundle)) { Stop-Transcript | Out-Null; exit 1 }
New-Item -ItemType Directory -Force -Path $Dest, $CommonPrograms | Out-Null
# Если архив скачан из интернета, у файлов метка зоны, и каждый установщик
# останавливается на предупреждении безопасности. Снимаем метку заранее.
Get-ChildItem -LiteralPath $Root -Recurse -File | Unblock-File -ErrorAction SilentlyContinue

# --- Вспомогательные функции --------------------------------------------------
function F([string]$name) { Join-Path $Files $name }

function Run([string]$exe, [string[]]$arguments, [int[]]$okCodes = @(0, 1641, 3010)) {
    Write-Host "  запуск: $(Split-Path -Leaf $exe) $($arguments -join ' ')"
    # 1618 — идёт другая установка (часто Windows Update на новом ноутбуке): ждём и повторяем
    for ($try = 1; $try -le 10; $try++) {
        $p = Start-Process -FilePath $exe -ArgumentList $arguments -PassThru
        $null = $p.Handle            # без этого в PowerShell 5.1 ExitCode может быть пустым
        $p.WaitForExit()
        if ($p.ExitCode -ne 1618) { break }
        Write-Host '  идёт другая установка Windows, жду минуту и повторяю…'
        Start-Sleep -Seconds 60
    }
    if ($okCodes -notcontains $p.ExitCode) { throw "код выхода $($p.ExitCode)" }
}

Add-Type @"
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class RobboWin {
    delegate bool EnumProc(IntPtr h, IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h, EnumProc f, IntPtr p);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    // Закрыть окно сообщения: нажать первую кнопку (OK), иначе WM_CLOSE
    public static void Dismiss(IntPtr dlg) {
        IntPtr btn = IntPtr.Zero;
        EnumChildWindows(dlg, (c, q) => { if (Cls(c) == "Button") { btn = c; return false; } return true; }, IntPtr.Zero);
        if (btn != IntPtr.Zero) PostMessage(btn, 0x00F5, IntPtr.Zero, IntPtr.Zero);   // BM_CLICK
        else PostMessage(dlg, 0x0010, IntPtr.Zero, IntPtr.Zero);                      // WM_CLOSE
    }
    static string Cls(IntPtr h) { var s = new StringBuilder(256); GetClassName(h, s, 256); return s.ToString(); }
    static string Txt(IntPtr h) { var s = new StringBuilder(2048); GetWindowText(h, s, 2048); return s.ToString(); }
    // Видимые диалоги (#32770) процесса: дескриптор и весь текст
    public static List<KeyValuePair<IntPtr,string>> Dialogs(uint pid) {
        var r = new List<KeyValuePair<IntPtr,string>>();
        EnumWindows((h, p) => {
            uint wp; GetWindowThreadProcessId(h, out wp);
            if (wp == pid && IsWindowVisible(h) && Cls(h) == "#32770") {
                var t = new StringBuilder(Txt(h));
                EnumChildWindows(h, (c, q) => { if (Cls(c) == "Static") { var x = Txt(c); if (x.Length > 0) t.Append(" | ").Append(x); } return true; }, IntPtr.Zero);
                r.Add(new KeyValuePair<IntPtr,string>(h, t.ToString()));
            }
            return true; }, IntPtr.Zero);
        return r;
    }
}
"@

$Warnings = New-Object System.Collections.Generic.List[string]

# Наши установщики (NSIS) в тихом режиме всё равно открывают окна и ждут человека:
# Robbo Scratch — Zadig (драйвер донгла Crazyradio), а при сбое драйверов и Robbo
# Scratch, и Robbo Junior — сообщение «Не все драйверы установлены». Zadig закрываем
# (ярлык остаётся в Пуск -> Robbo), текст сообщений пишем в журнал и в итог, окно
# закрываем кнопкой OK — установка идёт дальше.
function Run-Unattended([string]$exe, [string[]]$arguments, [string]$title) {
    Write-Host "  запуск: $(Split-Path -Leaf $exe) $($arguments -join ' ')"
    $p = Start-Process -FilePath $exe -ArgumentList $arguments -PassThru
    $null = $p.Handle
    $seen = @{}
    while (-not $p.HasExited) {
        Get-Process -Name zadig* -ErrorAction SilentlyContinue | ForEach-Object {
            Write-Host '  закрываю Zadig (драйвер Crazyradio ставится позже из меню Пуск)'
            $_ | Stop-Process -Force -ErrorAction SilentlyContinue
        }
        foreach ($d in [RobboWin]::Dialogs([uint32]$p.Id)) {
            if (-not $seen.ContainsKey($d.Key)) {
                $seen[$d.Key] = 1
                Write-Host "  сообщение установщика: $($d.Value)" -ForegroundColor Yellow
                $Warnings.Add("${title}: $($d.Value)")
            }
            [RobboWin]::Dismiss($d.Key)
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

# Папки AppData\Roaming: текущего пользователя и профиля по умолчанию — чтобы настройки
# получили и учётные записи, созданные после установки (например, ученические).
function Roaming-Dirs {
    @([Environment]::GetFolderPath('ApplicationData'), (Join-Path $env:SystemDrive 'Users\Default\AppData\Roaming'))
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

# Найти установленную программу: тихие установщики GCompris и Repetier-Host
# не кладут ярлык на рабочий стол — создаём его сами
function Find-Exe([string]$dirPattern, [string]$exe) {
    foreach ($root in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if (-not $root) { continue }
        $hit = Get-ChildItem $root -Directory -Filter $dirPattern -ErrorAction SilentlyContinue |
            ForEach-Object { Get-ChildItem $_.FullName -Recurse -Filter $exe -File -ErrorAction SilentlyContinue } |
            Select-Object -First 1
        if ($hit) { return $hit.FullName }
    }
    throw "не найден $exe после установки"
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
$Warnings | ForEach-Object { Write-Host "  [ВНИМАНИЕ] $_" -ForegroundColor Yellow }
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
