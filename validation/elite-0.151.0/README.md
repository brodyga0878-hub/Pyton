# Проверки Elite 0.151.0

Код игры зафиксирован в [0a48ad23c4c238ef307f67c0ee4ea1513f10589a](https://github.com/brodyga0878-hub/Pyton/commit/0a48ad23c4c238ef307f67c0ee4ea1513f10589a). В ZIP проекта 407 файлов. В [манифесте](../../deliverables/elite-0.151.0/manifest.json) записаны контрольные суммы файлов, версия, сертификат и параметры Android.

| Проверка | Результат |
|---|---|
| [Проект из ZIP](source-checks.json) | 200 наборов, 147 803 проверки, ошибок нет |
| [Скомпилированные ресурсы APK](apk-checks.json) | Запуск и 43 набора, 43 772 проверки, ошибок нет |
| [Переход с 0.150.0](upgrade.json) | 169 проверок старого пакета, 2 964 нового. Контроль 22 прежних файлов, обе сетки, полёт, транзит, колонии, Солнечная система |
| [Архивы и расположение объектов](save/) | 68 ZIP, 3 352 проверки положения. Сохранены экипировка и 38 доставок по старым линиям |
| [Справочник](catalog-apk.json) | 119 адресов, 2 157 доступных целей, 372 порта. 4 508 строк и 13 598 внутренних ссылок. Справочники из проекта и пакета идентичны по SHA-256 |
| [Орбитальные станции](orbital-visits-apk.json) | Все 117 от входного створа с 100 кр. Швартовка, покупка руды, сохранение, загрузка, вылет. [Сравнение с проектом](orbital-visits.json) |
| [Наземные порты](ground-visits-apk.json) | Все 213 с 10 м до входной точки, платная заправка, загрузка и взлёт. Дополнительно десять полётов от Земли |
| [Орбитальные маршруты от Земли](solar-orbital-apk.json) | Все восемь от обычного старта с нулевым балансом, проверка отказа в покупке, приём курьерского заказа, восстановление и вылет |
| [Торговый рейс](lave-trade-apk.json) | Lave — Diso — Lave с перезапуском из сохранения в Diso |
| [Путь к Титану](titan-voyage-apk.json) | Две доставки с оплатой, две дозаправки на заработанные деньги, прибытие с целым корпусом и без резервного хода |

Проверки на ресурсах APK частично повторяют тесты проекта. Суммировать их как независимые сценарии нельзя. Для диагностики использован Godot 4.6.3 под Linux. Пакет ARM64 подписан тем же сертификатом, что 0.150.0, проверены схемы подписи v2 и v3, выравнивание APK и обеих библиотек на 16 КБ. Приложение на Android не запускалось. Снимки карт сделаны в графическом интерфейсе, три вида из космоса получены из сцен с вручную заданной камерой в графическом режиме совместимости при 1280×720.

## Повторение из корня репозитория

Понадобятся Bash, Godot 4.6.3, Python 3.11, unzip, openpyxl и xlsxwriter. Для проверки берите чистый каталог. В отслеживаемых ресурсах APK нет тестов. Скрипт проверки создаёт отдельную копию ресурсов со сценариями тестов и контрольными данными из ZIP. Игровые скрипты в ней взяты из APK.

```bash
set -euo pipefail
work=$(mktemp -d)
v="$PWD/validation/elite-0.151.0"
release="$PWD/deliverables/elite-0.151.0/Elite-0.151.0"
apk="$release-arm64.apk"
previous="$PWD/deliverables/elite-0.150.0/Elite-0.150.0-arm64.apk"
src="$work/Elite-0.151.0"
export XDG_DATA_HOME="$work/data"
unzip -q "$release-source.zip" -d "$work"
godot --headless --editor --path "$src" --import
python3 "$v/verify.py" "$src" "$work/source" --jobs 4 --timeout 1800
mapfile -t tests < <(python3 -c 'import json,sys; print(*json.load(open(sys.argv[1]))["suites"],sep="\n")' "$v/apk-checks.json")
python3 "$v/verify.py" "$src" "$work/apk" --apk "$apk" --jobs 2 --timeout 1800 --tests "${tests[@]}"
python3 "$v/verify_upgrade.py" "$previous" "$apk" "$work/upgrade"
python3 "$v/save/verify.py" "$work/save" --apk "$apk"
pack="$work/apk/apk-assets.zip"
python3 "$v/catalog/catalog.py" "$work/catalog.xlsx" --pack "$pack" --report "$work/catalog.json"
cmp "$work/catalog.xlsx" "$release-catalog.xlsx"
player=(godot --headless --path "$work/apk" --main-pack "$pack")
"${player[@]}" --script "$v/orbital_visits.gd" -- "$work/visits.json"
"${player[@]}" --script "$v/orbital_visits.gd" -- "$work/solar.json" solar
"${player[@]}" --script "$v/ground_visits.gd" >"$work/ground.log"
"${player[@]}" --script "$v/ground_visits.gd" -- solar >"$work/earth.log"
"${player[@]}" --script "$v/lave_trade.gd" -- "$work/lave.json"
"${player[@]}" --script "$v/titan_voyage.gd" -- "$work/titan.json"
```

Команды получения изображений выполняются при доступном графическом дисплее.

```bash
mkdir -p "$work/images"
window=(godot --path "$work/apk" --main-pack "$pack" --audio-driver Dummy --rendering-method gl_compatibility --resolution 1280x720)
"${window[@]}" --script "$v/capture.gd" -- "$work/images"
"${window[@]}" --fixed-fps 60 --script "$v/views.gd" -- "$work/images"
```

Сценарий freeze_index.py предназначен для воспроизведения исходного распределения идентификаторов. Входные данные берутся только из архива проекта 0.150.0. При добавлении новых объектов сохраняйте прежние адреса.

```bash
old="$work/Elite-0.150.0"
unzip -q deliverables/elite-0.150.0/Elite-0.150.0-source.zip -d "$work"
godot --headless --editor --path "$old" --import
godot --headless --path "$old" --script "$PWD/validation/elite-0.150.0/catalog/export.gd" -- "$work/pre.json"
python3 "$v/freeze_index.py" "$work/pre.json" >"$work/index.gd"
cmp "$work/index.gd" "$src/scripts/dos_flight_index.gd"
```
