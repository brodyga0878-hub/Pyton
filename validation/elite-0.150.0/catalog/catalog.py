#!/usr/bin/env python3
"""Regenerate the Elite 0.150.0 catalogue, offline, using the release project.

From repository root, with Godot 4.6.3, Python 3.10+, xlsxwriter and openpyxl:
python3 validation/elite-0.150.0/catalog/catalog.py /tmp/Elite-0.150.0-catalog.xlsx
Pass --project /path/to/project if the extracted source tree is elsewhere.
No saves are read. Only an isolated temporary Godot data directory is used.
"""
import argparse
import collections
import datetime as dt
import json
import math
import os
from pathlib import Path
import subprocess
import tempfile

import openpyxl
import xlsxwriter

HERE = Path(__file__).resolve().parent
VERSION = "0.150.0"
INDEX, DOS, GAME, GUIDE = "Системы", "Объекты DOS", "Цели кампании", "Как читать"
PICKS = ["Sol", "Alpha Centauri", "Lave", "Gateway", "Quena"]
LABELS = {
    "barycenter": "Центр масс", "star": "Звезда", "planet": "Планета", "moon": "Спутник",
    "orbital_port": "Орбитальный порт", "surface_port": "Наземный порт", "gas": "Газовый гигант",
    "dwarf": "Карликовая планета", "comet": "Комета", "asteroid": "Астероид", "orbit": "Орбитальный порт",
    "hangar": "Ангар", "pad": "Площадка",
}
MINERALS = {"ice": "Лёд", "ore": "Руда", "crystal": "Кристаллы", "": None}
DOS_FIELDS = ["stars", "planets", "moons", "orbital_ports", "surface_ports", "barycenters"]
DOS_KINDS = ["star", "planet", "moon", "orbital_port", "surface_port", "barycenter"]
NAVY, BLUE, TEAL, INK = "#12233D", "#265395", "#006B62", "#18334D"
GREY, PALE, OCHRE = "#46617C", "#EDF2F8", "#96551D"
START = 6  # first data row in zero-based worksheet coordinates


