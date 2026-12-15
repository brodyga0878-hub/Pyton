# Проверка Elite 0.153.0

Кандидат ARM64, код 178, формат сохранения 91. [Исходная ревизия игры](https://github.com/brodyga0878-hub/Pyton/commit/0dd803b649874884ea6b0d65f42f6f6be60e2a88) · [Манифест и контрольные суммы](../../deliverables/elite-0.153.0/manifest.json) · [Памятка](../../docs/ELITE_0_153_RU.md).

| Объект | Результат |
|---|---|
| [Исходный ZIP](source-checks.json) | 210 наборов, 148 488 проверок, ошибок нет |
| [Ресурсы из APK](apk-checks.json) | Запуск и 72 набора, 47 146 проверок, ошибок нет. Включены все шесть новых наборов. Эти проверки пересекаются с проверками исходников |
| [Переход с 0.152.0](upgrade.json) | 34 файла сохранены без перезаписи, 520 проверок в прежней версии и 5 104 в новой. Сохранены две сетки карты, маршруты, 10 890 остатков и перевозки, начатые в Sol |
| [Сутки торговли](industry-day-apk.json) | 288 смен, 21 024 сверки баланса регионов, 288 сверок общего баланса. Загрузка и следующая смена совпали с непрерывным расчётом |
| [Защита рейса](escort-apk.json) | 10 000 независимых моментов прибытия одного заказа при трёх вариантах защиты. Время и груз в каждой тройке одинаковые |
| [Вылет, потеря груза и спасение](survival-apk.json) | Пройдено от [пробного ZIP](../../deliverables/elite-0.153.0/Elite-0.153.0-Riedquat.zip) с четырьмя сохранениями в ZIP и загрузками |

## Границы проверки

Godot 4.6.3 под Linux. Второй прогон использовал скомпилированные ресурсы из APK. Сверены идентификатор пакета, подпись предыдущей сборки, разрядность и выравнивание библиотек. Физических устройств в списке ADB не было. Остаются установка поверх предыдущей сборки, системный выбор ZIP, касания, пауза и возобновление, стабильность кадров и нагрев на Galaxy S23 Ultra с Android 17 и One UI 9.

Кадры карт получены при полёте из Lave, кадр радиосвязи использует отдельного пилота с медикаментами, для кадра скупщика тестовый пилот после работы в Лондоне помещён в Wolf 359. Для суточного расчёта открыты сразу все 73 системы с новыми портами. Обе проверки используют реальные складские операции. Для сравнения охраны специально заданы необходимый запас медикаментов и деньги на наём. В пробный ZIP пилот дошёл из Lave обычными командами без перестановки корабля и без правки баланса.

## Повторный запуск

Из корня репозитория выполните команды в Bash с Godot 4.6.3 и Python 3. Для повторной сборки памятки нужен ReportLab и Open Sans. Запуск второго теста без фильтра выберет все наборы. В сохранённом отчёте APK приведены 72 выбранных набора.

```bash
set -eu
v="$PWD/validation/elite-0.153.0"
d="$PWD/deliverables/elite-0.153.0"
work=$(mktemp -d)
export XDG_DATA_HOME="$work/data"
unzip -q "$d/Elite-0.153.0-source.zip" -d "$work"
game="$work/Elite-0.153.0"
godot --headless --editor --path "$game" --import
python3 "$v/verify.py" "$game" "$work/src" --jobs 4 --timeout 1800
mapfile -t subset < <(python3 -c 'import json,sys; print(*json.load(open(sys.argv[1]))["suites"],sep="\\n")' "$v/apk-checks.json")
python3 "$v/verify.py" "$game" "$work/apk" --apk "$d/Elite-0.153.0-arm64.apk" --jobs 2 --timeout 1800 --tests "${subset[@]}"
python3 "$v/verify_upgrade.py" "$PWD/deliverables/elite-0.152.0/Elite-0.152.0-arm64.apk" "$d/Elite-0.153.0-arm64.apk" "$work/upgrade"
run=(godot --headless --path "$work/apk" --main-pack "$work/apk/apk-assets.zip")
"${run[@]}" --script "$v/industry_survey.gd" -- "$work/day.json" 288
"${run[@]}" --script "$v/escort_survey.gd" -- "$work/escort.json"
"${run[@]}" --script "$v/riedquat_demo.gd" -- "$work/Riedquat.zip"
"${run[@]}" --script "$v/survival.gd" -- "$d/Elite-0.153.0-Riedquat.zip" "$work/survival.json"
python3 "$v/economy_book.py" "$v/industry-day-apk.json" "$work/economy.xlsx"
```

Сценарии `piracy_ui.gd`, `pirate_radio_ui.gd` и `res://tests/test_pirate_maps.gd` принимают путь к папке для кадров после `--` при запуске Godot с графическим дисплеем 1280 × 720 и ресурсами из APK. Для памятки передайте `guide.py` путь к папке с четырьмя PNG из поставки. Сравнение экономики использует также [данные 0.152.0](../elite-0.152.0/industry-day-apk.json).
