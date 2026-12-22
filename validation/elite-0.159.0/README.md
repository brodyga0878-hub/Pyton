# Проверка сборки Elite 0.159.0

Выполняйте команды из корня репозитория в отдельной рабочей папке. Для симуляции использован Godot 4.6.3 под Linux, для упаковки — JDK 17 и Android SDK 36.0.0. Исходные данные DOS для контрольных проверок берутся из архива владельца проекта.

## Сверка данных

```bash
v=validation/elite-0.159.0
original=/workspace/recovery/parity-original-2026-11-07/FIRSTENC
python3 "$v/check_goods.py" "$original/FIRSTENC.EXE"
python3 "$v/check_world.py" "$original/FIRSTENC.EXE"
(cd orbit-relay && python3 tools/extract_ffe_story.py "$original" --check --audit ../data/ffe_mission_programs.json)
```

Методики описаны в [разборе систем и физики](../../docs/ELITE_0_159_WORLD_RU.md), [отчёте о кораблях](../../docs/ELITE_0_159_SHIPS_RU.md) и [проверке заданий и газет](../../docs/ELITE_0_159_STORY_RU.md).

## Игровые проверки

```bash
v=validation/elite-0.159.0
r=deliverables/elite-0.159.0
work=$(mktemp -d)
unzip -q "$r/Elite-0.159.0-source.zip" -d "$work"
source_root="$work/Elite-0.159.0"
apk="$r/Elite-0.159.0-arm64.apk"
godot --headless --path "$source_root" --editor --import --quit
python3 "$v/verify.py" "$source_root" "$work/source" --jobs 4 --timeout 1800
mapfile -t suites < <(python3 -c 'import json,sys; print(*json.load(open(sys.argv[1]))["suites"],sep="\n")' "$v/apk-checks.json")
python3 "$v/verify.py" "$source_root" "$work/apk" --apk "$apk" --jobs 2 --timeout 1800 --tests "${suites[@]}"
python3 "$v/verify_upgrade.py" deliverables/elite-0.158.0/Elite-0.158.0-arm64.apk "$apk" "$work/upgrade"
```

Каждый тест запускается в изолированных каталогах XDG. Сценарии и фикстуры добавляются в отдельную тестовую копию ресурсов APK. Исполняемые файлы Godot и оболочка Android различаются. На телефоне предстоит проверить реальную установку, возврат из фона, обмен файлами, ввод, плавность и нагрев.

Для снимков экрана служит `views.gd`. Запускайте его с графическим дисплеем и с отдельным XDG для учебного рейса. В архиве рейса содержится синтетическое состояние с заданной суммой и полными баками. Игра импортирует его как обычный диагностический ZIP.

```bash
export XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache"
mkdir -p "$work/images" /tmp/elite-0159/demo
godot --path "$work/apk" --main-pack "$work/apk/apk-assets.zip" --rendering-method gl_compatibility --resolution 1544x720 --audio-driver Dummy --script "$PWD/$v/views.gd" -- "$work/images"
godot --headless --path "$work/apk" --main-pack "$work/apk/apk-assets.zip" --script "$PWD/$v/london_demo.gd"
python3 "$v/report.py"
```

## Границы сравнения версий

- Пакеты имеют одинаковый идентификатор и тестовый сертификат. У нового пакета код 184. Проверены подписи v2 и v3, выравнивание на 16 КБ и архитектура ARM64.
- В 27 системах изменилась физика движения. Старые положения и скорости проверяются через `legacy_sample`, а новые привязки и миграция проверяются отдельно в `test_dos_frames.gd`. Все 119 систем и 2 157 прежних мест назначения участвуют в сравнении.
- Первый запуск показал расхождение в будущих рейсах флота. Новые цены изменили выбор перевозчиков после возобновления времени. На первой смене 0.158.0 было четыре рейса, в 0.159.0 их пять. При загрузке по-прежнему проверяется точное совпадение исходных счетов, грузов, обязательств, складов и рейсов. На пяти следующих сменах сверяются значения времени, средств игрока, числа регионов, замены кораблей, потерь, грабежей и складов награбленного с прежней версией. По каждому из трёх способов загрузки получены полностью одинаковые новые реестры. Проверяется баланс средств и завершение старых перевозок. Оба ряда измерений находятся в `upgrade.json`, поля `original.fleet` и `fleet`.
- У Commander нет предоставленных сохранений в COMMANDR. Проверены собранные контрольные блоки, старый путь создания копии, задания при возвращении, снабжение и ZIP. Тестовые данные не устанавливают точность восстановления случайного файла реального пилота DOS.
