# Проверка Elite 0.158.0

**ARM64 · 183 · схема сохранений 93** · [Ревизия игры](https://github.com/brodyga0878-hub/Pyton/commit/3ca044a54746ba4a85dfb2f82995b907cd6bd35e) · [Манифест с SHA-256](../../deliverables/elite-0.158.0/manifest.json) · [Описание и план](../../docs/ELITE_0_158_RU.md).

| Объект | Результат |
|---|---|
| [Игра из исходного ZIP](source-checks.json) | 227 наборов, 155 524 проверок, ошибок нет |
| [Скомпилированные ресурсы APK](apk-checks.json) | Запуск и 122 набора, 56 217 проверок, ошибок нет. Проверено 380 ресурсов, в том числе 164 скомпилированных скрипта |
| [Перенос между сборками](upgrade.json) | 788 проверок в 0.157.0 и 5 535 в 0.158.0. Сохранены 80 контрольных файлов без перезаписи |
| [Сравнение кадров](flight-views.json) | По 243 проверки в каждой версии. 39 пар при разрешениях 1280 × 720, 1544 × 720 и 3088 × 1440. Опубликованы 10 новых PNG |
| [Адреса и имена](named-addresses.json) | 117 фиксированных адресов в 49 секторах, включая 11 из F878. Дополнительно Gateway и Quena |

Наборы исходного ZIP и ресурсов APK пересекаются. В суммах учтены только явно выведенные счётчики. Два набора test_scene и test_flight сообщают только количество ошибок, у обоих оно равно нулю. Второй прогон выполняет автоматические сценарии из исходников поверх неизменённых ресурсов из подписанного APK под Linux в Godot 4.6.3. Сценариев испытаний внутри распространяемой игры нет. Проверены подписи v2/v3, совпадение тестового сертификата с 0.157.0, выравнивание APK и ELF на 16 КБ, назначение провайдера файлов и отсутствие разрешения на интернет.

## Проверки этой версии

- [Корпуса](../../orbit-relay/tests/test_hull_detail.gd) · 684 проверки на 45 моделях. Максимум 964 дополнительных треугольника у корпуса. Модуль добычи сохраняет отдельные бур и индикатор.
- [Двигатели и звёздное небо](../../orbit-relay/tests/test_drive_lighting.gd) · 238 проверок сопел, холостого хода, выключения, форсажа, трёх уровней графики и неизменности состояния рейса.
- [Орбитальные станции](../../orbit-relay/tests/test_station_detail.gd) · 56 проверок трёх конструкций, сигналов у входа и зазора в шлюзе.
- [Отчёт](../../orbit-relay/tests/test_report.gd) и [передача на Android](../../orbit-relay/tests/test_android_report_share.gd) · 93 и 96 проверок. Ответы Android моделируются. Подтверждение имени копии и открытие системного меню теперь обрабатываются отдельно. Текст в буфере обмена не содержит полный рейс.
- Проверены четыре режима приборов для двух раскладок, шесть опубликованных ZIP от 0.153.0 до 0.156.0, рейсы у Земли и Vehoeth, 330 портов и 10 890 ячеек запасов. Выполнялся перенос данных между двумя запусками Godot. Установка одного APK поверх другого на Android ещё предстоит.

## Метод сравнения

[Полётный сценарий](flight_views.gd) открывает прежний ZIP у Земли в отдельном каталоге. Время остановлено для сравнения качества и камеры. Крупные планы сняты при движении штатной камеры «Облёт». Для проверки тяги взята независимая копия рейса с тягой 70% на 15 тактов по 1/60 с. Второй рейс проходит автоматическую стыковку за 10,05 с игрового времени с сохранением 100% корпуса. Обе версии запущены через OpenGL Compatibility и llvmpipe.

[Сравнение](compare_views.py) проверяет совпадение позы камеры, угла обзора, часов и исходного рейса в каждой паре. Во всех парах верхние 60% кадра отличаются. В нижней пятой части экрана доля изменённых пикселей составляет максимум 0,193%, наибольшая разность по каналу равна 6 из 255. В этом сравнении не моделировались физические касания.

[Независимая сверка W03](named_addresses.py) читает файлы из исходного ZIP и проверяет адреса и байты имён. При наличии FIRSTENC.EXE можно повторить сравнение 118 имён напрямую с переданным файлом. Для Quena проверяется сохранённый результат генератора F830. Это статическая сверка данных, без оценки соответствия орбит и вывода текста на экран.

**Ограничения**. ADB не обнаружил подключённых устройств. Установка, буфер обмена, выбор приложения для отправки и возврат из фона, безопасные поля экрана, мультитач, FPS и тепловой режим на Galaxy S23 Ultra ещё не проверены. [План приёмки](../../deliverables/elite-0.158.0/Elite-0.158.0-plan.xlsx) отделяет эти работы от сравнения с DOS.

## Повторение

Из корня репозитория в Bash под Linux нужны Godot 4.6.3, Python 3.11 или новее, unzip и графический дисплей. Для сравнения кадров используются NumPy и Pillow. Для PDF нужны ReportLab, PyMuPDF и Open Sans, для XLSX — XlsxWriter и openpyxl. Указанные размеры окна должны помещаться на дисплее. Для прямого сравнения EXE добавьте к запуску named_addresses.py аргументы --dos и путь к своему FIRSTENC.EXE.

```bash
set -eu
v="$PWD/validation/elite-0.158.0"
d="$PWD/deliverables/elite-0.158.0"
work=$(mktemp -d)
game="$work/Elite-0.158.0"
old="$PWD/deliverables/elite-0.157.0/Elite-0.157.0-arm64.apk"
apk="$d/Elite-0.158.0-arm64.apk"
archive="$d/Elite-0.158.0-source.zip"
earth="$PWD/deliverables/elite-0.156.0/Elite-0.156.0-Earth.zip"
unzip -q "$archive" -d "$work"
godot --headless --path "$game" --editor --import --quit
python3 "$v/verify.py" "$game" "$work/src" --jobs 4 --timeout 1800
mapfile -t subset < <(python3 -c 'import json,sys; print(*json.load(open(sys.argv[1]))["suites"],sep="\n")' "$v/apk-checks.json")
python3 "$v/verify.py" "$game" "$work/apk" --apk "$apk" --jobs 2 --timeout 1800 --tests "${subset[@]}"
python3 "$v/verify_upgrade.py" "$old" "$apk" "$work/upgrade"
python3 "$v/named_addresses.py" "$archive" >"$work/addresses.json"
# The 0.157 test scripts belong to the previous source tree.
unzip -q "$PWD/deliverables/elite-0.157.0/Elite-0.157.0-source.zip" -d "$work"
python3 "$v/verify.py" "$work/Elite-0.157.0" "$work/old" --apk "$old" --prepare
mkdir -p "$work/proof"
export LIBGL_ALWAYS_SOFTWARE=1
for key in old apk; do
    mkdir -p "$work/frames-$key"
    for size in 1280x720 1544x720 3088x1440; do
        XDG_DATA_HOME="$work/data-$key-$size" XDG_CONFIG_HOME="$work/config-$key-$size" \
          godot --audio-driver Dummy --fixed-fps 60 --path "$work/$key" --main-pack "$work/$key/apk-assets.zip" \
          --resolution "$size" --script "$v/flight_views.gd" -- "$work/frames-$key" "$earth" >"$work/frames-$key/${size%x*}.log" 2>&1
    done
done
python3 "$v/compare_views.py" "$work/frames-old" "$work/frames-apk" "$work/comparison.json" "$work/proof"
python3 "$v/workbook.py" "$work/plan.xlsx"
```

Для сборки иллюстрированного отчёта [brief.py](brief.py) принимает пути к прежним кадрам, новым кадрам и выходному PDF. Он сверяет кадры с опубликованными хешами. Другой графический драйвер может дать отличающиеся пиксели.
