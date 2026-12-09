# Прогон windows/install.ps1 в Windows Sandbox (чистая Windows 11, каждый запуск с нуля).
# Запускается из robbo-test.wsb. Комплект смонтирован только для чтения в C:\bundle,
# результаты пишутся в C:\out (папка хоста tests-out).

$ErrorActionPreference = 'Continue'
$out = 'C:\out'
New-Item -ItemType Directory -Force -Path $out | Out-Null
Start-Transcript -Path "$out\sandbox-transcript.log" -Force | Out-Null

Write-Host 'Копирую комплект в C:\ROBBO_Windows (в смонтированной папке нельзя писать журнал)…'
robocopy C:\bundle C:\ROBBO_Windows /E /NFL /NDL /NJH /NJS | Out-Null

$t0 = Get-Date
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\ROBBO_Windows\install.ps1
$code = $LASTEXITCODE
$min = [int]((Get-Date) - $t0).TotalMinutes
Copy-Item C:\ROBBO_Windows\install.log "$out\install.log" -Force -ErrorAction SilentlyContinue

# --- Проверки результата -----------------------------------------------------
$checks = [ordered]@{}
function Check([string]$name, [scriptblock]$test) {
    try { $checks[$name] = [bool](& $test) } catch { $checks[$name] = $false }
}
$pf = $env:ProgramFiles
$appdata = [Environment]::GetFolderPath('ApplicationData')
$pub = [Environment]::GetFolderPath('CommonDesktopDirectory')

Check 'Robbo Scratch установлен'         { Test-Path "$pf\robboScratch\*.exe" }
Check 'Robbo Junior установлен'          { Test-Path "$pf\robboJunior" }
Check 'Arduino 1.8.19'                   { Test-Path "${env:ProgramFiles(x86)}\Arduino\arduino.exe" -or (Test-Path "$pf\Arduino\arduino.exe") }
Check 'Arduino 1.0.5 + ArduBlock'        { Test-Path "$pf\Robbo\arduino-1.0.5-r2\tools\ArduBlockTool\tool\ardublock-all.jar" }
Check 'Processing'                       { Test-Path "$pf\Robbo\processing-3.5.4\processing.exe" }
Check 'FreeCAD'                          { Get-ChildItem "$pf" -Filter 'FreeCAD*' -Directory | Where-Object { Test-Path "$($_.FullName)\bin\FreeCAD.exe" } }
Check 'KiCad'                            { Get-ChildItem "$pf\KiCad" -Recurse -Filter kicad.exe -ErrorAction SilentlyContinue | Select-Object -First 1 }
Check 'Inkscape'                         { Test-Path "$pf\Inkscape\bin\inkscape.exe" }
Check 'Inkscape: Инструменты Gcode'      { (Get-Content "$pf\Inkscape\share\inkscape\extensions\other\gcodetools\gcodetools.py" -Raw) -match 'robbo|ROBBO|Robbo' }
Check 'GCompris'                         { Get-ChildItem "$pf" -Filter 'GCompris*' -Directory | Select-Object -First 1 }
Check 'VS Code'                          { Test-Path "$pf\Microsoft VS Code\Code.exe" }
Check 'Repetier-Host'                    { Get-ChildItem "$pf", "${env:ProgramFiles(x86)}" -Filter 'Repetier*' -Directory -ErrorAction SilentlyContinue | Select-Object -First 1 }
Check 'Slic3r: профиль Мини'             { Test-Path "$appdata\Slic3r\printer\Robbo 3d MINI.ini" }
Check 'PrusaSlicer 2.9.6'                { Test-Path "$pf\Robbo\PrusaSlicer-2.9.6\prusa-slicer.exe" }
Check 'PrusaSlicer: профили Q-Fab'       { Test-Path "$appdata\PrusaSlicer\printer\ROBBO_QFAB_LEFT_NF.ini" }
Check 'Printer Settings на рабочем столе'{ Test-Path "$pub\Printer Settings\ROBBO_3D-PRINTER_MINI_Slic3r_config_bundle.ini" }
Check 'Zadig не висит'                   { -not (Get-Process zadig* -ErrorAction SilentlyContinue) }

$report = @("Код выхода install.ps1: $code", "Время: $min мин", '')
foreach ($k in $checks.Keys) { $report += ('{0,-6} {1}' -f ($(if ($checks[$k]) { 'OK' } else { 'НЕТ' })), $k) }
$report += '', 'Ярлыки на общем рабочем столе:'
$report += Get-ChildItem $pub | ForEach-Object { "  $($_.Name)" }
$report += '', 'Ярлыки на рабочем столе пользователя:'
$report += Get-ChildItem ([Environment]::GetFolderPath('Desktop')) | ForEach-Object { "  $($_.Name)" }
$report += '', 'Установленные программы (Uninstall):'
$report += Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
    Where-Object DisplayName | Sort-Object DisplayName | ForEach-Object { "  $($_.DisplayName) $($_.DisplayVersion)" }
$report | Set-Content "$out\report.txt" -Encoding UTF8

# Снимок экрана — видно, не осталось ли открытых окон/диалогов
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$b = [Windows.Forms.Screen]::PrimaryScreen.Bounds
$bmp = New-Object Drawing.Bitmap $b.Width, $b.Height
[Drawing.Graphics]::FromImage($bmp).CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size)
$bmp.Save("$out\screen-after.png")

Stop-Transcript | Out-Null
'done' | Set-Content "$out\DONE"
