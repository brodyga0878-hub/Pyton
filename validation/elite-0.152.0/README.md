# Проверка Elite 0.152.0

Код игры в [954a14147efd9e79513834099f53f564a3665bc4](https://github.com/brodyga0878-hub/Pyton/commit/954a14147efd9e79513834099f53f564a3665bc4). В [манифесте](../../deliverables/elite-0.152.0/manifest.json) записаны контрольные суммы файлов, сертификат и параметры Android.

| Проверка | Результат |
|---|---|
| [Проект из ZIP](source-checks.json) | 204 набора, 148 033 проверки, ошибок нет |
| [Скомпилированные ресурсы APK](apk-checks.json) | Запуск и 59 наборов, 46 397 проверок, ошибок нет |
| [Обновление с 0.151.0](upgrade.json) | 515 проверок старого пакета, 5 087 нового. Сверены 32 исходных файла. Пройдены рейсы в Diso и на орбиту Земли |
| [Два часа в проекте](industry-source.json) и [на ресурсах APK](industry-apk.json) | После исключения времени исполнения отчёты совпадают. Сверены каждый шаг и следующий расчёт после загрузки |
| [Восемь часов](industry-8h-apk.json) | 96 смен, 3 851 поставка, 198 единиц неудовлетворённого спроса |
| [Сутки](industry-day-apk.json) | 288 смен, 21 024 сверки баланса, 15 101 поставка. Загрузка и следующий шаг совпали |
| [Разбивка по 73 системам](gaps-apk.json) | Повторный запуск с подсчётом потребления в каждом порту. Суммы покупок, недопоставок и рейсов совпали с суточным отчётом |
| [Контроль цены льда](london-market-apk.json) | Три исходных запаса. Проверены отправка груза, изменение цены после доставки и отсутствие импорта при заполненном складе |
| [Экран экономики](../../deliverables/elite-0.152.0/Elite-0.152.0-economy.png) | Доставка из Лондона, покупка и продажа льда. На двух разрешениях 1280×720 и 854×480 получен остаток 242 кр. |

На переходе со схемы 89 проверено 10 890 синтетически изменённых товарных остатков в 330 портах. Данные записаны старым движком после четырёх игровых часов. Сразу после импорта начислено ноль смен, через 299 с по-прежнему ноль, через 300 с одна. После нового экспорта в ZIP и восстановления количество смен не меняется.

Суточное испытание отдельно активирует все 73 системы. Продвигаются часы рынка без вмешательства пилота. Для каждого региона контроль сверяет сумму денег предприятий, населения и перевозчика с учётом оплаты, зарезервированной в пути. Расход реальных месторождений сравнивается с объёмом добычи. Рабочие сроки и температура смартфона этим тестом не измеряются. Проверки приложения на физическом устройстве не проводились.

## Повторение

Команды выполняются из корня репозитория в Bash с Godot 4.6.3 и Python 3.11 под Linux. Наборы для APK частично повторяют тесты проекта. В APK нет кода тестов. Скрипт проверки создаёт отдельную копию ресурсов со сценариями из ZIP исходников.

```bash
set -euo pipefail
work=$(mktemp -d)
v="$PWD/validation/elite-0.152.0"
release="$PWD/deliverables/elite-0.152.0/Elite-0.152.0"
apk="$release-arm64.apk"
previous="$PWD/deliverables/elite-0.151.0/Elite-0.151.0-arm64.apk"
src="$work/Elite-0.152.0"
export XDG_DATA_HOME="$work/data"
unzip -q "$release-source.zip" -d "$work"
godot --headless --editor --path "$src" --import
python3 "$v/verify.py" "$src" "$work/source" --jobs 4 --timeout 1800
mapfile -t tests < <(python3 -c 'import json,sys; print(*json.load(open(sys.argv[1]))["suites"],sep="\n")' "$v/apk-checks.json")
python3 "$v/verify.py" "$src" "$work/apk" --apk "$apk" --jobs 2 --timeout 1800 --tests "${tests[@]}"
python3 "$v/verify_upgrade.py" "$previous" "$apk" "$work/upgrade"
pack="$work/apk/apk-assets.zip"
player=(godot --headless --path "$work/apk" --main-pack "$pack")
godot --headless --path "$src" --script "$v/industry_survey.gd" -- "$work/industry-source.json"
"${player[@]}" --script "$v/industry_survey.gd" -- "$work/industry-apk.json"
"${player[@]}" --script "$v/industry_survey.gd" -- "$work/industry-8h-apk.json" 96
"${player[@]}" --script "$v/industry_survey.gd" -- "$work/industry-day-apk.json" 288
"${player[@]}" --script "$v/supply_gaps.gd" -- "$work/gaps-apk.json"
"${player[@]}" --script "$v/london_market.gd" -- "$work/london-market-apk.json"
```

Снимок требует графического дисплея. Для генерации книги и памятки нужны openpyxl, XlsxWriter, ReportLab и Open Sans. Книга использует каталог портов из 0.151.0 и опубликованную сводку по системам. PDF использует снимок из указанной папки и протоколы этой версии.

```bash
godot --path "$work/apk" --main-pack "$pack" --audio-driver Dummy --rendering-method gl_compatibility --resolution 1280x720 --script "$v/economy_ui.gd" -- "$work"
python3 "$v/economy_book.py" "$work/industry-day-apk.json" "$work/Elite-0.152.0-economy.xlsx"
python3 "$v/guide.py" "$work"
```
