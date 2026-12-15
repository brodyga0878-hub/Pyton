# Проверка Elite 0.155.0

Кандидат ARM64, код 180, схема сохранения 93. [Ревизия игры](https://github.com/brodyga0878-hub/Pyton/commit/82d30f54e3965be43dd325e7dfde30eea1a74487) · [Файлы и контрольные суммы](../../deliverables/elite-0.155.0/manifest.json) · [Как пройти оба рейса](../../docs/ELITE_0_155_RU.md).

| Объект | Результат |
|---|---|
| [Исходный ZIP](source-checks.json) | 221 набор тестов. Выполнено 151 208 проверок без ошибок |
| [Скомпилированные ресурсы APK](apk-checks.json) | Запуск игры и 99 наборов тестов. Выполнено 50 929 проверок без ошибок |
| [Обновление с 0.154.0](upgrade.json) | Все 60 файлов прежней версии сохранились без перезаписи. В старой версии 585 проверок, в новой 5 349 |
| [Первый контакт](contact-apk.json) | 74 проверки. Стыковка в Miackce, оба задания с возвращением в улей, война за Phiandze с вмешательством пилота и без него |
| [Сутки перевозок](diplomacy-day-apk.json) | 18 241 проверка. В трёх вариантах прошло по 288 смен. В 18 точках сопоставлены продолжения из ZIP и JSON |

Наборы проверок исходников и ресурсов APK пересекаются. В частности, четыре новых набора проверяют отношения улья с державами, движение кораблей, первое задание и экран дипломатии при трёх разрешениях. Сценарий прежней версии без ульев сравнивает промышленные счета и запасы за исключением четырёх товаров встречных поставок на соответствующих линиях. В текущей версии при сравнении непрерывного и прерванного рейса проверяется весь рынок. Для портов за пределами исследованной области обменные грузы хранятся отдельно от товаров пилота. Проверено восстановление прежнего сохранения со схемой 48.

### Как получены сохранения и кадры

[Рейс первого контакта](contact_demo.gd) начинается из опубликованного [ZIP 0.154.0](../../deliverables/elite-0.154.0/Elite-0.154.0-Thargoids.zip). До стыковки корабль ведёт автопилот. Война начинается по игровому календарю. В [сравнении трёх вариантов](diplomacy_survey.gd) все пилоты начинают с одной поставки 12 кристаллов. Для каждого варианта записаны старт и 288 смен двух линий. Результаты охраны сравниваются отдельно во время оплаченных смен.

[Три кадра дипломатии](diplomacy_ui.gd) получены из пробных архивов. Для [вида торгового корабля](convoy_view.gd) позиция наблюдателя и камера выбраны вручную. Транспорт движется по игровому маршруту. Использован кадр `convoy-3470-14.png`. Все кадры сняты в Godot под Linux с ресурсами из APK при разрешении 1280 × 720.

### Границы проверки

Проверены подпись тем же тестовым сертификатом, что в 0.154.0, выравнивание APK и сегментов библиотек для страниц 16 КБ. Ресурсы запущены в Godot 4.6.3 под Linux. ADB не обнаружил подключённых устройств. Для Galaxy S23 Ultra с Android 17 и One UI 9 остаются установка поверх 0.154.0, выбор ZIP, касания, пауза и возобновление, частота кадров и нагрев.

### Повторный запуск

Из корня репозитория в Bash с Godot 4.6.3, Python 3.11+, XlsxWriter, openpyxl, ReportLab и Open Sans. Список тестов для APK взят из опубликованного отчёта. Если убрать `--tests` вместе со списком, запустятся все наборы.

```bash
set -eu
v="$PWD/validation/elite-0.155.0"
d="$PWD/deliverables/elite-0.155.0"
work=$(mktemp -d)
export XDG_DATA_HOME="$work/data"
unzip -q "$d/Elite-0.155.0-source.zip" -d "$work"
game="$work/Elite-0.155.0"
godot --headless --editor --path "$game" --import
python3 "$v/verify.py" "$game" "$work/src" --jobs 4 --timeout 1800
mapfile -t subset < <(python3 -c 'import json,sys; print(*json.load(open(sys.argv[1]))["suites"],sep="\n")' "$v/apk-checks.json")
python3 "$v/verify.py" "$game" "$work/apk" --apk "$d/Elite-0.155.0-arm64.apk" --jobs 2 --timeout 1800 --tests "${subset[@]}"
python3 "$v/verify_upgrade.py" "$PWD/deliverables/elite-0.154.0/Elite-0.154.0-arm64.apk" "$d/Elite-0.155.0-arm64.apk" "$work/upgrade"
run=(godot --headless --path "$work/apk" --main-pack "$work/apk/apk-assets.zip")
old="$PWD/deliverables/elite-0.154.0/Elite-0.154.0-Thargoids.zip"
"${run[@]}" --script "$v/contact_demo.gd" -- "$old" "$work/Elite-0.155.0-Contact.zip" "$work/contact.json" "$work/Elite-0.155.0-Phiandze.zip"
"${run[@]}" --script "$v/diplomacy_survey.gd" -- "$old" "$work/day.json"
python3 "$v/diplomacy_book.py" "$work/day.json" "$work/diplomacy.xlsx"
cp "$d"/*.png "$work/"
python3 "$v/guide.py" "$work"
```

Для съёмки новых кадров в графической сессии из того же каталога выполните следующие команды.

```bash
view=(godot --path "$work/apk" --main-pack "$work/apk/apk-assets.zip" --resolution 1280x720)
"${view[@]}" --script "$v/diplomacy_ui.gd" -- "$work"
"${view[@]}" --script "$v/convoy_view.gd" -- "$work"
cp "$work/convoy-3470-14.png" "$work/Elite-0.155.0-convoy.png"
python3 "$v/guide.py" "$work"
```