def export(project, path):
    env = dict(os.environ, XDG_DATA_HOME=str(path.parent / "data"),
               XDG_CONFIG_HOME=str(path.parent / "config"), XDG_CACHE_HOME=str(path.parent / "cache"))
    result = subprocess.run(["godot", "--headless", "--path", str(project), "--script",
                             str(HERE / "export.gd"), "--", str(path)], env=env, timeout=180,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    print(result.stdout.strip())
    if result.returncode or "ERROR:" in result.stdout:
        raise RuntimeError("Export failed")
    return json.loads(path.read_text(encoding="utf-8"))


def port_status(system):
    p = system["profile"]
    historical = bool(p["orbital_ports"] + p["surface_ports"])
    live = bool(system["live"]["ports"])
    return ("В обеих" if historical else "Только в рейсе") if live else ("Только DOS" if historical else "Портов нет")


def validate(data):
    systems = data["systems"]
    assert data["version"] == VERSION
    assert len(systems) == len({s["profile"]["id"] for s in systems}) == len({s["live"]["id"] for s in systems}) == 119
    assert collections.Counter(s["name_type"] for s in systems) == {"fixed": 117, "gateway": 1, "core": 1}
    assert [s["profile"]["name"] for s in systems if s["profile"]["corrected"]] == ["Beta Lyrae"]
    assert sum(s["handcrafted"] for s in systems) == 12
    dos_counts, game_counts = collections.Counter(), collections.Counter()
    for s in systems:
        d, g = s["profile"], s["live"]
        assert d["id"] == s["x"] | (s["y"] << 13) | (s["slot"] << 26)
        assert s["source_name"].strip() == d["name"]
        dc = collections.Counter(b["kind"] for b in d["rows"])
        gc = collections.Counter(b["kind"] for b in g["rows"])
        for attr, kind in zip(DOS_FIELDS, DOS_KINDS):
            assert d[attr] == dc[kind]
        for num, body in enumerate(d["rows"], 1):
            assert body["index"] == num and 0 <= body["parent"] < num
            assert body["name_en"] and body["name"]
        assert all(gc[k] == v for k, v in g["bodies"].items())
        assert gc["star"] == g["stars"] and gc["port"] == g["ports"]
        assert all(bool(b["service"]) == (b["kind"] == "port") for b in g["rows"])
        dos_counts.update(dc)
        game_counts.update(gc)
    assert dos_counts == dict(zip(DOS_KINDS, [202, 815, 482, 117, 213, 31]))
    assert game_counts == {"star": 120, "planet": 122, "gas": 4, "moon": 69, "dwarf": 5,
                           "asteroid": 118, "comet": 1, "port": 42}
    assert collections.Counter(port_status(s) for s in systems) == {
        "В обеих": 19, "Только в рейсе": 2, "Только DOS": 54, "Портов нет": 44}
    assert len({b["id"] for s in systems for b in s["live"]["rows"]}) == sum(game_counts.values())
    print("DOS", dict(dos_counts), "campaign", dict(game_counts))


class Catalogue:
    def __init__(self, path):
        self.book = xlsxwriter.Workbook(str(path), {"strings_to_formulas": False, "strings_to_urls": False})
        self.book.set_properties({"title": f"Elite {VERSION} · Именные системы",
            "subject": "Архив FFE и цели рейса", "author": "Elite",
            "created": dt.datetime(2026, 12, 14)})
        self.sheets = {name: self.book.add_worksheet(name) for name in (INDEX, DOS, GAME, GUIDE)}
        self.formats = {}
        self.expected = {name: [] for name in self.sheets}
        self.links = {}

    def fmt(self, bg="#FFFFFF", fg=INK, size=10, **extra):
        key = bg, fg, size, tuple(sorted(extra.items()))
        if key not in self.formats:
            spec = {"font_name": "Calibri", "font_size": size, "font_color": fg, "bg_color": bg,
                    "valign": "vcenter", "align": "left", **extra}
            self.formats[key] = self.book.add_format(spec)
        return self.formats[key]

    def band(self, sheet, row, start, end, text, fmt):
        if start == end:
            sheet.write_string(row, start, text, fmt)
        else:
            sheet.merge_range(row, start, row, end, text, fmt)

    def link(self, sheet, row, col, target, target_row, caption, fmt):
        location = f"'{target}'!A{target_row + 1}"
        sheet.write_url(row, col, "internal:" + location, fmt, caption, "Открыть лист «" + target + "»")
        self.links[sheet.name, row, col] = location

    def init_sheet(self, sheet, accent, widths):
        sheet.set_tab_color(accent)
        sheet.hide_gridlines(2)
        sheet.set_zoom(85 if sheet.name != GUIDE else 90)
        sheet.set_paper(8 if sheet.name != GUIDE else 9)
        sheet.set_landscape()
        sheet.fit_to_pages(1, 0 if sheet.name != GUIDE else 1)
        sheet.set_margins(0.3, 0.3, 0.52, 0.52)
        sheet.set_header('&L&"Calibri,Bold"ELITE     /     ' + VERSION + '&R&A')
        sheet.set_footer("&LАрхив FFE   •   Кампания Elite&R&P   /   &N")
        for col, width in enumerate(widths):
            sheet.set_column(col, col, width)

    def table(self, name, accent, title, lead, numbers, groups, labels, widths, total, freeze=1):
        sheet = self.sheets[name]
        assert len(labels) == len(widths) == groups[-1][1] + 1
        self.init_sheet(sheet, accent, widths)
        sheet.repeat_rows(0, START - 1)
        sheet.freeze_panes(START, freeze)
        sheet.autofilter(START - 1, 0, START + total - 1, len(labels) - 1)
        sheet.set_default_row(20)
        for i, size in enumerate([20, 33, 24, 24, 20, 34]):
            sheet.set_row(i, size)
        # Keep the header and the navigation links readable on the first screen.
        top = self.fmt(NAVY, "#79E2CC", 10, bold=True, underline=1, indent=1)
        self.link(sheet, 0, 0, GUIDE if name == INDEX else INDEX, 0,
                  "Как читать" if name == INDEX else "К системам", top)
        self.band(sheet, 0, 1, len(labels) - 1, "ELITE    /    0.150.0      •      ЗВЁЗДНЫЙ СПРАВОЧНИК",
                  self.fmt(NAVY, "#ACBAD5", 9, bold=True, indent=1))
        stop = min(7, len(labels) - 2)
        self.band(sheet, 1, 0, stop, title, self.fmt(NAVY, "#FFFFFF", 18, bold=True, indent=1))
        self.band(sheet, 1, stop + 1, len(labels)-1, "", self.fmt(NAVY))
        self.band(sheet, 2, 0, len(labels)-1, lead, self.fmt(PALE, INK, 11, indent=1))
        self.band(sheet, 3, 0, len(labels)-1, numbers,
                  self.fmt("#E1F5F0" if accent == TEAL else "#E1EBFB", accent, 10, bold=True, indent=1))
        for start, end, label, colour in groups:
            self.band(sheet, 4, start, end, label, self.fmt(colour, "#FFFFFF", 10, bold=True, indent=1))
            for col in range(start, end + 1):
                sheet.write_string(5, col, labels[col], self.fmt(colour, "#FFFFFF", 10,
                    text_wrap=True, bold=True, align="center", right=1, right_color="#7191AD"))
        return sheet

    def write(self, sheet, values, links, numbers=(), muted=(), highlights=None, decimals=None, boundary=False):
        row = START + len(self.expected[sheet.name])
        self.expected[sheet.name].append(values)
        alt = (row - START) % 2
        for col, value in enumerate(values):
            bg, fg = ("#F2F6FB" if alt else "#FFFFFF"), (GREY if col in muted else INK)
            style = {"align": "center"} if col in numbers else {"indent": 1}
            if boundary:
                style.update(top=1, top_color="#C4D3E5")
            if col in (decimals or {}):
                style.update(num_format=decimals[col])
            if col in (highlights or {}):
                bg, fg = highlights[col]
                style.update(bold=True)
            if col in links:
                target, target_row = links[col]
                color = TEAL if target == GAME or sheet.name == GAME else BLUE
                self.link(sheet, row, col, target, target_row, value,
                          self.fmt(bg, color, 10, bold=True, underline=1, **style))
            else:
                sheet.write(row, col, value, self.fmt(bg, fg, 10, **style))

    def build(self, data):
        systems = sorted(data["systems"], key=lambda s: (
            PICKS.index(s["profile"]["name"]) if s["profile"]["name"] in PICKS else len(PICKS),
            s["profile"]["name"].casefold()))
        index = self.table(INDEX, BLUE, "Именные системы   /   Архив и кампания",
            "Нажмите имя DOS, чтобы открыть объекты архива. Имя в рейсе ведёт к целям кампании. Для отбора используйте фильтры.",
            "119 систем     •     1 860 записей DOS     •     481 цель в рейсе     •     330 портов в архиве     •     42 действующих порта в кампании",
            [(0, 2, "01     СВЯЗЬ ПО АДРЕСУ", NAVY), (3, 9, "02     АРХИВ DOS   /   FFE", BLUE),
             (10, 17, "03     РЕЙС   /   ELITE", TEAL), (18, 24, "04     АДРЕСА И ПРОИСХОЖДЕНИЕ", GREY)],
            ["Имя DOS", "Имя в рейсе", "Где есть\nпорты", "Всего\nзаписей", "Звёзды\nDOS", "Планеты и\nмалые тела",
             "Луны\nDOS", "Порты на\nорбите", "Порты на\nповерхности", "Центры\nмасс", "Всего\nцелей", "Звёзды",
             "Планеты", "Луны", "Карликовые\nпланеты", "Астероиды", "Кометы", "Порты\nв рейсе",
             "Сектор X", "Сектор Y", "Запись", "ID DOS", "ID рейса", "Имя DOS\nИсточник", "Состав DOS\nИсточник"],
            [23, 31, 19, 12, 11, 15, 11, 13, 16, 12, 12, 11, 12, 10, 16, 14, 11, 12, 12, 12, 11, 16, 16, 20, 25],
            len(systems), 2)
        archive = self.table(DOS, BLUE, "Объекты DOS   /   Звёзды, планеты и порты",
            "Номер объекта действует внутри одной системы. Родитель показывает, вокруг чего он обращается или на чём расположен порт.",
            "202 звезды     •     815 планет и малых тел     •     482 спутника     •     117 орбитальных и 213 наземных портов     •     31 центр масс",
            [(0, 4, "01     ЗАПИСЬ В АРХИВЕ", BLUE), (5, 6, "02     РОДИТЕЛЬ", NAVY),
             (7, 10, "03     ПАРАМЕТРЫ МОДЕЛИ FFE", BLUE), (11, 12, "04     КОДЫ", GREY)],
            ["Система", "№", "Имя в досье", "Имя DOS", "Категория", "№ роди-\nтеля", "Родитель в досье",
             "Орбита,\nа. е.", "Период,\nсутки", "Температура,\n°C", "Масса звезды,\nв массах Солнца", "Код типа", "ID DOS"],
            [23, 8, 32, 27, 24, 12, 31, 17, 18, 17, 21, 12, 16], 1860, 1)
        game = self.table(GAME, TEAL, "Цели кампании   /   Объекты и службы",
            "Выберите систему или тип цели в фильтре. У портов указаны доступные услуги, у месторождений — ресурс. Для сбора водорода нужен сборщик.",
            "481 цель     •     120 звёзд     •     126 планет и 5 карликовых планет     •     69 спутников     •     118 астероидов     •     1 комета     •     42 порта",
            [(0, 3, "01     НАВИГАЦИЯ", TEAL), (4, 6, "02     ДОБЫЧА И ЗВЁЗДЫ", NAVY),
             (7, 10, "03     УСЛУГИ И РАЗМЕЩЕНИЕ ПОРТА", TEAL), (11, 12, "04     КОДЫ", GREY)],
            ["Имя DOS", "Имя в рейсе", "Цель в рейсе", "Тип цели", "Ресурс", "Сбор H₂", "Спектр\nзвезды",
             "Родитель порта", "Заправка", "Ремонт", "Специализация порта", "ID цели", "ID рейса"],
            [23, 31, 46, 26, 17, 12, 13, 26, 14, 13, 36, 16, 16], 481)
        tag = {"В обеих": ("#CDF3EA", TEAL), "Только в рейсе": ("#CBE8FF", BLUE),
               "Только DOS": ("#FFF0D7", OCHRE), "Портов нет": (PALE, GREY)}
        for i, system in enumerate(systems):
            d, g = system["profile"], system["live"]
            counts = g["bodies"]
            name_type = {"fixed": "Таблица имён", "gateway": "Особое имя", "core": "Генератор"}[system["name_type"]]
            source = "Шаблон" if system["handcrafted"] else "Расчёт с поправкой" if d["corrected"] else "Расчёт"
            status = port_status(system)
            highlights = {2: tag[status], 3: ("#E4EDFC", BLUE), 10: ("#E0F5F1", TEAL)}
            if d["corrected"]:
                highlights[24] = ("#FFF0D7", OCHRE)
            self.write(index, [d["name"], g["name"], status, len(d["rows"]), *[d[k] for k in DOS_FIELDS],
                len(g["rows"]), g["stars"], counts["planet"] + counts["gas"], counts["moon"], counts["dwarf"],
                counts["asteroid"], counts["comet"], g["ports"], system["x"], system["y"], system["slot"] + 1,
                d["id"], g["id"], name_type, source],
                {0: (DOS, START + len(self.expected[DOS])), 1: (GAME, START + len(self.expected[GAME]))},
                numbers=range(3, 23), muted=range(18, 25), highlights=highlights)
            go_back = {0: (INDEX, START + i)}
            for b in d["rows"]:
                kind = b["kind"]
                shown = "gas" if kind == "planet" and 13 <= b["type_code"] <= 16 else kind
                physical = kind in ("star", "planet", "moon")
                parent = d["rows"][b["parent"] - 1]["name"] if b["parent"] else None
                temperature = b["temperature_c"] if kind in ("moon", "planet") and b["temperature_c"] > -273 else None
                self.write(archive, [d["name"], b["index"], b["name"], b["name_en"], LABELS[shown], b["parent"] or None,
                    parent, b["a_au"] if physical and b["a_au"] > 0 else None,
                    b["period_days"] if physical and b["period_days"] > 0 else None, temperature,
                    b["mass_solar"] if kind == "star" and b["mass_solar"] > 0 else None, b["type_code"], d["id"]],
                    go_back, numbers=[1, 5, 7, 8, 9, 10, 11, 12], muted=[3, 6, 11, 12],
                    highlights={4: tag["Только DOS"]} if kind.endswith("_port") else {4: ("#E2EDFF", BLUE)} if kind == "star" else {},
                    decimals={7: "0.000000", 8: "#,##0.000", 10: "0.000000"}, boundary=b["index"] == 1)
            for n, b in enumerate(g["rows"]):
                service = b["service"]
                def button(key):
                    return ("Да" if service[key] else "Нет") if service else None
                self.write(game, [d["name"], g["name"], b["name"], LABELS[service.get("kind", b["kind"])],
                    MINERALS[b["resource"]], "Да" if b["hydrogen"] else None, b["spectrum"] or None, service.get("parent"),
                    button("refuel"), button("repair"), service.get("specialty"), b["id"], g["id"]],
                    go_back, numbers=[5, 6, 8, 9, 11, 12], muted=[1, 11, 12],
                    highlights={3: tag["В обеих"]} if service else {}, boundary=n == 0)
        self.guide(systems, data["variant"])
        self.book.close()

    def guide(self, systems, variant):
        sheet = self.sheets[GUIDE]
        self.init_sheet(sheet, OCHRE, [19] * 8)
        sheet.freeze_panes(2, 0)
        sheet.set_default_row(23)
        self.band(sheet, 0, 0, 7, "ELITE    /    0.150.0      •      СПРАВОЧНИК ПИЛОТА",
                  self.fmt(NAVY, "#79E2CC", 10, indent=1, bold=True))
        sheet.set_row(1, 34)
        self.band(sheet, 1, 0, 7, "Как сопоставить архив с картой рейса",
                  self.fmt(NAVY, "#FFFFFF", 18, bold=True, indent=1))
        for i, caption in enumerate([INDEX, DOS, GAME]):
            col = [0, 2, 5][i]
            end = [1, 4, 7][i]
            fmt = self.fmt("#E1EBFB" if i != 2 else "#D9F5EF", BLUE if i != 2 else TEAL,
                           11, bold=True, underline=1, align="center")
            self.band(sheet, 2, col, end, "", fmt)
            self.link(sheet, 2, col, caption, 0, caption, fmt)

        def section(row, title, colour=BLUE):
            self.band(sheet, row, 0, 7, title, self.fmt(colour, "#FFFFFF", 10, indent=1, bold=True))

        def note(row, key, text, height=39, target=None):
            sheet.set_row(row, height)
            bg = "#F2F6FB" if row % 2 == 0 else "#FFFFFF"
            fmt = self.fmt(bg, BLUE if target else INK, 11, bold=True, text_wrap=True, indent=1, underline=int(bool(target)))
            self.band(sheet, row, 0, 1, key, fmt)
            if target:
                i = next(i for i, x in enumerate(systems) if x["profile"]["name"] == target)
                self.link(sheet, row, 0, INDEX, START + i, key, fmt)
            self.band(sheet, row, 2, 7, text, self.fmt(bg, INK, 11, indent=1, text_wrap=True))

        section(3, "01     ЧТО ПОКАЗЫВАЕТ СРАВНЕНИЕ")
        note(4, "119 уникальных адресов", "В таблице 117 имён из фиксированного списка FFE, включая Sol. Добавлены Gateway и Quena, первая запись центрального сектора 4096 / 4096. Это выборка галактики.")
        note(5, "Поиск на карте", "В новой кампании откройте систему, затем ищите её по имени DOS или по имени рейса. В досье откройте архив. Имена в таблице ведут к спискам, ссылка на систему возвращает к сравнению.")
        note(6, "Для полёта", "Цели и услуги смотрите на листе «Цели кампании». Совпадение адреса связывает две системы в досье. Тела и порты по отдельности могут различаться даже при равных количествах.")
        section(7, "02     ГДЕ ВЫ НАЙДЁТЕ ПОРТЫ", TEAL)
        for i, (n, text) in enumerate([(19, "Порты в обеих"), (54, "Только в DOS"), (2, "Только в рейсе"), (44, "Портов нет")]):
            a = 2 * i
            self.band(sheet, 8, a, a+1, str(n), self.fmt("#DEEFEF", TEAL, 17, bold=True, align="center"))
            self.band(sheet, 9, a, a+1, text, self.fmt("#DEEFEF", INK, 10, bold=True, align="center"))
        sheet.set_row(8, 29)
        note(10, "73 системы в архиве", "В модели FFE есть 117 орбитальных и 213 наземных портов. В кампании для этих 119 адресов действуют 21 орбитальный порт, 11 площадок и 10 ангаров в 21 системе.")
        note(11, "Lave", "В архиве есть станция Lave Station у планеты Planet Lave. В кампании этот адрес ведёт в Морнавен E79E7, где действующего порта нет.", target="Lave")
        note(12, "Mizar и FU 46", "К этим двум адресам в архиве порты не приписаны. В рейсе у каждого есть орбитальный порт и наземный порт. Ссылка слева ведёт к Mizar.", target="Mizar")
        section(13, "03     КАК СЧИТАТЬ ОБЪЕКТЫ")
        note(14, "Sol", "В DOS Плутон и Церера входят в 10 планет и малых тел. В кампании 8 планет, 5 карликовых планет, 25 спутников, Солнце и комета. Сцена Sol использует отдельный каталог NASA и JPL.", target="Sol")
        note(15, "Quena", "В архиве две звезды, Quena A и Quena B, и общий центр масс. В Сердцевине кампании есть звезда, планета Остов и астероид Скол. Центры масс учитываются только в числе записей архива.", target="Quena")
        note(16, "Газовые гиганты и спутники", "Газовые гиганты включены в общее число планет. Спутники выделены отдельно. Найти родителя можно по номеру в той же системе. Цифры в столбце «Запись» отсчитываются от единицы, как в досье.")
        note(17, "Параметры и единицы", "Орбита указана в астрономических единицах, период в сутках. Значения рассчитаны по модели FFE. Пустая ячейка означает, что показатель не применяется или в досье нет значения.")
        section(18, "04     ИСТОЧНИКИ И ГРАНИЦЫ ПРОВЕРКИ", GREY)
        note(19, "Архив FFE / JJFFE", "Состав берётся из dos_system_profile.gd. В 12 системах применяются шаблоны, у 107 состав рассчитывается. Версия генератора " + variant + ". Это реконструкция по данным проекта.", 46)
        note(20, "Beta Lyrae", "Единственная поправка к входным параметрам в этой выборке. Генератор снижает предельное кодовое значение массы на единицу, чтобы получить допустимый профиль.", target="Beta Lyrae")
        note(21, "Имена и коды", "Названия взяты из sector_names.gd и записей FFE. Знаки ^ и [ сохранены в исходной записи. Пробелы по краям удалены. Имя в досье учитывает переводы игры. Коды DOS и кампании различаются.")
        note(22, "Кампания Elite 0.150.0", "Для каждой системы в отдельном тестовом сеансе выставлены открытие и текущий адрес. Списки получены из local_targets() и досье игры. Работа портов проверена через station_operational(). Фактический маршрут и посадка не проверялись.", 52)
        note(23, "Фильтры и ссылки", "Числа над таблицами относятся ко всей выборке. Если переход ведёт к скрытой строке, сбросьте фильтр. Внутренние ссылки привязаны к исходному порядку строк, поэтому используйте фильтры без пересортировки.")
        sheet.print_area(0, 0, 23, 7)

    def verify_file(self, path):
        book = openpyxl.load_workbook(path)
        assert tuple(book.sheetnames) == (INDEX, DOS, GAME, GUIDE)
        for sheet_name, expected in self.expected.items():
            ws = book[sheet_name]
            if expected:
                assert ws.auto_filter.ref and ws.max_row == len(expected) + START
            for r, values in enumerate(expected, START + 1):
                for c, value in enumerate(values, 1):
                    cell = ws.cell(r, c)
                    actual = cell.value
                    if type(value) is float:
                        assert isinstance(actual, (float, int)) and math.isclose(value, actual, rel_tol=1e-14)
                    else:
                        assert value == actual, (sheet_name, r, c, value, actual)
            assert all(cell.data_type not in ("e", "f") for row in ws for cell in row)
        for (name, row, col), target in self.links.items():
            link = book[name].cell(row + 1, col + 1).hyperlink
            assert link and link.location == target and not link.target
            section, cell = target.split("!")
            assert book[section.strip("'")][cell].value
        book.close()
        print(f"Verified {sum(map(len, self.expected.values()))} rows and {len(self.links)} internal links.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--project", type=Path, default=HERE.parents[2] / "orbit-relay")
    args = parser.parse_args()
    args.output.parent.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory() as temp:
        data = export(args.project.resolve(), Path(temp) / "catalog.json")
        validate(data)
        target = Path(temp) / "checked.xlsx"
        writer = Catalogue(target)
        writer.build(data)
        writer.verify_file(target)
        args.output.write_bytes(target.read_bytes())
        print(args.output)


if __name__ == "__main__":
    main()
