# Проверка Elite 0.160.0

Выпуск собран из [исходного коммита](https://github.com/brodyga0878-hub/Pyton/commit/926ff686e1c989de2f06856ff4b8a692e342f45b). Для испытаний использовались Godot 4.6.3, Python 3 и Android SDK Build Tools 36.0.0. На компьютере проверены структура APK, подпись и встроенные библиотеки. Поведение игры проверяется в Godot под Linux с ресурсами из APK. Физический телефон не использовался.

## Что сохранено в отчётах

| Отчёт | Содержание |
|---|---|
| [source-checks.json](source-checks.json) | Каждый тест из архива в новом каталоге пользовательских данных. Счётчик включает проверки, количество которых напечатал тест. |
| [apk-checks.json](apk-checks.json) | Проверка запуска и 33 набора. Программа извлекает ресурсы, проверяет байт-код GDSC, совпадение исходных данных, ARM64 и выравнивание сегментов ELF. Для испытаний тесты добавляются только во временную копию. |
| [upgrade.json](upgrade.json) | Сохранение рейсов через старую сборку, открытие через новую, проверка галактического графа и сохранности 80 файлов, включая отчёты ZIP. |
| [story_upgrade.json](story_upgrade.json) | Продолжение кампании Тёрнера с 22 прежних этапов в двух форматах. Контрольные прибытия к целям заданы в тесте, действия выполняет игровая логика. Отдельно проверены три недопустимых журнала. |
| [press_walk.json](press_walk.json) | Переход кнопками журнала по всем 657 позициям на двух языках в окнах 854×480 и 1544×720. Сверяются номер, заголовок, текст, размер панели и видимость навигации. В указателе Imperial Herald номер 92 встречается дважды. |
| [compare_dos.json](compare_dos.json) | Совпадение извлечённых данных с исходными файлами, контрольные записи расчётов, проверка двух языков в APK. В отчёте перечислены номера 24 целиком переведённых вручную статей и реплик, которые сохранены в исходном виде. |
| [manifest.json](../../deliverables/elite-0.160.0/manifest.json) | Версия, сертификат тестовой подписи, исходный коммит, размеры и SHA-256 файлов. |

## Повторный запуск

Из корня репозитория в Bash с godot версии 4.6.3 в PATH выполните следующие команды. В качестве предыдущей версии используется опубликованный APK 0.159.0. Для проверки исторических рейсов понадобятся также примеры ZIP, сохранённые в репозитории в выпусках 0.153–0.156.

```bash
set -eu
v="$PWD/validation/elite-0.160.0"
r="$PWD/deliverables/elite-0.160.0"
work=$(mktemp -d)
unzip -q "$r/Elite-0.160.0-source.zip" -d "$work"
source_root="$work/Elite-0.160.0"
old="$PWD/deliverables/elite-0.159.0/Elite-0.159.0-arm64.apk"
apk="$r/Elite-0.160.0-arm64.apk"
export XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache"
godot --headless --path "$source_root" --editor --import --quit
python3 "$v/verify.py" "$source_root" "$work/source" --jobs 4 --timeout 1800
mapfile -t suites < <(python3 -c 'import json,sys; print(*json.load(open(sys.argv[1]))["suites"],sep="\n")' "$v/apk-checks.json")
python3 "$v/verify.py" "$source_root" "$work/apk" --apk "$apk" --jobs 2 --timeout 1800 --tests "${suites[@]}"
godot --headless --path "$work/apk" --main-pack "$work/apk/apk-assets.zip" --script "$v/press_walk.gd" -- "$work/press_walk.json" "$apk"
python3 "$v/verify_upgrade.py" "$old" "$apk" "$work/upgrade"
python3 "$v/story_upgrade.py" "$old" "$apk" --result "$work/story_upgrade.json"
mkdir -p "$work/demo"
godot --headless --path "$work/apk" --main-pack "$work/apk/apk-assets.zip" --script "$v/london_demo.gd" -- "$work/demo"
```

Для сравнения с DOS передайте путь к каталогу FIRSTENC со своими файлами FIRSTENC.EXE и MISSION.DAT. Выполнять программы DOS не требуется. Восстановление Commander из полёта проверяется на синтетических блоках той же структуры. В папке COMMANDR исходной поставки не было пилота в полёте.

```bash
python3 "$v/compare_dos.py" "$FIRSTENC" "$apk" "$work/compare_dos.json"
apksigner verify --verbose --print-certs "$apk"
zipalign -c -P 16 4 "$apk"
aapt dump badging "$apk"
```

Модель Mozilla для перевода с английского на русский запускалась локально в Bergamot. В пакет включены готовые тексты. При чтении газет сеть и сама модель не нужны. 1 780 заголовков, текстов и реплик сопоставлены по идентификаторам и 692 подстановкам. Тесты сверяют параметры, количество вариантов выбора, переключение языка и поиск. Оценка качества литературного перевода требует отдельной вычитки.

Для снимков экрана требуется графический дисплей. Для PDF используются ReportLab и шрифты DejaVu Sans. На снимках время остановлено, используется учебный пилот с заданным балансом.

```bash
godot --path "$work/apk" --main-pack "$work/apk/apk-assets.zip" --rendering-method gl_compatibility --resolution 1544x720 --audio-driver Dummy --script "$v/views.gd" -- "$work/demo"
python3 "$v/report.py" "$work/demo"
```

## На физическом устройстве

На Galaxy S23 Ultra с Android 17 / One UI 9 требуется проверить обновление без потери данных, открытие ZIP через системный диалог, ввод кириллицы и возврат из фона. Повторить полёт в режиме DOS, режим обеих турелей, посадку и взлёт вне порта, открытие архива и переключение языка в статье №391. Во время длительного рейса измерить FPS и нагрев, после рейса проверить экспорт отчёта. В отчёт может попасть состояние пилота, поэтому для внешних проверок удобнее использовать учебный рейс.
