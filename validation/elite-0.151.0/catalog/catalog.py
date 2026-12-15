#!/usr/bin/env python3
"""Regenerate the Elite 0.151.0 Russian catalogue without connecting to a service.

From repository root, using Godot 4.6.3, Python 3.10+, xlsxwriter and openpyxl:
python3 validation/elite-0.151.0/catalog/catalog.py /tmp/Elite-0.151.0-catalog.xlsx
Pass --project /path/to/Elite-0.151.0 for the unzipped source, or --pack
/path/to/apk-assets.zip for the compiled assets prepared by verify.py.
The pinned 0.150.0 workbook supplies the historical target IDs and labels.
"""
import argparse
import collections
import datetime as dt
import hashlib
import json
import math
import os
from pathlib import Path
import subprocess
import tempfile

import openpyxl
import xlsxwriter

HERE = Path(__file__).resolve().parent
VERSION = "0.151.0"
BASELINE = HERE.parents[2] / "deliverables/elite-0.150.0/Elite-0.150.0-catalog.xlsx"
PRIOR_HASH = "5ed60a3fbc6fa7b9258728fe65d3a3ebbe5fb91676bfbc8027ac71e7fdce0363"
INDEX, DOS, GAME, PORTS, GUIDE = "Системы", "Объекты DOS", "Цели кампании", "Порты", "Как читать"
PICKS = ["Sol", "Lave", "Gateway", "Quena", "Alpha Centauri"]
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
START = 6
ADDED, KEPT, EXTRA, CENTRE = "Новая цель", "Прежний ID", "Кампания", "Справочно"
TINT = {ADDED: ("#D8F4EA", TEAL), KEPT: ("#E1EDFF", BLUE), EXTRA: ("#FFF0D7", OCHRE), CENTRE: (PALE, GREY)}


def export(project, path, pack):
    env = dict(os.environ, XDG_DATA_HOME=str(path.parent / "data"),
               XDG_CONFIG_HOME=str(path.parent / "config"), XDG_CACHE_HOME=str(path.parent / "cache"))
    command = ["godot", "--headless", "--path", str(path.parent if pack else project)]
    if pack:
        command += ["--main-pack", str(pack.resolve())]
    command += ["--script", str(HERE / "export.gd"), "--", str(path)]
    result = subprocess.run(command, env=env, timeout=360, capture_output=True, text=True)
    print(result.stdout.strip())
    if result.returncode or "ERROR:" in result.stdout + result.stderr:
        raise RuntimeError("Export failed. " + result.stderr[-2048:])
    return json.loads(path.read_text(encoding="utf-8"))


def previous(path):
    if hashlib.sha256(path.read_bytes()).hexdigest() != PRIOR_HASH:
        raise ValueError(f"Expected published Elite 0.150.0 catalogue, got {path}")
    prior = openpyxl.load_workbook(path, read_only=True, data_only=True)
    systems = {}
    for entry in prior[INDEX].iter_rows(min_row=START+1, values_only=True):
        systems[entry[22]] = {"name": entry[1], "dos": entry[21], "count": entry[10],
                              "ports": entry[17], "rows": {}}
    for entry in prior[GAME].iter_rows(min_row=START+1, values_only=True):
        system = systems[entry[12]]
        assert system["name"] == entry[1] and entry[11] not in system["rows"]
        system["rows"][entry[11]] = entry[2]
    prior.close()
    assert len(systems) == 119 and sum(len(s["rows"]) for s in systems.values()) == 481
    return systems


def status(row):
    if not row:
        return CENTRE
    return ADDED if row["added"] else KEPT if row["dos"] else EXTRA


