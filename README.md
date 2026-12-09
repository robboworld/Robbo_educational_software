# Robbo_educational_software

Скрипты установки учебного ПО ROBBO для робототехники и смежных дисциплин: среды программирования (Robbo Scratch 3, Robbo Junior), Arduino/Processing, 3D (FreeCAD, Inkscape, RepetierHost и пресеты под принтеры ROBBO), вспомогательные пакеты.

Репозиторий: [robboworld/Robbo_educational_software](https://github.com/robboworld/Robbo_educational_software).

## Состав репозитория

| Путь | Назначение |
|------|------------|
| `mos12/` | **МОС 12** (ROSA 2021.1, dnf): `install.sh` (`--list`, `--only`, `--check`), список компонентов `components.conf`, `install-mini.sh` — только принтер Мини, инструкции |
| `windows/` | **Windows 10/11 x64**: `Установить.cmd` → `install.ps1` (`-Only`, `-Check`), «Установить Мини.cmd» — только принтер Мини, инструкции |
| `BACKLOG.md` | Что не проверено и что доработать |
| `install_robboscratch3_and_educational_software.sh`, `install_repetierhost_for_robbo3dmini.sh`, `components.sh` | Linux Mint / Ubuntu (apt) |
| `install.au3` | Старый установщик Windows на AutoIt (2020), заменён `windows/` |

Дистрибутивы (большие файлы) в репозиторий не входят. Скрипт лежит в корне
дистрибутива, файлы программ — в подкаталоге `files/`; состав для Windows задан в
начале `install.ps1`, для МОС — в `components.conf`. Проверить комплект без установки:
`bash install.sh --check` (МОС) и `install.ps1 -Check` (Windows).

### МОС 12

- Наше ПО — локальные rpm: Robbo Scratch (alpha), Robbo Junior (alpha). Их зависимости
  сверены с метаданными `repo.os.mos.ru` (rosa2021.1 + mos2021.1).
- Из репозитория МОС: FreeCAD, KiCad, Inkscape, GCompris, Arduino IDE 1.8.19, Mono +
  `mono-winforms` (без WinForms Repetier-Host не запускается), Java 8 (для Arduino 1.0.5).
- Из архива: Arduino 1.0.5 + ArduBlock и Processing 3.5.4 (`RRR1.tar.gz`).
- Принтер Мини: Repetier-Host 2.3.2 + Slic3r 1.3.0; путь к Slic3r и принтер прописаны в
  настройках Repetier-Host, пресеты из `ROBBO_3D-PRINTER_MINI_Slic3r_config_bundle.ini`
  разложены в `~/.Slic3r`.
- Принтер Q-Fab: PrusaSlicer из Flathub, пресеты из `PrusaSlicer_QFab_config_bundle.ini`
  — в `~/.var/app/com.prusa3d.PrusaSlicer/config/PrusaSlicer`.
- Лазер Q-Fab: «Инструменты Gcode» (доработанный ROBBO Gcodetools) в
  `/usr/share/inkscape/extensions/other/gcodetools` — штатный Inkscape из репозитория МОС,
  без Flatpak. Нужен `python3-numpy`.
- Unity Hub и App Inventor убраны (методотдел: не нужны).

### Windows

- Все установщики — официальные, запускаются в тихом режиме; переносные программы —
  в `C:\Program Files\Robbo`, ярлыки — на общий рабочий стол и в Пуск → Robbo.
- Установщик Robbo Scratch в тихом режиме открывает Zadig (драйвер Crazyradio);
  `install.ps1` закрывает его сам. После исправления в NSIS обход можно убрать.
- Перед Arduino IDE в «Доверенные издатели» добавляются сертификаты Arduino/Adafruit,
  чтобы драйверы ставились без вопросов.
- PrusaSlicer 2.9.6 — переносная версия (zip) в `C:\Program Files\Robbo`, пресеты Q-Fab —
  в `%APPDATA%\PrusaSlicer`; «Инструменты Gcode» заменяют файлы
  `Inkscape\share\inkscape\extensions\other\gcodetools`.
- Repetier-Host: 2.3.2 официально больше не раздаётся, в комплекте подписанный 2.1.6.

## Linux Mint / Ubuntu (apt)

### Требования

- Дистрибутив с **APT** (Debian / Ubuntu / Mint и близкие производные).
- Доступ в интернет (обновление индексов `apt`, PPA, `pip`).
- Права суперпользователя: скрипты рассчитаны на запуск через **`sudo`**.
- Рабочий стол пользователя: в сценариях используется путь **`~/Рабочий стол`** при ручном определении каталогов под `sudo`.

### Запуск

```bash
cd /путь/к/каталогу/с/скриптами/и/артефактами
sudo ./1.sh
```

`1.sh` в конце выполняет `./2.sh` из **той же текущей директории** — запускать оба скрипта нужно из каталога, где лежат установочные файлы (архивы, `.deb`, `.desktop` и т.д.).

### Что делает `1.sh` (кратко)

- Проверка сети (`ping 8.8.8.8`), `apt update`.
- Удаление пакета `arduino` из репозитория, добавление пользователя в группу **`dialout`**.
- Установка пакетов: `menu`, `avrdude`, `blueman` (и удаление `gnome-bluetooth`).
- Установка локальных пакетов: `robboscratch3.50.0-x64.deb`, `robbojunior0.0.15-x64.deb` (имена зашиты в скрипт).
- FreeCAD и Inkscape через PPA; расширение **gcodetools** для Inkscape.
- Распаковка **`RRR1.tar.gz`** в `/opt` (Processing, Arduino 1.0.5) и установка через их `install.sh`.
- Распаковка **Arduino 1.8.19** в `/opt`, копирование ярлыков `.desktop` на рабочий стол и в `/usr/share/applications`.
- Плагин **Ardublock** в дерево Arduino 1.0.5; копирование **Unity Hub** (`UnityHub.AppImage`) на рабочий стол.
- `apt-get install -f` для подтягивания зависимостей.

### Что делает `2.sh` (кратко)

- Удаление старых данных RepetierHost / Mono / Slic3r в домашнем каталоге и `/opt/RepetierHost`.
- Распаковка **`repetierhost.tar.gz`** в `/opt`, установка **`mono-complete`**, **`freeglut3`**, первичная настройка RepetierHost.
- Восстановление пресетов из архивов `repetierhost.dotfiles.*.tar.gz`, подстановка пользователя в конфигах, установка Slic3r/PrusaSlicer в `/opt/RepetierHost`, правка реестра Mono через **`xmlstarlet`**, ярлыки и **`Printer_Settings.tar.gz`** на рабочий стол.

Полный перечень имён файлов и архивов задан в телах `1.sh` и `2.sh` — дистрибутив для кружков обычно собирается отдельно и кладётся рядом со скриптами.

## Windows

- Скрипт **`install.au3`** (AutoIt) строит окно **«РоббоИнсталятор»**: профили «Кружок», «Школа», «Установить всё» или ручной выбор компонентов, выбор каталога (по умолчанию подкаталог в Program Files), оценка нужного места на диске `C:`.
- Требуются **права администратора** (`#RequireAdmin` в скрипте).
- Установка идёт из **локальных** каталогов рядом со скриптом (например `x48`, `x64`, `x32` — см. `install.au3`): инсталляторы `.exe`, копирование папок, тихие ключи, при необходимости автоматизация окон (драйвер FTDI, VC++ redist и т.д.).
- Для сборки установщика в `.exe` используется компилятор [AutoIt](https://www.autoitscript.com/).

## Разработка и поддержка

- При смене версий Robbo Scratch / Junior обновляйте имена файлов в `1.sh` и пути в `install.au3`.
- Платформы и пакеты в скриптах исторически ориентированы на конкретные версии ОС; перед массовым выкатом имеет смысл прогон на целевых дистрибутивах и чистых установках Windows.
