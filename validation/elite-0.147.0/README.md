# Проверка Elite 0.147.0

[Отчёт и границы проверки](../../docs/ELITE_AUDIT_0_147_RU.md) · [Сводная таблица](../../deliverables/elite-0.147.0/Elite-0.147.0-audit.xlsx) · [Файлы и контрольные суммы](../../deliverables/elite-0.147.0/manifest.json)

Проверялись исходники b9fb357eb7e0961d9c27ddd1cbe94b4c802e6812 и ресурсы APK той же версии. Использованы Godot 4.6.3 и Python 3.11 или новее. Выполняйте команды из корня репозитория в Bash. В примерах каталог результатов создаётся отдельно от исходников.

## Игра и APK

```bash
audit=validation/elite-0.147.0
dist=deliverables/elite-0.147.0
out=$(mktemp -d)
unzip -q "$dist/Elite-0.147.0-source.zip" -d "$out"
game="$out/Elite-0.147.0"
godot --headless --path "$game" --import
python3 "$audit/verify.py" "$game" "$out/source" --jobs 4
mapfile -t suites < <(python3 -c 'import json,sys; print(*json.load(open(sys.argv[1]))["suites"], sep="\n")' "$audit/apk-checks.json")
python3 "$audit/verify.py" "$game" "$out/apk" --apk "$dist/Elite-0.147.0-arm64.apk" --jobs 2 --tests "${suites[@]}"
```

[Исходный прогон](source-checks.json) охватывает все 177 наборов. Два не выводят количество успешных проверок, в сумме учтены только явно объявленные числа. [Повтор на ресурсах APK](apk-checks.json) использует 64 набора. Программа проверки извлекает игровые файлы без изменений, сверяет их побайтно и добавляет тесты в отдельный ZIP для настольного Godot. Установочный APK не изменяется. [Миграция 0.146.0 → 0.147.0](upgrade.json) проверена отдельно на двух комплектах ресурсов. Эти результаты не измеряют производительность Android.

## Отдельные прогоны экономики и флота

```bash
for test in economy_probe restart_probe market_audit ship_audit
do
  XDG_DATA_HOME="$out/$test" godot --headless --no-header --path "$game" --script "$PWD/$audit/$test.gd" > "$out/$test.log"
done
cmp "$out/market_audit.log" "$audit/markets.tsv"
cmp "$out/ship_audit.log" "$audit/ships.tsv"
```

- [economy_probe.gd](economy_probe.gd) выводит показатели фоновой симуляции до 30 суток с сохранением и загрузкой на 11 отсечках.
- [restart_probe.gd](restart_probe.gd) проверяет доставку на заемные средства после суток простоя, отказ в повторной выплате и возврат долга.
- [market_audit.gd](market_audit.gd) сравнивает покупку без денег, покупку за деньги и продажу при наличии товара. Для каждого действия восстанавливается исходное состояние.
- [ship_audit.gd](ship_audit.gd) проверяет приобретение 45 моделей в отдельных рейсах и встречи с 12 служебными кораблями.
- [evidence.json](evidence.json) содержит результаты первых двух опытов, контрольные суммы и распределение систем. [android-code.json](android-code.json) показывает размер кода. Интервал между объявлениями функций включает промежуточные строки. Число загрузок отражает прямые вызовы load и preload с путём к scripts.

## Материалы DOS

Проверка рассчитана на предоставленный архив English Release 1.02 и его распакованную копию. Достаточно указать расположение архива и каталога с подкаталогом FIRSTENC. Для статического разбора отдельно нужен [ffe.asm JJFFE](https://github.com/videogamepreservation/jjffe/blob/7e540341d4e09aa3c92877b87d49e7f2c143ad8d/ffe.asm). Оригинальный EXE при этих проверках не запускается.

```bash
python3 tools/verify_ffe_inventory.py "$rar" "$extracted" > "$out/inventory.json"
python3 tools/audit_original_parity.py --source "$asm" --output "$out/jjffe"
```

Сопоставление поведения и группировка товарных категорий выполнены вручную. Исходные данные находятся в [механиках](mechanics.json), [оснащении](equipment.tsv), [товарах](goods.tsv), [собственных дополнениях](extras.tsv), [изменениях](changes.tsv) и [приоритетах](priorities.tsv). Номера строк двух флотов не устанавливают соответствие между моделями. Опись DOS, метки JJFFE и число строк Android нельзя использовать для подсчёта процента переноса.