def validate(data, baseline):
    systems = data["systems"]
    assert data["version"] == VERSION
    assert len(systems) == len({s["profile"]["id"] for s in systems}) == len({s["live"]["id"] for s in systems}) == 119
    assert collections.Counter(s["name_type"] for s in systems) == {"fixed": 117, "gateway": 1, "core": 1}
    assert [s["profile"]["name"] for s in systems if s["profile"]["corrected"]] == ["Beta Lyrae"]
    assert sum(s["handcrafted"] for s in systems) == 12
    dos_counts, game_counts, services, mapping, parents = (collections.Counter() for _ in range(5))
    for system in systems:
        d, g = system["profile"], system["live"]
        old = baseline[g["id"]]
        assert old["dos"] == d["id"] == system["x"] | (system["y"] << 13) | (system["slot"] << 26)
        assert system["source_name"].strip() == d["name"]
        assert g["name"] == ("Sol / Солнечная система" if d["name"] == "Sol" else d["name"])
        dc = collections.Counter(r["kind"] for r in d["rows"])
        gc = collections.Counter(r["kind"] for r in g["rows"])
        for attr, kind in zip(DOS_FIELDS, DOS_KINDS):
            assert d[attr] == dc[kind]
        assert all(gc[k] == v for k, v in g["bodies"].items())
        assert gc["star"] == g["stars"] and gc["port"] == g["ports"]
        actual = {r["id"]: r for r in g["rows"]}
        matches = {r["dos"]: r for r in g["rows"] if r["dos"]}
        assert len(actual) == len(g["rows"])
        assert len(matches) == sum(bool(r["dos"]) for r in g["rows"])
        assert set(old["rows"]) == {r["id"] for r in g["rows"] if not r["added"]}
        assert len(old["rows"]) == old["count"] and old["ports"] == sum(
            bool(r["service"]) and not r["added"] for r in g["rows"])
        assert set(matches) == {r["index"] for r in d["rows"] if r["kind"] != "barycenter"}
        for ix, record in enumerate(d["rows"], 1):
            assert record["index"] == ix and 0 <= record["parent"] < ix
            assert record["name_en"] and record["name"]
            if record["kind"] == "barycenter":
                mapping[CENTRE] += 1
                continue
            row = matches[ix]
            assert row["name"] == record["name"], (d["name"], row["name"], record["name"])
            parent = record["parent"]
            if not parent:
                assert row["parent"] == -1 and row["id"] == g["primary"]
                parents["root"] += 1
            elif parent in matches:
                assert row["parent"] == matches[parent]["id"], (d["name"], ix, row["name"])
                parents["direct"] += 1
            else:
                assert d["rows"][parent - 1]["kind"] == "barycenter"
                assert row["parent"] == (-1 if row["id"] == g["primary"] else g["primary"])
                parents["primary_frame"] += 1
            if record["kind"].endswith("_port"):
                assert row["service"]["kind"] == ("orbit" if record["kind"] == "orbital_port" else "pad")
            elif record["kind"] == "planet":
                assert row["kind"] in ("planet", "gas", "dwarf")
            else:
                assert row["kind"] == record["kind"]
        for row in g["rows"]:
            assert not row["added"] or row["dos"]
            mapping[status(row)] += 1
            service = row["service"]
            assert bool(service) == (row["kind"] == "port")
            if service:
                assert service["id"] == row["id"] and service["name"] == row["name"]
                assert service["parent"] == actual[row["parent"]]["name"]
                assert service["specialty"] and service["refuel"] and service["repair"]
                assert all(service[k] > 0 for k in ("hydrogen_stock", "hydrogen_quote", "refuel_cost", "repair_cost"))
                services[service["kind"]] += 1
            ancestor, seen = row, set()
            while ancestor["parent"] >= 0:
                assert ancestor["id"] not in seen
                seen.add(ancestor["id"])
                ancestor = actual[ancestor["parent"]]
            assert ancestor["id"] == g["primary"]
        dos_counts.update(dc)
        game_counts.update(gc)
    assert dos_counts == dict(zip(DOS_KINDS, [202, 815, 482, 117, 213, 31]))
    assert game_counts == {"star": 202, "planet": 642, "gas": 288, "moon": 529, "dwarf": 5,
                           "asteroid": 118, "comet": 1, "port": 372}
    assert mapping == {CENTRE: 31, KEPT: 153, ADDED: 1676, EXTRA: 328}
    assert services == {"orbit": 138, "pad": 224, "hangar": 10}
    assert parents == {"direct": 1642, "primary_frame": 95, "root": 92}
    assert len({b["id"] for s in systems for b in s["live"]["rows"]}) == sum(game_counts.values())
    result = {"version": VERSION, "prior_workbook_sha256": PRIOR_HASH, "systems": len(systems),
              "systems_with_ports": sum(s["live"]["ports"] > 0 for s in systems),
              "dos": dict(dos_counts), "campaign": dict(game_counts),
              "services": dict(services), "mapping": dict(mapping), "parent_checks": dict(parents),
              "scope": "Disposable pilots, actual target selection and service queries. No flights, purchases or docking."}
    assert result["systems_with_ports"] == 75
    return result


