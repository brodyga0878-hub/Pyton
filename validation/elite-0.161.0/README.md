# Проверка Elite 0.161.0

[Исходный коммит a457559](https://github.com/brodyga0878-hub/Pyton/commit/a457559f8e5b3f7f0d22e967c4940be0029524ca) · [Манифест файлов и SHA-256](../../deliverables/elite-0.161.0/manifest.json) · [Описание изменений](../../docs/ELITE_0_161_RU.md)

## Результаты

| Протокол | Что проверено |
|---|---|
| [Исходники](source-checks.json) | Все 247 наборов из ZIP, 178 338 проверок без ошибок |
| [APK](apk-checks.json) | Загрузка и 40 наборов на распакованных игровых ресурсах APK, 33 662 проверки без ошибок. Две библиотеки ARM64 с выравниванием 16 КБ |
| [Обновление 0.160.0 → 0.161.0](upgrade.json) | 797 и 5 760 проверок, 98 старых файлов без перезаписи. Включены 9 новых подробных систем в обоих форматах. Все прежние 6 адресов ульев сохранились между диапазонами объектов DOS |
| [Сюжет Тёрнера](story_upgrade.json) | 1 066 проверок. Во всех 34 прежних состояниях проверены 42 точки сохранения и 84 файла JSON и ZIP. Отклонены 7 повреждённых примеров |
| [Новые порты](port_walk.json) | 856 проверок. Координаты и скорости объектов в трёх эпохах. Во всех 51 портах проверены службы, ZIP, запрос на вылет и сохранение в полёте |
| [Данные DOS](dos_evidence.json) | Девять буквальных сумм выплат, пять относительных сроков и ссылки на сообщения. Отдельно указана выбранная сумма за военный спутник |
| [Бой конвоя](convoy_demo.txt) | Два независимых прогона одного ZIP по 15 секунд при 60 шагах симуляции в секунду. При четырёх попаданиях по рейдеру транспорт сохранил ещё 4 т груза |

Результаты разных прогонов пересекаются. Складывать их в единый показатель покрытия некорректно. Для двух рейсов на Cobra Mk III проверены обычные действия от посадочного места до автоматической швартовки. Старт гонки в Old Curie завершился в Ghandi через 329,42 с, а перевозка из Fort Cousens в Edmonds заняла 131,62 с. В проверках условий ветвления, обновления и вылета начальное положение корабля задавалось скриптом.

Платформа проверки — Godot 4.6.3 под Linux. Программа извлекает игровые файлы подписанного APK и добавляет сценарии тестов из той же версии. Подпись v2/v3 и выравнивание проверены инструментами Android SDK. Скриншоты 1544 × 720 получены в Godot с программным OpenGL. Установка на Galaxy S23 Ultra, Android-проводник, физические касания, FPS и температура устройства здесь не измерялись.

## Повторение

Запускайте из корня репозитория в Bash с Python 3.11+ и Godot 4.6.3 в PATH. Команды создают временную папку, изолированную от сохранений игрока.

```bash
v="$PWD/validation/elite-0.161.0"
rel="$PWD/deliverables/elite-0.161.0"
old="$PWD/deliverables/elite-0.160.0/Elite-0.160.0-arm64.apk"
apk="$rel/Elite-0.161.0-arm64.apk"
work=$(mktemp -d)
export XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache"
unzip -q "$rel/Elite-0.161.0-source.zip" -d "$work"
src="$work/Elite-0.161.0"
godot --headless --path "$src" --editor --import --quit
python3 "$v/verify.py" "$src" "$work/src-checks" --jobs 4 --timeout 1800
mapfile -t suites < <(python3 -c 'import json,sys; print(*json.load(open(sys.argv[1]))["suites"], sep="\n")' "$v/apk-checks.json")
python3 "$v/verify.py" "$src" "$work/apk-checks" --apk "$apk" --tests "${suites[@]}" --jobs 2 --timeout 1800
python3 "$v/verify_upgrade.py" "$old" "$apk" "$work/upgrade"
python3 "$v/story_upgrade.py" "$old" "$apk" --scratch "$work" --result "$work/story.json"
python3 "$v/dos_evidence.py" "$rel/Elite-0.161.0-source.zip"
for probe in mission_demos convoy_demo port_walk; do
  godot --headless --path "$work/apk-checks" --main-pack "$work/apk-checks/apk-assets.zip" --script "$v/$probe.gd" -- "$work"
done
```

Для повторения проверки обновлений нужны прежние учебные архивы из каталогов 0.153.0–0.156.0 в этом же репозитории. Для снимков запустите в графической сессии после предыдущих команд.

```bash
godot --path "$work/apk-checks" --main-pack "$work/apk-checks/apk-assets.zip" --rendering-method gl_compatibility --resolution 1544x720 --audio-driver Dummy --script "$v/views.gd" -- "$work"
```
