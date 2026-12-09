#!/bin/bash
# Установка учебного ПО ROBBO на МОС 12 (ROSA 2021.1, dnf).
#
# Запуск из каталога дистрибутива:
#   sudo bash install.sh                  — установить всё для пользователя, вызвавшего sudo
#   sudo bash install.sh --only mini      — только выбранные шаги (через запятую, см. --list)
#   sudo bash install.sh --user NAME      — установить для другого пользователя (из-под root)
#   bash install.sh --check [--only ...]  — только проверить комплектность дистрибутива
#   bash install.sh --list                — список шагов
#
# Скрипт не останавливается на первой ошибке: каждая программа ставится отдельно,
# в конце печатается отчёт. Полный журнал — install.log рядом со скриптом.

set -u

BUNDLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FILES_DIR="$BUNDLE_DIR/files"
INSTALLER_VERSION="2026.12.09"

# shellcheck source=components.conf
source "$BUNDLE_DIR/components.conf"

# ---------------------------------------------------------------------------
# Шаги: ключ | название | функция | нужные файлы из files/
# ---------------------------------------------------------------------------
STEPS=(
    "base|Базовые пакеты и доступ к портам|do_base|"
    "scratch|Robbo Scratch|do_robbo_scratch|$ROBBO_SCRATCH_RPM"
    "junior|Robbo Junior|do_robbo_junior|$ROBBO_JUNIOR_RPM"
    "arduino|Arduino IDE 1.8.19|do_arduino|"
    "arduino105|Arduino 1.0.5 + ArduBlock, Processing 3.5.4|do_rrr1|$RRR1_ARCHIVE;$ARDUBLOCK_JAR"
    "freecad|FreeCAD|do_freecad|"
    "kicad|KiCad|do_kicad|"
    "inkscape|Inkscape + «Инструменты Gcode» (лазер Q-Fab)|do_inkscape|$GCODETOOLS_ROBBO_ZIP"
    "gcompris|GCompris|do_gcompris|"
    "mini|Repetier-Host + Slic3r для принтера Мини|do_mini|$REPETIERHOST_ARCHIVE;$SLIC3R_ARCHIVE;$SLIC3R_LOCAL_ARCHIVE;$REPETIERHOST_DOTFILES_MONO;$REPETIERHOST_DOTFILES_SLIC3R;$SLIC3R_MINI_PROFILES;$PRINTER_SETTINGS_DIR"
    "qfab|PrusaSlicer для принтера Q-Fab|do_qfab|$PRUSASLICER_QFAB_PROFILES;$PRINTER_SETTINGS_DIR"
)

TARGET_USER=""
CHECK_ONLY=0
ONLY=""
while [ $# -gt 0 ]; do
    case "$1" in
        --user|--only)
            [ $# -ge 2 ] || { echo "Для $1 нужно значение (см. --help)"; exit 2; }
            if [ "$1" = "--user" ]; then TARGET_USER="$2"; else ONLY="$2"; fi
            shift 2 ;;
        --check) CHECK_ONLY=1; shift ;;
        --list)  for s in "${STEPS[@]}"; do IFS='|' read -r k t _ <<<"$s"; printf '  %-11s %s\n' "$k" "$t"; done; exit 0 ;;
        -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
        *) echo "Неизвестный параметр: $1"; exit 2 ;;
    esac
done

selected() {   # selected KEY — входит ли шаг в --only (base всегда входит)
    [ -z "$ONLY" ] || [ "$1" = "base" ] || [[ ",$ONLY," == *",$1,"* ]]
}