class Catalogue:
    def __init__(self, path):
        self.book = xlsxwriter.Workbook(str(path), {"strings_to_formulas": False, "strings_to_urls": False})
        self.book.set_properties({"title": f"Elite {VERSION} · Именные системы",
            "subject": "Архив FFE и цели рейса", "author": "Elite",
            "created": dt.datetime(2026, 12, 15)})
        self.sheets = {name: self.book.add_worksheet(name) for name in (INDEX, DOS, GAME, PORTS, GUIDE)}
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
        sheet.write_url(row, col, "internal:" + location, fmt, str(caption), "Открыть лист «" + target + "»")
        if type(caption) is int:
            # Keep numeric values and their filter/sum behaviour under internal links.
            sheet.write_number(row, col, caption, fmt)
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
        self.band(sheet, 0, 1, len(labels) - 1, "ELITE    /    0.151.0      •      ЗВЁЗДНЫЙ СПРАВОЧНИК",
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

    def build(self, data, baseline):
        systems = sorted(data["systems"], key=lambda s: (
            PICKS.index(s["profile"]["name"]) if s["profile"]["name"] in PICKS else len(PICKS),
            s["profile"]["name"].casefold()))
        index = self.table(INDEX, BLUE, "Именные системы   /   Полёты и порты",
            "Имя системы открывает цели, число портов ведёт к службам. В столбце «Архив» нажмите число записей, чтобы увидеть исходные имена.",
            "119 систем     •     481 прежняя цель     +     1 676 новых     =     2 157 целей     •     372 действующих порта в 75 системах",
            [(0, 4, "01     НАВИГАЦИЯ", NAVY), (5, 9, "02     СВЕРКА С DOS", BLUE),
             (10, 15, "03     РЕЙС 0.151.0", TEAL), (16, 20, "04     АДРЕСА", GREY)],
            ["Система", "Имя в 0.150.0", "Цели\nсейчас", "Новые\nцели", "Порты", "Архив\nзаписей",
             "Прежний\nID", "Цели\nкампании", "Центры\nмасс", "Порты\nDOS", "Звёзды", "Планеты\nс гигантами", "Спутники",
             "Карликовые\nпланеты", "Астероиды", "Кометы", "Сектор X", "Сектор Y", "Запись", "ID DOS", "ID рейса"],
            [23, 31, 12, 12, 11, 12, 12, 14, 12, 12, 11, 16, 13, 16, 13, 11, 12, 12, 11, 16, 16],
            len(systems))
        archive = self.table(DOS, BLUE, "Объекты DOS   /   Связь с целями",
            "Имя в игре открывает цель. Номер родителя относится к той же системе. Для центров масс показана только запись из архива.",
            "1 860 записей     •     1 829 целей     •     31 центр масс     •     202 звезды     •     815 планет и малых тел     •     482 спутника     •     330 портов",
            [(0, 5, "01     ЗАПИСЬ DOS И СООТВЕТСТВИЕ", BLUE), (6, 8, "02     РОДИТЕЛЬСКИЕ ОБЪЕКТЫ", NAVY),
             (9, 12, "03     ПАРАМЕТРЫ МОДЕЛИ FFE", BLUE), (13, 15, "04     КОДЫ", GREY)],
            ["Система", "№", "Имя DOS", "Имя в игре", "Категория DOS", "Статус", "№ роди-\nтеля",
             "Родитель в досье", "Связь в полёте", "Орбита,\nа. е.", "Период,\nсутки", "Температура,\n°C",
             "Масса звезды,\nв массах Солнца", "Код типа", "ID DOS", "ID цели"],
            [23, 8, 28, 33, 24, 18, 12, 32, 24, 17, 18, 17, 21, 12, 16, 16], 1860)
        game = self.table(GAME, TEAL, "Цели кампании   /   До и после обновления",
            "Имя цели ведёт в архив, родитель открывает свою строку. У порта нажмите на тип, чтобы узнать тарифы. Для сбора водорода нужен сборщик.",
            "2 157 целей     •     202 звезды     •     930 планет с гигантами и 5 карликовых планет     •     529 спутников     •     118 астероидов     •     1 комета     •     372 порта",
            [(0, 4, "01     НАВИГАЦИЯ", TEAL), (5, 7, "02     СВЯЗЬ ВЕРСИЙ", NAVY),
             (8, 10, "03     РЕСУРСЫ", TEAL), (11, 12, "04     КОДЫ", GREY)],
            ["Система", "Цель в рейсе", "Статус", "Тип цели", "Родитель в полёте", "№ DOS",
             "Имя DOS", "Прежнее имя цели", "Ресурс", "Сбор H₂", "Спектр\nзвезды", "ID цели", "ID рейса"],
            [23, 42, 18, 26, 42, 10, 27, 46, 15, 13, 12, 16, 16], 2157)
        ports = self.table(PORTS, TEAL, "Порты   /   Заправка, ремонт и водород",
            "Цены показывают базовый тариф за единицу и цену одной канистры на старте. Нажмите имя порта или родителя, чтобы открыть цель в рейсе.",
            "372 порта     •     138 орбитальных станций     •     224 открытые площадки     •     10 ангаров     •     330 портов из DOS и 42 прежних порта кампании",
            [(0, 4, "01     РАЗМЕЩЕНИЕ", NAVY), (5, 8, "02     СЛУЖБЫ И РЫНОК", TEAL),
             (9, 10, "03     ИМЕНА", BLUE), (11, 12, "04     КОДЫ", GREY)],
            ["Система", "Название порта", "Тип порта", "Родитель", "Статус", "Заправка,\nкр. / ед.",
             "Ремонт,\nкр. / ед.", "Водород,\nканистр", "Канистра,\nкр.", "Специализация", "Имя DOS", "ID порта", "ID рейса"],
            [23, 42, 26, 42, 18, 14, 13, 15, 14, 35, 29, 16, 16], 372)
        for i, system in enumerate(systems):
            d, g = system["profile"], system["live"]
            old = baseline[g["id"]]
            name = d["name"]
            counts = g["bodies"]
            dos_base = START + len(self.expected[DOS])
            nav_base = START + len(self.expected[GAME])
            port_base = START + len(self.expected[PORTS])
            local = {r["id"]: r for r in g["rows"]}
            nav = {key: (GAME, nav_base+n) for n, key in enumerate(local)}
            historical = {r["index"]: (DOS, dos_base+n) for n, r in enumerate(d["rows"])}
            mapped = {r["dos"]: r for r in g["rows"] if r["dos"]}
            stats = collections.Counter(status(r) for r in g["rows"])
            go = {0: (GAME, nav_base), 5: (DOS, dos_base)}
            if g["ports"]:
                go[4] = (PORTS, port_base)
            self.write(index, [name, old["name"], len(local), stats[ADDED], g["ports"],
                len(d["rows"]), stats[KEPT], stats[EXTRA], d["barycenters"], d["orbital_ports"] + d["surface_ports"],
                g["stars"], counts["planet"] + counts["gas"], counts["moon"], counts["dwarf"], counts["asteroid"],
                counts["comet"], system["x"], system["y"], system["slot"]+1, d["id"], g["id"]], go,
                numbers=range(2, 21), muted=[1, 16, 17, 18, 19, 20], highlights={2: TINT[KEPT], 3: TINT[ADDED], 7: TINT[EXTRA]})
            go_back = {0: (INDEX, START + i)}
            for record in d["rows"]:
                kind = record["kind"]
                shown = "gas" if kind == "planet" and 13 <= record["type_code"] <= 16 else kind
                physical = kind in ("star", "planet", "moon")
                ix = record["index"]
                parent = d["rows"][record["parent"] - 1] if record["parent"] else None
                row = mapped.get(ix)
                label = status(row)
                relation = ("Справочно" if not row else "Нет родителя" if not parent else
                            ("Начало отсчёта" if row["parent"] < 0 else "Вокруг главной")
                            if parent["kind"] == "barycenter" else "Совпадает")
                temperature = record["temperature_c"] if kind in ("moon", "planet") and record["temperature_c"] > -273 else None
                links = go_back.copy()
                if row:
                    links[3] = nav[row["id"]]
                if parent:
                    links[7] = historical[parent["index"]]
                self.write(archive, [name, ix, record["name_en"], row["name"] if row else None, LABELS[shown], label,
                    record["parent"] or None, parent["name"] if parent else None, relation,
                    record["a_au"] if physical and record["a_au"] > 0 else None,
                    record["period_days"] if physical and record["period_days"] > 0 else None, temperature,
                    record["mass_solar"] if kind == "star" and record["mass_solar"] > 0 else None,
                    record["type_code"], d["id"], row["id"] if row else None], links,
                    numbers=[1, 6, 9, 10, 11, 12, 13, 14, 15], muted=[8, 13, 14, 15], highlights={5: TINT[label]},
                    decimals={9: "0.000000", 10: "#,##0.000", 12: "0.000000"}, boundary=ix == 1)
            for n, row in enumerate(g["rows"]):
                service = row["service"]
                label = status(row)
                links = go_back.copy()
                record = d["rows"][row["dos"]-1] if row["dos"] else None
                source = record["name_en"] if record else None
                if record:
                    links[1] = historical[row["dos"]]
                if service:
                    links[3] = (PORTS, START + len(self.expected[PORTS]))
                parent = local.get(row["parent"])
                if parent:
                    links[4] = nav[parent["id"]]
                self.write(game, [name, row["name"], label, LABELS[service.get("kind", row["kind"])],
                    parent["name"] if parent else None, row["dos"] or None, source, old["rows"].get(row["id"]),
                    MINERALS[row["resource"]], "Да" if row["hydrogen"] else None, row["spectrum"] or None,
                    row["id"], g["id"]], links, numbers=[5, 9, 10, 11, 12], muted=[7, 11, 12],
                    highlights={2: TINT[label]}, boundary=n == 0)
                if service:
                    plinks = {**go_back, 1: nav[row["id"]], 3: nav[parent["id"]]}
                    if record:
                        plinks[10] = historical[row["dos"]]
                    self.write(ports, [name, row["name"], LABELS[service["kind"]], parent["name"], label, service["refuel_cost"],
                        service["repair_cost"], service["hydrogen_stock"], service["hydrogen_quote"], service["specialty"],
                        source, row["id"], g["id"]], plinks, numbers=[5, 6, 7, 8, 11, 12], muted=[11, 12],
                        highlights={4: TINT[label]}, boundary=START+len(self.expected[PORTS]) == port_base)
        self.guide(systems, data["variant"])
        self.book.close()

    def guide(self, systems, variant):
        sheet = self.sheets[GUIDE]
        self.init_sheet(sheet, OCHRE, [19] * 8)
        sheet.freeze_panes(3, 0)
        sheet.set_default_row(23)
        self.band(sheet, 0, 0, 7, "ELITE    /    0.151.0      •      СПРАВОЧНИК ПИЛОТА",
                  self.fmt(NAVY, "#79E2CC", 10, indent=1, bold=True))
        sheet.set_row(1, 34)
        self.band(sheet, 1, 0, 7, "Как найти объект DOS в игре",
                  self.fmt(NAVY, "#FFFFFF", 18, bold=True, indent=1))
        for i, caption in enumerate([INDEX, DOS, GAME, PORTS]):
            col = 2 * i
            fmt = self.fmt("#E1EBFB" if i < 2 else "#D9F5EF", BLUE if i < 2 else TEAL,
                           11, bold=True, underline=1, align="center")
            self.band(sheet, 2, col, col+1, "", fmt)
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
                self.link(sheet, row, 0, INDEX, START+i, key, fmt)
            self.band(sheet, row, 2, 7, text, self.fmt(bg, INK, 11, indent=1, text_wrap=True))

        section(3, "01     ЧЕТЫРЕ СТАТУСА")
        for i, (n, text) in enumerate([(1676, ADDED), (153, KEPT), (328, EXTRA), (31, CENTRE)]):
            a = 2 * i
            self.band(sheet, 4, a, a+1, f"{n:,}".replace(",", " "), self.fmt(*TINT[text], 17, bold=True, align="center"))
            self.band(sheet, 5, a, a+1, text, self.fmt(TINT[text][0], INK, 10, bold=True, align="center"))
        sheet.set_row(4, 29)
        note(6, "Новая цель и прежний ID", "Добавлено 1 676 целей. Ещё 153 тела получили соответствия в DOS с сохранением прежних номеров. Вместе они дают 1 829 выбираемых объектов из архива.")
        note(7, "Кампания и справка", "328 прежних целей кампании не связаны с записями DOS. Они доступны в полёте. 31 центр масс остаётся в архиве для описания систем из нескольких звёзд.")
        note(8, "119 уникальных адресов", "В таблице 117 фиксированных имён FFE, включая Sol. Добавлены Gateway и Quena, первая запись центрального сектора 4096 / 4096. Выводы относятся к этой выборке.")
        section(9, "02     ГДЕ НАЙТИ УСЛУГИ", TEAL)
        note(10, "75 систем с портами", "В архиве 117 орбитальных и 213 наземных портов. В игре к ним добавляются 42 прежних порта. На листе «Порты» можно отфильтровать систему и тип посадки.")
        note(11, "Lave", "Выберите «Рейсы → Рейс из Lave». В архиве ищите Lave Station, в полёте выберите «Станция Лейв». Родитель станции — «Планета Лейв».", target="Lave")
        note(12, "Gateway", "В системе доступны 3 орбитальных и 9 наземных портов из архива. Проверьте стоимость ремонта, заправки и одной канистры водорода на листе «Порты».", target="Gateway")
        note(13, "Цена и запас", "Приведены базовые тарифы до скидок экипажа и контрактов. Цена покупки одной канистры и запас водорода отражают рынок нового пилота. В пути они меняются.")
        section(14, "03     ОБЪЕКТЫ И РОДИТЕЛИ")
        note(15, "Sol", "В DOS Плутон и Церера входят в число планет и малых тел. В игре 8 планет, 5 карликовых планет, 27 спутников, Солнце, комета и 18 портов. Всего 60 целей.", target="Sol")
        note(16, "Quena", "В архиве звёзды Quena A и Quena B обращаются вокруг общего центра масс. В полёте используется система отсчёта главной звезды. Помимо двух звёзд сохранены планета и астероид.", target="Quena")
        note(17, "Сопоставление родителей", "У 1 642 записей прямой родитель совпал. У 95 родителем в архиве указан центр масс, в игре используется главная звезда. У 92 корневых записей родитель отсутствует.")
        note(18, "Параметры и единицы", "Орбиты в астрономических единицах, периоды в сутках и температуры рассчитаны по модели FFE. В полёте расстояния и длительность движения масштабируются.")
        section(19, "04     ГРАНИЦЫ ПРОВЕРКИ", GREY)
        note(20, "Откуда данные", "Состав систем восстановлен из профилей DOS. В 12 системах применяются шаблоны, у 107 состав рассчитывается. Вариант генератора " + variant + ".", 46)
        note(21, "Beta Lyrae", "В этой системе применена защитная поправка генератора. Предельное кодовое значение массы снижено на единицу, чтобы получить допустимый профиль.", target="Beta Lyrae")
        note(22, "Проверка через игру", "Для каждой системы создан отдельный пилот с открытым адресом. Проверены выбор всех целей, родительские связи, данные служб и рынков. В этом испытании стыковки и покупки не выполнялись.", 48)
        note(23, "Фильтры и ссылки", "Нажимайте подчёркнутые имена, чтобы переключаться между таблицами. Если строка скрыта, сбросьте фильтр. Ссылки привязаны к исходному порядку строк.")
        sheet.print_area(0, 0, 23, 7)

    def verify_file(self, path):
        book = openpyxl.load_workbook(path)
        assert tuple(book.sheetnames) == (INDEX, DOS, GAME, PORTS, GUIDE)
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
    if not __debug__:
        raise RuntimeError("Enable Python assertions for catalogue verification")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--project", type=Path, default=HERE.parents[2] / "orbit-relay")
    source.add_argument("--pack", type=Path)
    parser.add_argument("--previous", type=Path, default=BASELINE)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    args.output.parent.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory() as temp:
        path = Path(temp) / "catalog.json"
        data = export(args.project.resolve(), path, args.pack)
        baseline = previous(args.previous)
        report = validate(data, baseline)
        report["export_sha256"] = hashlib.sha256(path.read_bytes()).hexdigest()
        target = Path(temp) / "checked.xlsx"
        writer = Catalogue(target)
        writer.build(data, baseline)
        writer.verify_file(target)
        report["internal_links"] = len(writer.links)
        raw = target.read_bytes()
        report["workbook_sha256"] = hashlib.sha256(raw).hexdigest()
        print(json.dumps(report, ensure_ascii=False))
        args.output.write_bytes(raw)
        if args.report:
            args.report.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(args.output)


if __name__ == "__main__":
    main()
