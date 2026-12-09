#!/bin/bash
# Прогон mos12/install.sh в контейнере ROSA 2021.1 (база МОС 12) под WSL.
# Репозитории переключаются на зеркало МОС (repo.os.mos.ru: rosa2021.1 + mos2021.1),
# создаётся пользователь test с «Рабочим столом», затем ставится комплект и
# проверяется результат. Графику и USB так не проверить — только пакеты и файлы.
#
#   bash run-test.sh /путь/к/ROBBO_MOS12 /путь/к/папке/для/отчёта
set -u
BUNDLE="${1:?путь к ROBBO_MOS12}"
OUT="${2:?папка для отчёта}"
mkdir -p "$OUT"
# Необязательный прокси (например, в обход VPN-туннеля на машине разработчика)
if [ -n "${TEST_PROXY:-}" ]; then
    export http_proxy="$TEST_PROXY" https_proxy="$TEST_PROXY" HTTP_PROXY="$TEST_PROXY" HTTPS_PROXY="$TEST_PROXY"
    grep -q "^proxy=" /etc/dnf/dnf.conf || echo "proxy=$TEST_PROXY" >> /etc/dnf/dnf.conf
fi
exec > >(tee "$OUT/container-run.log") 2>&1

echo "=== Подготовка контейнера ==="
rm -f /etc/yum.repos.d/*.repo
for sect in main contrib non-free; do
cat > /etc/yum.repos.d/mos-rosa-$sect.repo <<EOF
[rosa-$sect]
name=ROSA 2021.1 $sect (зеркало МОС)
baseurl=https://repo.os.mos.ru/rosa2021.1/repository/x86_64/$sect/release/
gpgcheck=0
enabled=1
EOF
done
for sect in main non-free; do
cat > /etc/yum.repos.d/mos-$sect.repo <<EOF
[mos-$sect]
name=MOS 2021.1 $sect
baseurl=https://repo.os.mos.ru/mos2021.1/x86_64/$sect/release/
gpgcheck=0
enabled=1
EOF
done
dnf -y makecache
dnf -y install sudo xdg-user-dirs shadow-utils passwd procps-ng which findutils >/dev/null
id test >/dev/null 2>&1 || useradd -m test
sudo -u test mkdir -p "/home/test/Рабочий стол"
printf 'XDG_DESKTOP_DIR="$HOME/Рабочий стол"\n' | sudo -u test tee /home/test/.config/user-dirs.dirs >/dev/null 2>&1 \
  || { sudo -u test mkdir -p /home/test/.config; printf 'XDG_DESKTOP_DIR="$HOME/Рабочий стол"\n' > /home/test/.config/user-dirs.dirs; chown test: /home/test/.config/user-dirs.dirs; }

echo "=== Установка ==="
WORK=/root/ROBBO_MOS12
rm -rf "$WORK"; cp -r "$BUNDLE" "$WORK"
t0=$(date +%s)
SUDO_USER=test bash "$WORK/install.sh"
code=$?
cp -f "$WORK/install.log" "$OUT/install.log"
echo "Код выхода: $code, время: $(( ($(date +%s) - t0) / 60 )) мин"

echo "=== Проверки ==="
D="/home/test/Рабочий стол"
chk() { if eval "$2"; then echo "OK   $1"; else echo "НЕТ  $1"; fi; }
{
chk "Robbo Scratch (rpm)"            "rpm -q robboScratch >/dev/null"
chk "Robbo Junior (rpm)"             "rpm -q robboJunior >/dev/null"
chk "Arduino 1.8.19"                 "rpm -q arduino >/dev/null"
chk "Arduino 1.0.5 + ArduBlock"      "ls /opt/arduino-1.0.5/tools/ArduBlockTool/tool/*.jar >/dev/null"
chk "Processing"                     "test -x /opt/processing-3.5.4/processing"
chk "FreeCAD"                        "rpm -q freecad >/dev/null"
chk "KiCad"                          "rpm -q kicad >/dev/null"
chk "GCompris"                       "rpm -q gcompris >/dev/null"
chk "Inkscape"                       "rpm -q inkscape >/dev/null"
chk "Инструменты Gcode"              "test -f /usr/share/inkscape/extensions/other/gcodetools/gcodetools.py"
chk "Gcodetools импортируется"       "cd /usr/share/inkscape/extensions && python3 -c 'import sys; sys.path[:0]=[\".\", \"other/gcodetools\"]; import gcodetools' 2>/dev/null"
chk "Mono WinForms"                  "rpm -q mono-winforms >/dev/null"
chk "Repetier-Host"                  "test -x /opt/RepetierHost/repetierHost && test -f /opt/RepetierHost/RepetierHost.exe"
chk "Slic3r запускается (--version)" "cd / && /opt/RepetierHost/Slic3r/Slic3r --version 2>/dev/null | grep -q 1.3.0"
chk "Slic3r: профиль Мини"           "test -f '/home/test/.Slic3r/printer/Robbo 3d MINI.ini'"
chk "Repetier: workdir пользователя" "grep -q /home/test/.local/share/RepetierHost /home/test/.mono/registry/CurrentUser/software/repetier/values.xml"
chk "Repetier: принтер Мини"         "grep -A1 currentPrinter /home/test/.mono/registry/CurrentUser/software/repetier/values.xml | grep -q robbo_mini"
chk "PrusaSlicer (flatpak)"          "flatpak info --system com.prusa3d.PrusaSlicer >/dev/null 2>&1"
chk "PrusaSlicer: профили Q-Fab"     "test -f /home/test/.var/app/com.prusa3d.PrusaSlicer/config/PrusaSlicer/printer/ROBBO_QFAB_LEFT_NF.ini"
chk "Пользователь в dialout"         "id -nG test | grep -qw dialout"
chk "Файлы в домашней папке — test"  "! find /home/test -not -user test | grep -q ."
chk "Printer Settings на столе"      "test -f \"$D/Printer Settings/ROBBO_3D-PRINTER_MINI_Slic3r_config_bundle.ini\""
echo "Ярлыки на рабочем столе:"; ls -la "$D"
echo "Чужие файлы в /home/test:"; find /home/test -not -user test | head -20
} | tee "$OUT/report.txt"

echo "=== Повторный запуск (идемпотентность) ==="
SUDO_USER=test bash "$WORK/install.sh" > "$OUT/install-rerun.log" 2>&1
echo "Код повторного запуска: $?" | tee -a "$OUT/report.txt"
tail -20 "$OUT/install-rerun.log" >> "$OUT/report.txt"
