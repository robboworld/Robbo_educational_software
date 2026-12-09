#!/bin/bash
# Установка учебного ПО ROBBO на МОС 12 (ROSA 2021.1, dnf).
#
# Запуск из каталога дистрибутива:
#   sudo bash install.sh              — установить всё для пользователя, вызвавшего sudo
#   sudo bash install.sh --user NAME  — установить для другого пользователя (из-под root)
#   bash install.sh --check           — только проверить комплектность дистрибутива
#
# Скрипт не останавливается на первой ошибке: каждая программа ставится отдельно,
# в конце печатается отчёт. Полный журнал — install.log рядом со скриптом.

set -u

BUNDLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FILES_DIR="$BUNDLE_DIR/files"
INSTALLER_VERSION="2026.12.09"

# shellcheck source=components.conf
source "$BUNDLE_DIR/components.conf"

TARGET_USER=""
CHECK_ONLY=0
while [ $# -gt 0 ]; do
    case "$1" in
        --user) TARGET_USER="${2:-}"; shift 2 ;;
        --check) CHECK_ONLY=1; shift ;;
        -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
        *) echo "Неизвестный параметр: $1"; exit 2 ;;
    esac
done

# ---------------------------------------------------------------------------
# Проверка комплектности
# ---------------------------------------------------------------------------
REQUIRED_FILES=(
    "$ROBBO_SCRATCH_RPM" "$ROBBO_JUNIOR_RPM"
    "$RRR1_ARCHIVE" "$ARDUBLOCK_JAR" "$UNITY_HUB_APPIMAGE" "$GCODETOOLS_ARCHIVE"
    "$REPETIERHOST_ARCHIVE" "$REPETIERHOST_DOTFILES_SLIC3RPE" "$REPETIERHOST_DOTFILES_SLIC3R"
    "$REPETIERHOST_DOTFILES_MONO" "$SLIC3R_ARCHIVE" "$PRUSASLICER_ARCHIVE" "$SLIC3R_LOCAL_ARCHIVE"
    "$PRINTER_SETTINGS_ARCHIVE" "$PRUSASLICER_CONFIG_BUNDLE_DIR" "$SLIC3R_CONFIG_BUNDLE_DIR"
)

check_bundle() {
    local missing=0 f
    for f in "${REQUIRED_FILES[@]}"; do
        if [ -e "$FILES_DIR/$f" ]; then
            echo "  есть:  $f"
        else
            echo "  НЕТ:   $f"
            missing=$((missing + 1))
        fi
    done
    if [ "$missing" -gt 0 ]; then
        echo "Не хватает файлов: $missing. Скачайте дистрибутив заново и распакуйте целиком."
        return 1
    fi
    echo "Дистрибутив полный."
}

if [ "$CHECK_ONLY" -eq 1 ]; then
    check_bundle
    exit $?
fi

# ---------------------------------------------------------------------------
# Права, пользователь, журнал
# ---------------------------------------------------------------------------
if [ "$(id -u)" -ne 0 ]; then
    echo "Запустите через sudo:  sudo bash install.sh"
    exit 1
fi

[ -z "$TARGET_USER" ] && TARGET_USER="${SUDO_USER:-}"
if [ -z "$TARGET_USER" ] || [ "$TARGET_USER" = "root" ]; then
    echo "Не удалось определить пользователя, для которого ставить программы."
    echo "Запустите от имени пользователя через sudo или укажите: sudo bash install.sh --user ИМЯ"
    exit 1
fi
if ! id "$TARGET_USER" >/dev/null 2>&1; then
    echo "Пользователь $TARGET_USER не найден."
    exit 1
fi

USER_GROUP="$(id -gn "$TARGET_USER")"
USER_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
USER_DESKTOP="$(sudo -u "$TARGET_USER" xdg-user-dir DESKTOP 2>/dev/null || true)"
if [ -z "$USER_DESKTOP" ] || [ "$USER_DESKTOP" = "$USER_HOME" ]; then
    for d in "Рабочий стол" "Desktop"; do
        [ -d "$USER_HOME/$d" ] && USER_DESKTOP="$USER_HOME/$d" && break
    done
