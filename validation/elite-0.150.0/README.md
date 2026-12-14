# Проверка Elite 0.150.0

Выпуск собран из проекта `orbit-relay` в коммите `6ae10fddfb7a74421f3f2248f34b8df22ca81766`. В [манифесте](../../deliverables/elite-0.150.0/manifest.json) приведены SHA-256, версия Android, схема сохранений и результат сверки подписи с 0.149.0.

| Проверка | Результат | Протокол |
|---|---|---|
| Проект из опубликованного ZIP | 194 набора, 133 400 проверок, ошибок нет | [source-checks.json](source-checks.json) |
| Godot 4.6.3, скомпилированные ресурсы из APK | Запуск, 26 наборов, 97 254 проверки, ошибок нет | [apk-checks.json](apk-checks.json) |
| Ресурсы 0.149.0 и 0.150.0, холодный запуск | 13 старых файлов, 39 и 73 проверки | [upgrade.json](upgrade.json) |
| Старый перелёт на участке нового моста | После восстановления прежняя цена 85 и остаток 15, новая цена 84 | [paid-crossing.json](paid-crossing.json) |
| Расчёт связности | 168 870 областей соединены 168 869 рёбрами | [links.json](links.json), [независимая сверка рёбер](links-crosscheck.json) |
| Проверка переходов движком | Все 337 738 направлений, 264 759 точек входа. Протоколы совпали | [исходники](links-runtime.json), [ресурсы APK](links-apk.json) |
| Пять переходов длиной более 48 св. л. | Десять рейсов туда и обратно, 100% корпуса, в баке осталось по 2 ед. | [long-roundtrips.json](long-roundtrips.json) |

Наборы проверок исходников и ресурсов APK пересекаются. Приложение на Android не запускалось. Подпись тестовая. Проверены ABI ARM64, выравнивание APK и сегментов ELF на 16 КБ, ресурсы, формат APK и совпадение сертификата. Возврат Android из фона, системное окно сохранения ZIP и производительность на устройстве остаются отдельными проверками.

## Как повторить

Команды выполняются из корня репозитория в Bash. Использованы Godot 4.6.3 и Python 3.11+. Проверка плотности требует NumPy и SciPy, работа со справочником требует XlsxWriter и openpyxl. В `verify.py` тесты подключаются к отдельному временному архиву ресурсов. Каждый файл из APK сверяется с его копией. Проверяющие сценарии отсутствуют в устанавливаемом приложении.

```bash
set -eu
v="$PWD/validation/elite-0.150.0"
d="$PWD/deliverables/elite-0.150.0"
new="$d/Elite-0.150.0-arm64.apk"
old="$PWD/deliverables/elite-0.149.0/Elite-0.149.0-arm64.apk"
work=$(mktemp -d)
export XDG_DATA_HOME="$work/data"
unzip -q "$d/Elite-0.150.0-source.zip" -d "$work"
project="$work/Elite-0.150.0"
godot --headless --path "$project" --editor --import --quit
python3 "$v/verify.py" "$project" "$work/source" --jobs 4 --timeout 1800
mapfile -t suites < <(python3 -c 'import json,sys; print(*json.load(open(sys.argv[1]))["suites"],sep="\n")' "$v/apk-checks.json")
python3 "$v/verify.py" "$project" "$work/apk" --apk "$new" --jobs 2 --timeout 1800 --tests "${suites[@]}"
python3 "$v/verify_upgrade.py" "$old" "$new" "$work/upgrade"
for phase in old new; do
    pack="$work/upgrade/$phase/apk-assets.zip"
    godot --headless --path "$work" --main-pack "$pack" --script "$v/paid_crossing.gd"
done
```

Контрольный пилот для проверки старого платежа начинает на входе и знает координаты назначения. Бронирование, списание и создание ZIP выполняет 0.149.0. Сборка 0.150.0 загружает этот ZIP, проверяет отчёт и заканчивает тот же прыжок.

### Маршруты и дозаправка

```bash
python3 tools/build_galaxy_links.py --check
python3 "$v/verify_links.py"
godot --headless --path "$project" --script "$v/check_deep_links.gd"
player=(godot --headless --path "$work/apk" --main-pack "$work/apk/apk-assets.zip")
"${player[@]}" --script "$v/check_deep_links.gd"
"${player[@]}" --script "$v/long_roundtrips.gd" -- "$v/links.json"
```

Проверка опирается на [данные плотности и положения звёзд 0.149.0](../elite-0.149.0/). Построитель соединяет центры занятых секторов, сокращая обычные связи по радиоскану. Второй расчёт перебирает все короткие рёбра до шести секторов, затем ближайшие пары между оставшимися группами. Два алгоритма выдали одинаковый двоичный индекс EL01.

Сплошной прогон проверяет таблицу, обнаружение, симметрию, доступность перехода в списке кандидатов и тариф для пустого стартового корабля с полным баком. Это геометрическая проверка. В отдельном сценарии дальнего перелёта пилот сразу помещён у первого светила. После старта все прыжки, сохранение, сбор топлива, пополнение бака и возвращение выполняет симуляция.

### Досье и кадры игры

Профили сверены по 4 231 блоку исходных параметров и имён F860 и 47 полным банкам F878 через [контрольные суммы](../../orbit-relay/tests/test_dos_system_profile.gd). Это выборка генератора. Параметры для расчёта пяти систем в проверке заголовков потребовали защитной нормализации. Такие профили отмечены в досье. В экспортируемом справочнике пользователи увидят отметку у Beta Lyrae.

```bash
python3 "$v/catalog/catalog.py" "$work/catalog.xlsx" --project "$project"
godot --headless --path "$project" --script "$v/catalog/export.gd" -- "$work/records.json"
"${player[@]}" --script "$v/catalog/export.gd" -- "$work/compiled.json"
cmp "$work/records.json" "$work/compiled.json"
mkdir -p "$work/screens"
godot --display-driver x11 --audio-driver Dummy --rendering-method gl_compatibility \
  --resolution 1280x720 --path "$work/apk" --main-pack "$work/apk/apk-assets.zip" \
  --script "$v/capture.gd" -- "$work/screens"
```

Последняя команда требует X11. Скриншоты исходной версии и ресурсов APK на одном виртуальном дисплее с одинаковыми настройками получились побайтно одинаковыми. Данные 119 систем, выгруженные из обеих версий, имеют SHA-256 `2eee4dc56f5e9966143bc76dd706ef49fcbd5fe555bc445bbaa8ed2c483708cd`. При сборе данных создавались временные пилоты с открытыми системами. Действующие порты проверялись игровыми функциями без стыковки.