if [ -n "$ONLY" ]; then
    for k in ${ONLY//,/ }; do
        printf '%s\n' "${STEPS[@]}" | cut -d'|' -f1 | grep -qx "$k" || { echo "Нет такого шага: $k (см. --list)"; exit 2; }
    done
fi

# ---------------------------------------------------------------------------
# Проверка комплектности
# ---------------------------------------------------------------------------
check_bundle() {
    local missing=0 s k files f
    declare -A seen=()
    for s in "${STEPS[@]}"; do
        IFS='|' read -r k _ _ files <<<"$s"
        selected "$k" || continue
        IFS=';' read -ra list <<<"$files"
        for f in "${list[@]}"; do
            [ -z "$f" ] && continue
            [ -n "${seen[$f]:-}" ] && continue
            seen[$f]=1
            if [ -e "$FILES_DIR/$f" ]; then
                echo "  есть:  $f"
            else
                echo "  НЕТ:   $f"
                missing=$((missing + 1))
            fi
        done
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
USER_DESKTOP=""
if [ -f "$USER_HOME/.config/user-dirs.dirs" ]; then
    USER_DESKTOP="$(sed -n 's/^XDG_DESKTOP_DIR="\(.*\)"$/\1/p' "$USER_HOME/.config/user-dirs.dirs" | sed "s|\$HOME|$USER_HOME|")"
fi
[ -z "$USER_DESKTOP" ] && USER_DESKTOP="$(sudo -u "$TARGET_USER" -H xdg-user-dir DESKTOP 2>/dev/null || true)"
if [ -z "$USER_DESKTOP" ] || [ "$USER_DESKTOP" = "$USER_HOME" ] || [ ! -d "$USER_DESKTOP" ]; then
    USER_DESKTOP=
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
    echo "Шаги: ${ONLY:-все}"
    grep -E '^(NAME|VERSION)=' /etc/os-release 2>/dev/null
    uname -r
    echo
} > "$LOG_FILE"
exec > >(tee -a "$LOG_FILE") 2>&1
TEE_PID=$!
finish() {   # finish КОД — выйти, дождавшись записи журнала
    exec >&- 2>&-
    wait "$TEE_PID" 2>/dev/null
    exit "$1"
}

if ! grep -qiE 'rosa|mos' /etc/os-release 2>/dev/null || ! command -v dnf >/dev/null; then
    echo "ВНИМАНИЕ: это не МОС/ROSA с dnf. Скрипт рассчитан на МОС 12."
fi

echo "Проверяю дистрибутив…"
check_bundle || finish 1

# ---------------------------------------------------------------------------
# Вспомогательные функции
# ---------------------------------------------------------------------------
dnf_install() {
    dnf -y install "$@"
}

as_user() {
    sudo -u "$TARGET_USER" -H "$@"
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
    local name dir
    for name in "$@"; do
        for dir in /usr/share/applications /var/lib/flatpak/exports/share/applications; do
            if [ -f "$dir/$name" ]; then
                desktop_shortcut "$dir/$name"
                return $?
            fi
        done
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

# Пресеты слайсера: копируем print/, filament/, printer/ в папку настроек,
# чужие пресеты пользователя не трогаем.
copy_presets() {   # copy_presets ИСТОЧНИК ПАПКА_НАСТРОЕК
    local src="$1" dst="$2" t
    for t in print filament printer; do
        [ -d "$src/$t" ] || continue
        mkdir -p "$dst/$t"
        cp -f "$src/$t"/*.ini "$dst/$t/"
    done
}

# Папка «Printer Settings» на рабочий стол (общая для Мини и Q-Fab)
printer_settings_folder() {
    local dst="$USER_DESKTOP/$PRINTER_SETTINGS_DIR"
    mkdir -p "$dst"
    cp -rf "$FILES_DIR/$PRINTER_SETTINGS_DIR/." "$dst/"
    chown -R "$TARGET_USER:$USER_GROUP" "$dst"
    chmod -R u+rwX,go-w "$dst"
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
    # Доступ к последовательным портам (роботы, Arduino, принтеры)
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
do_gcompris() { dnf_install gcompris && menu_shortcut org.kde.gcompris.desktop; }
do_arduino()  { dnf_install arduino  && menu_shortcut cc.arduino.arduinoide.desktop arduino.desktop arduino-arduinoide.desktop; }

do_inkscape() {
    dnf_install inkscape $DNF_PACKAGES_GCODETOOLS || return 1
    # Ставим «Инструменты Gcode» туда же, где штатный Gcodetools в Inkscape 1.4
    # (extensions/other/gcodetools); в сборке МОС штатного нет.
    local ext=/usr/share/inkscape/extensions/other/gcodetools tmp
    tmp="$(mktemp -d)"
    unzip -q -o "$FILES_DIR/$GCODETOOLS_ROBBO_ZIP" -d "$tmp" || { rm -rf "$tmp"; return 1; }
    rm -rf "$ext"
    mkdir -p "$ext"
    cp -f "$tmp"/*/gcodetools.py "$tmp"/*/*.inx "$ext/" || { rm -rf "$tmp"; return 1; }
    rm -rf "$tmp"
    chmod 644 "$ext"/*
    menu_shortcut org.inkscape.Inkscape.desktop inkscape.desktop
}

do_rrr1() {   # Arduino IDE 1.0.5 + ArduBlock, Processing 3.5.4
    dnf_install $DNF_PACKAGES_JAVA || return 1
    rm -rf /opt/arduino-1.0.5 /opt/processing-3.5.4
    tar --warning=no-unknown-keyword -xzf "$FILES_DIR/$RRR1_ARCHIVE" -C /opt arduino-1.0.5 processing-3.5.4 || return 1
    chown -R root:root /opt/arduino-1.0.5 /opt/processing-3.5.4
    chmod -R a+rX /opt/arduino-1.0.5 /opt/processing-3.5.4

    mkdir -p /opt/arduino-1.0.5/tools/ArduBlockTool/tool
    cp -f "$FILES_DIR/$ARDUBLOCK_JAR" /opt/arduino-1.0.5/tools/ArduBlockTool/tool/ || return 1
    chmod 644 /opt/arduino-1.0.5/tools/ArduBlockTool/tool/*.jar

    # Arduino 1.0.5 и ArduBlock работают только на Java 8 — закрепляем её в ярлыке
    write_desktop robbo-arduino-1.0.5.desktop "Arduino 1.0.5 + ArduBlock" \
        "env PATH=/usr/lib/jvm/jre-1.8.0/bin:/usr/bin:/bin /opt/arduino-1.0.5/arduino" \
        /opt/arduino-1.0.5/lib/icons/256x256/apps/arduino.png
    write_desktop robbo-processing.desktop "Processing 3.5.4" \
        /opt/processing-3.5.4/processing /opt/processing-3.5.4/lib/icons/pde-256.png
    desktop_shortcut /usr/share/applications/robbo-arduino-1.0.5.desktop || return 1
    desktop_shortcut /usr/share/applications/robbo-processing.desktop
}

# Принтер Мини: Repetier-Host 2.3.2 + Slic3r 1.3.0, профили ROBBO 3D mini.
# Всё, что в инструкции методотдела делается руками (путь к Slic3r в менеджере
# слайсеров, загрузка config bundle), здесь уже прописано.
do_mini() {
    dnf_install $DNF_PACKAGES_REPETIER || return 1
    local rh=/opt/RepetierHost h="$USER_HOME" workdir="$USER_HOME/.local/share/RepetierHost"

    rm -rf "$rh"
    tar --warning=no-unknown-keyword -xzf "$FILES_DIR/$REPETIERHOST_ARCHIVE" -C /opt || return 1
    find "$rh" -name '._*' -delete; find "$rh" -name '.DS_Store' -delete; rm -f "$rh"/mono_crash.*.json
    cp -f "$rh/plugins/CuraEngine/CuraEngine64" "$rh/plugins/CuraEngine/CuraEngine"
    tar -xjf "$FILES_DIR/$SLIC3R_ARCHIVE" -C "$rh" || return 1      # -> /opt/RepetierHost/Slic3r/Slic3r
    # Скрипт запуска Slic3r 1.3.0 находит свою папку только при запуске из неё самой
    # (readlink без -f) — тогда Repetier-Host не может вызвать слайсер.
    sed -i 's|^BIN=$(readlink "$0")|BIN=$(readlink -f "$0")|' "$rh/Slic3r/Slic3r"
    printf '#!/bin/sh\ncd %s\nexec mono RepetierHost.exe -home %s "$@"\n' "$rh" "$rh" > "$rh/repetierHost"
    chown -R root:root "$rh"
    chmod -R a+rX "$rh"
    chmod 755 "$rh/repetierHost" "$rh/plugins/CuraEngine/CuraEngine" "$rh/Slic3r/Slic3r"
    ln -sf "$rh/repetierHost" /usr/bin/repetierHost
    if [ -f "$rh/RepetierHostMimeTypes.xml" ]; then
        cp -f "$rh/RepetierHostMimeTypes.xml" /usr/share/mime/packages/
        update-mime-database /usr/share/mime >/dev/null 2>&1
    fi
    write_desktop repetier-RepetierHost.desktop "Repetier-Host" "$rh/repetierHost" \
        "$rh/repetier-logo.png" "Graphics;3DGraphics;"
    desktop_shortcut /usr/share/applications/repetier-RepetierHost.desktop || return 1

    # Настройки пользователя: Repetier-Host (принтер Мини, путь к Slic3r) и Slic3r
    rm -rf "$h/.mono/registry/CurrentUser/software/repetier" "$workdir"
    tar -xzf "$FILES_DIR/$REPETIERHOST_DOTFILES_MONO" -C "$h" || return 1
    tar -xzf "$FILES_DIR/$REPETIERHOST_DOTFILES_SLIC3R" -C "$h" || return 1
    copy_presets "$FILES_DIR/$SLIC3R_MINI_PROFILES" "$h/.Slic3r"
    mkdir -p "$workdir"
    tar -xzf "$FILES_DIR/$SLIC3R_LOCAL_ARCHIVE" -C "$workdir" || return 1

    # В архивах настроек зашиты пользователь robboclub и каталог /home/test
    grep -rlZ -e robboclub -e /home/test "$h/.mono" "$h/.Slic3r" 2>/dev/null \
        | xargs -0 -r sed -i -e "s|/home/robboclub|$h|g" -e "s|/home/test|$h|g" -e "s|robboclub|$TARGET_USER|g"
    local reg="$h/.mono/registry/CurrentUser/software/repetier/values.xml"
    if [ -f "$reg" ]; then
        xmlstarlet ed --inplace \
            -u "/values/value[@name='workdir']" -v "$workdir" \
            -u "/values/value[@name='currentPrinter']" -v "robbo_mini" "$reg"
    fi
    chown -R "$TARGET_USER:$USER_GROUP" "$h/.mono" "$h/.Slic3r" "$h/.local"
    chmod -R u+rwX,go-w "$h/.mono" "$h/.Slic3r" "$workdir"
    printer_settings_folder
}

# Принтер Q-Fab: PrusaSlicer из Flathub + профили ROBBO Q-Fab
do_qfab() {
    dnf_install flatpak || return 1
    flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || return 1
    flatpak install --system -y --noninteractive flathub "$PRUSASLICER_FLATPAK" || return 1
    flatpak info --system "$PRUSASLICER_FLATPAK" | grep -iE '^\s*(version|версия)' || true

    # Пресеты — в папку настроек Flatpak-версии, вместо «Файл -> Импорт»
    local cfg="$USER_HOME/.var/app/$PRUSASLICER_FLATPAK/config/PrusaSlicer"
    copy_presets "$FILES_DIR/$PRUSASLICER_QFAB_PROFILES" "$cfg"
    chown -R "$TARGET_USER:$USER_GROUP" "$USER_HOME/.var"
    menu_shortcut "$PRUSASLICER_FLATPAK.desktop" || return 1
    printer_settings_folder
}

# ---------------------------------------------------------------------------
# Порядок установки
# ---------------------------------------------------------------------------
OK_LIST=()
FAIL_LIST=()

run_step() {   # run_step "Название" функция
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

run_step "Проверка репозиториев МОС" do_repo_check
if [ ${#FAIL_LIST[@]} -gt 0 ]; then
    echo "Нет доступа к репозиториям МОС. Проверьте интернет и запустите скрипт ещё раз."
    finish 1
fi
for s in "${STEPS[@]}"; do
    IFS='|' read -r key title func _ <<<"$s"
    selected "$key" && run_step "$title" "$func"
done

update-desktop-database -q /usr/share/applications 2>/dev/null || true

echo
echo "=================================================================="
echo "ИТОГ ($(date '+%d.%m.%Y %H:%M'))"
for s in "${OK_LIST[@]}"; do echo "  [ OK ]   $s"; done
for s in "${FAIL_LIST[@]+"${FAIL_LIST[@]}"}"; do echo "  [ОШИБКА] $s"; done
echo "Журнал: $LOG_FILE"
if [ ${#FAIL_LIST[@]} -eq 0 ]; then
    echo "Всё установлено. Перезагрузите компьютер — после этого заработает"
    echo "подключение роботов, Arduino и принтеров по USB."
    finish 0
else
    echo "Часть программ не установилась. Запустите скрипт ещё раз; если ошибка"
    echo "повторится — пришлите файл install.log в отдел ПО ROBBO."
    finish 1
fi