fi
[ -z "$USER_DESKTOP" ] && USER_DESKTOP="$USER_HOME/Рабочий стол"
sudo -u "$TARGET_USER" mkdir -p "$USER_DESKTOP"

LOG_FILE="$BUNDLE_DIR/install.log"
{
    echo "=== Установка ПО ROBBO для МОС 12, версия установщика $INSTALLER_VERSION ==="
    echo "Начало: $(date '+%d.%m.%Y %H:%M:%S')"
    echo "Пользователь: $TARGET_USER, домашний каталог: $USER_HOME, рабочий стол: $USER_DESKTOP"
    grep -E '^(NAME|VERSION)=' /etc/os-release 2>/dev/null
    uname -r
    echo
} > "$LOG_FILE"
exec > >(tee -a "$LOG_FILE") 2>&1

if ! grep -qiE 'rosa|mos' /etc/os-release 2>/dev/null || ! command -v dnf >/dev/null; then
    echo "ВНИМАНИЕ: это не МОС/ROSA с dnf. Скрипт рассчитан на МОС 12."
fi

echo "Проверяю дистрибутив…"
check_bundle || exit 1

# ---------------------------------------------------------------------------
# Вспомогательные функции
# ---------------------------------------------------------------------------
OK_LIST=()
FAIL_LIST=()

step() {   # step "Название" функция
    local title="$1"; shift
    echo
    echo "=================================================================="
    echo ">>> $title"
    echo "=================================================================="
    if "$@"; then
        OK_LIST+=("$title")
        echo "<<< $title — готово"
    else
        FAIL_LIST+=("$title")
        echo "<<< $title — ОШИБКА (подробности выше)"
    fi
}

dnf_install() {
    dnf -y install "$@"
}

# Ярлык на рабочий стол пользователя. В KDE ярлык запускается без вопросов,
# если файл исполняемый и принадлежит пользователю.
desktop_shortcut() {   # desktop_shortcut /путь/к/файлу.desktop
    local src="$1" dst
    [ -f "$src" ] || { echo "нет файла ярлыка: $src"; return 1; }
    dst="$USER_DESKTOP/$(basename "$src")"
    cp -f "$src" "$dst"
    chown "$TARGET_USER:$USER_GROUP" "$dst"
    chmod 755 "$dst"
}

# Первый найденный .desktop из меню по списку имён
menu_shortcut() {
    local name
    for name in "$@"; do
        if [ -f "/usr/share/applications/$name" ]; then
            desktop_shortcut "/usr/share/applications/$name"
            return $?
        fi
    done
    echo "не найден ярлык в меню: $*"
    return 1
}

write_desktop() {   # write_desktop файл Имя Команда Значок [Категории]
    cat > "/usr/share/applications/$1" <<EOF
[Desktop Entry]
Type=Application
Name=$2
Exec=$3
Icon=$4
Terminal=false
Categories=${5:-Education;Development;}
EOF
    chmod 644 "/usr/share/applications/$1"
}

# ---------------------------------------------------------------------------
# Шаги установки
# ---------------------------------------------------------------------------
do_repo_check() {
    echo "Обновляю списки пакетов (нужен интернет)…"
    dnf -y makecache
}

do_base() {
    dnf_install $DNF_PACKAGES_BASE || return 1
    # Доступ к последовательным портам (роботы, Arduino, принтер)
    usermod -aG dialout "$TARGET_USER"
}

do_robbo_scratch() {
    dnf_install "$FILES_DIR/$ROBBO_SCRATCH_RPM" || return 1
    menu_shortcut robboScratch.desktop
}

do_robbo_junior() {
    dnf_install "$FILES_DIR/$ROBBO_JUNIOR_RPM" || return 1
    menu_shortcut robboJunior.desktop
}

do_freecad()  { dnf_install freecad  && menu_shortcut freecad.desktop org.freecad.FreeCAD.desktop; }
do_kicad()    { dnf_install kicad    && menu_shortcut org.kicad.kicad.desktop kicad.desktop; }
do_inkscape() {
    dnf_install inkscape $DNF_PACKAGES_GCODETOOLS || return 1
    tar -xzf "$FILES_DIR/$GCODETOOLS_ARCHIVE" -C /usr/share/inkscape/extensions --no-same-owner || return 1
    chmod 644 /usr/share/inkscape/extensions/gcodetools*
    menu_shortcut org.inkscape.Inkscape.desktop inkscape.desktop
}
do_gcompris() { dnf_install gcompris && menu_shortcut org.kde.gcompris.desktop; }
do_arduino()  { dnf_install arduino  && menu_shortcut cc.arduino.arduinoide.desktop; }

do_rrr1() {   # Arduino IDE 1.0.5 + ArduBlock, Processing 3.5.4
    dnf_install $DNF_PACKAGES_JAVA || return 1
    rm -rf /opt/arduino-1.0.5 /opt/processing-3.5.4
    tar --warning=no-unknown-keyword -xzf "$FILES_DIR/$RRR1_ARCHIVE" -C /opt arduino-1.0.5 processing-3.5.4 || return 1
    chown -R root:root /opt/arduino-1.0.5 /opt/processing-3.5.4
    chmod -R a+rX /opt/arduino-1.0.5 /opt/processing-3.5.4

    mkdir -p /opt/arduino-1.0.5/tools/ArduBlockTool/tool
    cp -f "$FILES_DIR/$ARDUBLOCK_JAR" /opt/arduino-1.0.5/tools/ArduBlockTool/tool/
    chmod 644 /opt/arduino-1.0.5/tools/ArduBlockTool/tool/*.jar

    write_desktop robbo-arduino-1.0.5.desktop "Arduino 1.0.5 + ArduBlock"         /opt/arduino-1.0.5/arduino /opt/arduino-1.0.5/lib/icons/256x256/apps/arduino.png
    write_desktop robbo-processing.desktop "Processing 3.5.4" \
        /opt/processing-3.5.4/processing /opt/processing-3.5.4/lib/icons/pde-256.png
    desktop_shortcut /usr/share/applications/robbo-arduino-1.0.5.desktop
    desktop_shortcut /usr/share/applications/robbo-processing.desktop
}

do_unity_hub() {
    dnf_install $DNF_PACKAGES_APPIMAGE || return 1
    mkdir -p /opt/unityhub
    install -m 755 "$FILES_DIR/$UNITY_HUB_APPIMAGE" /opt/unityhub/UnityHub.AppImage
    write_desktop robbo-unityhub.desktop "Unity Hub" "/opt/unityhub/UnityHub.AppImage --no-sandbox" \
        applications-development "Development;"
    desktop_shortcut /usr/share/applications/robbo-unityhub.desktop
}

do_repetierhost() {
    dnf_install $DNF_PACKAGES_REPETIER || return 1
    local rh=/opt/RepetierHost
    rm -rf "$rh"
    tar -xzf "$FILES_DIR/$REPETIERHOST_ARCHIVE" -C /opt || return 1
    cp -f "$rh/plugins/CuraEngine/CuraEngine64" "$rh/plugins/CuraEngine/CuraEngine"
    tar -xjf "$FILES_DIR/$SLIC3R_ARCHIVE" -C "$rh" || return 1
    tar -xjf "$FILES_DIR/$PRUSASLICER_ARCHIVE" -C "$rh" || return 1
    printf '#!/bin/sh\ncd %s\nexec mono RepetierHost.exe -home %s "$@"\n' "$rh" "$rh" > "$rh/repetierHost"
    chown -R root:root "$rh"
    chmod -R a+rX "$rh"
    chmod 755 "$rh/repetierHost" "$rh/plugins/CuraEngine/CuraEngine"
    ln -sf "$rh/repetierHost" /usr/bin/repetierHost
    [ -f "$rh/RepetierHostMimeTypes.xml" ] && cp -f "$rh/RepetierHostMimeTypes.xml" /usr/share/mime/packages/ \
        && update-mime-database /usr/share/mime >/dev/null 2>&1
    write_desktop repetier-RepetierHost.desktop "Repetier-Host" "$rh/repetierHost" \
        "$rh/repetier-logo.png" "Graphics;3DGraphics;"
    desktop_shortcut /usr/share/applications/repetier-RepetierHost.desktop
}

do_printer_settings() {   # профили Robbo 3D mini / Protos для пользователя
    local h="$USER_HOME" workdir="$USER_HOME/.local/share/RepetierHost" f
    rm -rf "$h/.mono" "$h/.Slic3r" "$h/.Slic3rPE" "$workdir"
    for f in "$REPETIERHOST_DOTFILES_SLIC3RPE" "$REPETIERHOST_DOTFILES_SLIC3R" "$REPETIERHOST_DOTFILES_MONO"; do
        tar -xzf "$FILES_DIR/$f" -C "$h" || return 1
    done
    mkdir -p "$workdir"
    tar -xzf "$FILES_DIR/$SLIC3R_LOCAL_ARCHIVE" -C "$workdir" || return 1
    cp -rf "$FILES_DIR/$PRUSASLICER_CONFIG_BUNDLE_DIR" "$FILES_DIR/$SLIC3R_CONFIG_BUNDLE_DIR" "$h/"
    tar -xzf "$FILES_DIR/$PRINTER_SETTINGS_ARCHIVE" -C "$USER_DESKTOP" || return 1

    # В архивах настроек зашито имя пользователя robboclub и рабочий каталог /home/test
    grep -rlZ -e robboclub -e /home/test "$h/.mono" "$h/.Slic3r" "$h/.Slic3rPE" 2>/dev/null \
        | xargs -0 -r sed -i -e "s|/home/robboclub|$h|g" -e "s|/home/test|$h|g" -e "s|robboclub|$TARGET_USER|g"
    local reg="$h/.mono/registry/CurrentUser/software/repetier/values.xml"
    [ -f "$reg" ] && xmlstarlet ed --inplace -u "/values/value[@name='workdir']" -v "$workdir" "$reg"

    chown -R "$TARGET_USER:$USER_GROUP" "$h/.mono" "$h/.Slic3r" "$h/.Slic3rPE" "$h/.local" \
        "$h/$PRUSASLICER_CONFIG_BUNDLE_DIR" "$h/$SLIC3R_CONFIG_BUNDLE_DIR" "$USER_DESKTOP/Printer Settings"
}

# ---------------------------------------------------------------------------
# Порядок установки
# ---------------------------------------------------------------------------
step "Проверка репозиториев МОС"          do_repo_check
if [ ${#FAIL_LIST[@]} -gt 0 ]; then
    echo "Нет доступа к репозиториям МОС. Проверьте интернет и запустите скрипт ещё раз."
    exit 1
fi
step "Базовые пакеты и доступ к портам"   do_base
step "Robbo Scratch"                      do_robbo_scratch
step "Robbo Junior"                       do_robbo_junior
step "Arduino IDE 1.8.19"                 do_arduino
step "Arduino 1.0.5 + ArduBlock, Processing" do_rrr1
step "FreeCAD"                            do_freecad
step "KiCad"                              do_kicad
step "Inkscape (с Gcodetools)"            do_inkscape
step "GCompris"                           do_gcompris
step "Unity Hub"                          do_unity_hub
step "Repetier-Host"                      do_repetierhost
step "Настройки принтеров Robbo 3D mini и Protos" do_printer_settings

update-desktop-database -q /usr/share/applications 2>/dev/null || true

echo
echo "=================================================================="
echo "ИТОГ ($(date '+%d.%m.%Y %H:%M'))"
for s in "${OK_LIST[@]}";   do echo "  [ OK ]   $s"; done
for s in "${FAIL_LIST[@]+"${FAIL_LIST[@]}"}"; do echo "  [ОШИБКА] $s"; done
echo "Журнал: $LOG_FILE"
if [ ${#FAIL_LIST[@]} -eq 0 ]; then
    echo "Всё установлено. Перезайдите в систему (или перезагрузите компьютер),"
    echo "чтобы заработал доступ к роботам и Arduino по USB."
    exit 0
else
    echo "Часть программ не установилась. Запустите скрипт ещё раз; если ошибка"
    echo "повторится — пришлите файл install.log в отдел ПО ROBBO."
    exit 1
fi
