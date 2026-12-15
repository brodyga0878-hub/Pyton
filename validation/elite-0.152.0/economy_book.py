"""Build the Elite 0.152.0 player workbook. Requires openpyxl and XlsxWriter.

    python3 validation/elite-0.152.0/economy_book.py REPORT.json OUTPUT.xlsx
"""
import argparse
from collections import Counter
import json
from pathlib import Path
import re
from typing import NamedTuple

from openpyxl import load_workbook
import xlsxwriter


ROOT = Path(__file__).resolve().parents[2]
SCRIPTS = ROOT / "orbit-relay" / "scripts"
CATALOG = ROOT / "deliverables/elite-0.151.0/Elite-0.151.0-catalog.xlsx"
VERSION = "0.152.0"
BLUE, GREEN, GOLD = "#165CA3", "#08735F", "#A1550F"
NAVY, SLATE, INK = "#112940", "#234460", "#1C354B"
BG, SEA, SKY = "#F0F5F9", "#DAF4ED", "#E1EFFE"
PROFILES = {"mining": "Добыча", "industry": "Техника", "research": "Наука",
            "transit": "Снабжение", "food": "Питание", "recycling": "Переработка"}
NUM = '#,##0;[Red](#,##0);0'
HEAD = 5  # zero-based worksheet row
FIRST = HEAD + 1


def check(ok, message):
    if not ok:
        raise ValueError(message)


def literal(script, key):
    """Read the specific JSON-style GDScript constants, without evaluating code."""
    source = (SCRIPTS / script).read_text(encoding="utf-8")
    match = re.search(rf"^const {key} := (.+?)(?=\n[^\t }}\]]|\Z)", source, re.S | re.M)
    check(match, f"Missing {key} in {script}")
    text = re.sub(r",\s*(?=[}\]])", "", match[1]).strip()
    return json.loads(text)


RECIPES = literal("production_plan.gd", "RECIPES")
RESERVE = literal("production_plan.gd", "DEPOSIT_RESERVE")
NORMAL = literal("supply_network.gd", "NORMAL")
TARGETS = {p: NORMAL | overrides for p, overrides in literal("supply_network.gd", "TARGETS").items()}
SPECIALTIES = literal("port_economy.gd", "SPECIALTIES")
GOODS = literal("port_economy.gd", "LOCAL_GOODS")
NAMES = {"ore": "Руда", "ice": "Лёд", "crystal": "Кристаллы", "grain": "Зерно",
         "rations": "Рационы", "hydrogen": "Водород", "alloys": "Сплавы",
         "circuits": "Микросхемы", "medical": "Медикаменты", "power_cells": "Энергоячейки",
         "scrap": "Металлолом", "machinery": "Станки"}


class Port(NamedTuple):
    system: str
    name: str
    kind: str
    parent: str
    profile: str
    original: str
    id: int
    row: int


def read_catalog():
    wb = load_workbook(CATALOG, read_only=True, data_only=True)
    by_label = {label: key for key, label in SPECIALTIES.items()}
    systems = {r[0]: (r[9], *r[16:19]) for r in wb["Системы"].iter_rows(min_row=7, values_only=True) if r[9]}
    rows = {r[15]: r for r in wb["Объекты DOS"].iter_rows(min_row=7, values_only=True)
            if r[13] in (32, 33, 34, 35)}
    ports = []
    for r in wb["Порты"].iter_rows(min_row=7, values_only=True):
        if not r[10]:
            continue
        system, name, kind, parent = r[:4]
        obj = rows[r[11]]
        check((obj[0], obj[3], obj[2]) == (system, name, r[10]), f"Bad DOS mapping for {r[11]}")
        ports.append(Port(system, name, kind, parent, by_label[r[9]], r[10], r[11], obj[1]))
    deposits = {system: Counter() for system in systems}
    for r in wb["Цели кампании"].iter_rows(min_row=7, values_only=True):
        if r[0] in systems and r[8]:
            deposits[r[0]][r[8]] += 1
    wb.close()
    counts = Counter(p.system for p in ports)
    check(len(systems) == 73 and counts == {s: data[0] for s, data in systems.items()}, "System counts")
    check(len(ports) == len({p.id for p in ports}) == len(rows) == 330, "Port counts")
    check(all(p.parent and p.name and p.original for p in ports), "Incomplete port address")
    order = {system: i for i, system in enumerate(systems)}
    ports.sort(key=lambda port: (order[port.system], port.row))
    return systems, ports, deposits


def validate(data):
    check(data["version"] == VERSION and data["schema"] == 90, "Unexpected report version")
    check(not data["errors"] and data["restore_exact"] and data["next_step_exact"], "Survey failed")
    check(data["coverage"]["ports"] == 330 and data["coverage"]["systems"] == 73, "Partial survey")
    check(set(PROFILES) == set(RECIPES) == set(TARGETS) == set(SPECIALTIES), "Profile mismatch")
    check(set(NAMES) == set(NORMAL) == set(GOODS), "Goods mismatch")
    check(data["step_seconds"] == 300 and data["elapsed_seconds"] == data["rounds"] * 300, "Clock")
    series = data["timeline"]
    check([r["round"] for r in series] == list(range(data["rounds"] + 1)), "Incomplete timeline")
    for field, expected in data["totals"].items():
        check(sum(item[field] for item in series) == expected, f"Inconsistent {field}")
    for item in series:
        check(set(item["warehouse"]) == set(GOODS) and set(item["in_transit"]) <= set(GOODS), "Unknown stock")
    check(sum(len(rr) for rr in RECIPES.values()) == 12, "Unexpected recipe count")


def n(value):
    return f"{value:,}".replace(",", " ")


class Guide:
    def __init__(self, book, data):
        self.book, self.data = book, data
        self.systems, self.ports, self.deposits = read_catalog()
        self.labels = {s: FIRST + i for i, s in enumerate(self.systems)}
        self.starts, self.address = {}, {}
        for i, port in enumerate(self.ports, FIRST):
            self.starts.setdefault(port.system, i)
            self.address[port.id] = i
        self.recipes = {}
        index = FIRST
        for key in PROFILES:
            self.recipes[key] = index
            index += len(RECIPES[key])
        self.styles = {}
        self.pages = {}
        self.titles = ["Пилоту", "Порты", "Системы", "Рецепты", "Спрос", "Пример", "Смены", "Запасы", "Рейс"]
        for title in self.titles:
            self.pages[title] = book.add_worksheet(title)

    def style(self, bg="white", fg=INK, size=11, bold=False, align="left", fmt=None, link=False):
        key = bg, fg, size, bold, align, fmt, link
        if key not in self.styles:
            options = {"font_name": "Calibri", "font_size": size, "font_color": fg, "bg_color": bg,
                       "bold": bold, "valign": "vcenter", "align": align, "text_wrap": True,
                       "indent": int(align == "left"), "underline": link}
            if fmt:
                options["num_format"] = fmt
            self.styles[key] = self.book.add_format(options)
        return self.styles[key]

    def band(self, ws, row, start, end, text, form, height=28):
        ws.set_row(row, height)
        if start == end:
            ws.write(row, start, text, form)
        else:
            ws.merge_range(row, start, row, end, text, form)

    def goto(self, ws, row, col, label, title, target=0, end=None, form=None):
        form = form or self.style(SKY, BLUE, 11, True, "center", link=True)
        if end is not None and end != col:
            ws.merge_range(row, col, row, end, "", form)
        ws.write_url(row, col, f"internal:'{title}'!A{target + 1}", form, str(label))

    def sheet(self, name, title, subtitle, note, widths, headers=None, fixed=1, color=BLUE):
        ws = self.pages[name]
        ws.hide_gridlines(2)
        ws.set_zoom(85)
        ws.set_landscape()
        ws.set_paper(9)
        long_run = self.data["rounds"] > 30
        ws.fit_to_pages(1, {"Порты": 0, "Системы": 0, "Запасы": 0 if long_run else 2,
                            "Смены": 0 if long_run else 1, "Дефицит": 0}.get(name, 1))
        ws.set_margins(.26, .26, .4, .45)
        ws.center_horizontally()
        ws.set_footer("&LELITE   /   " + VERSION + "     •     &A&R&P   /   &N")
        ws.set_tab_color(color)
        for i, width in enumerate(widths):
            ws.set_column(i, i, width)
        last = len(widths) - 1
        emblem = self.style(NAVY, "#87E7CF", 11, True)
        if name != "Пилоту":
            self.goto(ws, 0, 0, "К началу", "Пилоту", form=self.style(GREEN, "white", 10, True, "center", link=True))
        self.band(ws, 0, int(name != "Пилоту"), last, f"ELITE     /     {VERSION}       •       ЭКОНОМИКА ПОРТОВ", emblem, 24)
        self.band(ws, 1, 0, last, title, self.style(NAVY, "white", 19, True), 37)
        self.band(ws, 2, 0, last, subtitle, self.style(BG, SLATE, 11), 30)
        self.band(ws, 3, 0, last, note, self.style(SEA, GREEN, 11, True), 30)
        ws.set_row(4, 6)
        if headers:
            self.header(ws, HEAD, headers)
            ws.freeze_panes(FIRST, fixed)
            ws.repeat_rows(0, HEAD)
        return ws

    def header(self, ws, row, labels):
        ws.set_row(row, 38)
        for i, label in enumerate(labels):
            ws.write(row, i, label, self.style(SLATE, "white", 10, True, "center"))

    def line(self, ws, row, values, height=30, links=None, highlight=()):
        ws.set_row(row, height)
        bg = BG if row % 2 else "white"
        for col, value in enumerate(values):
            if links and col in links:
                self.goto(ws, row, col, value, *links[col], form=self.style(bg, BLUE, 11, True, link=True))
                continue
            numeric = isinstance(value, (int, float))
            fmt = self.style(SEA if col in highlight else bg, GREEN if col in highlight else INK,
                             11, col in highlight, "center" if numeric else "left",
                             NUM if numeric and abs(value) < 1000000 and ws.name != "Системы" else None)
            ws.write(row, col, value, fmt)

    def home(self):
        data = self.data
        end = data["timeline"][-1]
        ws = self.sheet("Пилоту", "Как найти груз и покупателя",
            "Откройте торговлю в порту. На вкладке «Снабжение» нажмите «Экономика», затем выберите товар в разделе «Закупки порта».",
            "330 портов DOS в 73 системах     •     6 специализаций     •     12 товаров     •     1 смена за 5 игровых минут",
            [18] * 8, color=GREEN)
        body, accent = self.style(BG, INK, 11), self.style(SLATE, "white", 11, True)
        self.band(ws, 5, 0, 7, "01     /     Сначала проверьте спрос", accent)
        tips = [
            ("Порты", "Отфильтруйте систему и специализацию. Имя системы ведёт к сектору, специализация открывает рецепты."),
            ("Системы", "Сравните состав портов. В системе с одним портом местные перевозчики не могут доставлять товар между станциями."),
            ("Рецепты", "Найдите сырьё и размер партии. Порт выбирает одну выгодную операцию за смену, если хватит денег, места и спроса."),
            ("Спрос", "Вычтите из цели запас и уже отправленные поставки. Например, при цели 32, запасе 20 и 5 единицах в пути порту нужны ещё 7."),
        ]
        for row, (sheet, label) in enumerate(tips, 6):
            self.goto(ws, row, 0, sheet, sheet, end=1)
            self.band(ws, row, 2, 7, label, body, 35)
        self.band(ws, 10, 0, 7, "02     /     Перед вылетом сравните цены в игре", accent)
        self.goto(ws, 11, 0, "Мой рейс", "Рейс", end=1)
        self.band(ws, 11, 2, 7, "Введите суммы покупки и продажи всей партии, затем расходы на путь. До прибытия перевозчик может закрыть часть спроса.", body, 37)
        self.band(ws, 12, 0, 7, "03     /     Что произошло в контрольном запуске", accent)
        for row, (sheet, label) in enumerate([
            ("Пример", "Откройте журнал Sol и сравните его с Lave. По названию порта можно перейти к его адресу."),
            ("Смены", f"За время проверки завершено {n(data['totals']['shipments'])} доставок. Смотрите отдельно добычу, выпуск и покупки жителей."),
            ("Запасы", f"На финише на складах всех портов осталось {n(end['warehouse']['ice'])} ед. льда и {n(end['warehouse']['hydrogen'])} ед. водорода. В пути грузы учитываются отдельно."),
        ], 13):
            self.goto(ws, row, 0, sheet, sheet, end=1)
            self.band(ws, row, 2, 7, label, body, 35)
        self.band(ws, 16, 0, 7, "Источники и границы расчёта", accent)
        self.band(ws, 17, 0, 7, "Адреса и исходные имена взяты из каталога Elite 0.151.0. Новые правила снабжения относятся к версии 0.152.0. Ещё 42 порта кампании работают по прежним правилам.", body, 35)
        self.band(ws, 18, 0, 7, "В проверке Godot на компьютере все регионы открыты одновременно. Работали часы рынка без полётов и сделок пилота. В вашем рейсе сверяйте цены и запасы на месте.", body, 35)
        self.band(ws, 19, 0, 7, "Ссылки рассчитаны на исходный порядок строк. Для поиска пользуйтесь фильтрами, перед переходом к скрытой строке снимите фильтр.", self.style(SEA, GREEN), 35)

    def directory(self):
        ws = self.sheet("Порты", "Где искать груз и куда его везти",
            "Имя системы открывает её сектор. По специализации можно перейти к рецептам. Если имена совпадают, сверяйте небесное тело и номер записи DOS.",
            "Возможный выпуск зависит от спроса и наличия сырья. «Для работы» показывает составляющие рецептов. Текущие заявки проверяйте в порту.",
            [20, 26, 22, 19, 32, 27, 24, 22, 15, 11, 16],
            ["Система", "Порт в игре", "Небесное тело", "Тип", "Специализация",
             "Возможный выпуск", "Для работы", "Имя DOS", "Сектор X / Y", "№ DOS", "ID порта"], fixed=2)
        for i, port in enumerate(self.ports, FIRST):
            profile = port.profile
            outputs = [NAMES[r["good"]] for r in RECIPES[profile]
                       if not r.get("extract") or self.deposits[port.system][NAMES[r["good"]]]]
            inputs = dict.fromkeys(NAMES[g] for r in RECIPES[profile] for g in r["inputs"])
            _, x, y, _ = self.systems[port.system]
            self.line(ws, i, [port.system, port.name, port.parent, port.kind, SPECIALTIES[profile],
                              ", ".join(outputs), ", ".join(inputs), port.original, f"{x} / {y}", port.row, port.id],
                      height=48, links={0: ("Системы", self.labels[port.system]), 4: ("Рецепты", self.recipes[profile])},
                      highlight=(5,))
        ws.autofilter(HEAD, 0, FIRST + len(self.ports) - 1, 10)
        ws = self.sheet("Системы", "Состав портов и месторождения",
            "Нажмите имя системы для перехода к портам. Координаты и номер записи внутри сектора взяты из каталога. Три правых столбца показывают количество тел с ресурсом.",
            "Числа под названиями специализаций показывают количество портов. Доступность месторождения зависит от его запаса и занятости в вашем рейсе.",
            [22, 11, 11, 12, 12, 12, 12, 13, 14, 12, 15, 12, 17, 12, 12, 14],
            ["Система", "Сектор X", "Сектор Y", "№ записи", "Всего\nпортов", "Орбита", "Площадки",
             *PROFILES.values(), "Руда", "Лёд", "Кристаллы"])
        for name, (total, x, y, index) in self.systems.items():
            first = self.starts[name]
            ports = self.ports[first - FIRST:first - FIRST + total]
            counts = Counter(p.profile for p in ports)
            orbital = sum(port.kind == "Орбитальный порт" for port in ports)
            self.line(ws, self.labels[name], [name, x, y, index, total, orbital, total - orbital,
                      *(counts[p] for p in PROFILES), *(self.deposits[name][k] for k in ("Руда", "Лёд", "Кристаллы"))],
                      links={0: ("Порты", first)}, highlight=(4,))
        ws.autofilter(HEAD, 0, FIRST + len(self.systems) - 1, 15)
        ws.conditional_format(FIRST, 7, FIRST + len(self.systems) - 1, 12,
                              {"type": "cell", "criteria": ">", "value": 0,
                               "format": self.book.add_format({"bg_color": SKY, "font_color": BLUE})})

    def shortages(self):
        path = Path(__file__).with_name("gaps-apk.json")
        if self.data["rounds"] != 288:
            return
        gaps = json.loads(path.read_text(encoding="utf-8"))
        regions = {item["name"].split(" / ")[0]: item for item in gaps["by_system"].values()}
        check(set(regions) == set(self.systems), "Shortage regions")
        check(sum(item["missing"] for item in regions.values()) == self.data["totals"]["unmet"], "Shortage volume")
        self.pages["Дефицит"] = self.book.add_worksheet("Дефицит")
        ws = self.sheet("Дефицит", "Суточный спрос по системам",
            "Результаты одного опыта без торговли пилота. Системы отсортированы по доле неудовлетворённого спроса. Нажмите имя, чтобы открыть порты.",
            "Три последних столбца показывают количество портов с нулевым остатком на конец суток. Это отдельный момент наблюдения.",
            [26, 10, 15, 15, 14, 14, 18, 14, 14, 14],
            ["Система", "Порты", "Куплено, ед.", "Не хватило, ед.", "Доля нехватки", "Доставок", "Первый сбой, мин", "Водород", "Лёд", "Рационы"], color=GREEN)
        def share(name):
            item = regions[name]
            return item["missing"] / (item["missing"] + item["met"])
        for row, name in enumerate(sorted(regions, key=share, reverse=True), FIRST):
            item = regions[name]
            first = item["first_shortage_minute"]
            self.line(ws, row, [name, item["ports"], item["met"], item["missing"], share(name),
                      item["shipments"], first if first >= 0 else "—",
                      *(item["empty"].get(good, 0) for good in ("hydrogen", "ice", "rations"))],
                      links={0: ("Порты", self.starts[name])})
            ws.write_number(row, 4, share(name), self.style(SEA, GREEN, 11, True, "center", "0.0%"))
        ws.autofilter(HEAD, 0, FIRST + len(regions) - 1, 9)
        self.goto(self.pages["Пилоту"], 20, 0, "Дефицит", "Дефицит", end=1)
        self.band(self.pages["Пилоту"], 20, 2, 7, "Сравните доли нехватки, время первого дефицита и остатки в 73 системах.",
                  self.style(BG, INK, 11), 35)

    def production(self):
        ws = self.sheet("Рецепты", "Что нужно для одной партии",
            "Нажмите товар, чтобы сравнить целевой запас в разных портах. Указаны расходы самого предприятия за партию. Стоимость сырья оно учитывает отдельно при выборе плана.",
            f"Добыча может быть меньше нормы. Предприятие оставляет в залежи минимум {RESERVE} ед. и пропускает занятые участки. Завод выпускает полную партию.",
            [28, 17, 20, 14, 30, 17, 18, 15],
            ["Специализация", "Операция", "Продукт", "Выход,\nед.", "Расход сырья", "Расходы,\nкр. за партию",
             "Цель по\nпродукту, ед.", "Портов\nпрофиля"], color=GREEN)
        counts = Counter(p.profile for p in self.ports)
        row = FIRST
        for profile in PROFILES:
            for recipe in RECIPES[profile]:
                output = recipe["good"]
                ingredients = " + ".join(f"{NAMES[k]} ×{v}" for k, v in recipe["inputs"].items())
                self.line(ws, row, [SPECIALTIES[profile], "Добыча" if recipe.get("extract") else "Выпуск",
                          NAMES[output], recipe["quantity"], ingredients, recipe["cost"], TARGETS[profile][output],
                          counts[profile]], 39, links={2: ("Спрос", FIRST + GOODS.index(output))}, highlight=(3,))
                row += 1
        ws.autofilter(HEAD, 0, row - 1, 7)
        self.band(ws, row + 1, 0, 7, "Почему производство может простаивать", self.style(SLATE, "white", bold=True))
        self.band(ws, row + 2, 0, 7, "За смену порт выбирает одну операцию с положительной расчётной прибылью. Проверяет спрос, свободное место с учётом поставок, деньги и доступное сырьё.", self.style(BG), 39)
        self.band(ws, row + 3, 0, 7, "Рационы нужны для добычи. Лёд позволяет получить зерно, из него делают рационы. Лёд нужен и для водорода, поэтому у одного сырья есть несколько покупателей.", self.style(SEA, GREEN), 39)
        ws = self.sheet("Спрос", "Какой запас порт стремится держать",
            "Шесть столбцов в центре показывают целевые запасы по специализациям, в единицах товара. Яркие ячейки отмечают максимум по строке.",
            "Потребность в поставке равна цели за вычетом наличия и товара в пути. Нулевое или отрицательное значение означает, что запас уже покрыт.",
            [20, 18, 19, 13, 13, 12, 15, 13, 16, 29],
            ["Товар", "Кто выпускает", "Сырьё для", *PROFILES.values(), "Спрос жителей\nза 12 смен"],
            color=GREEN)
        # One staggered household purchase per shift, plus specialist demand.
        code = (SCRIPTS / "supply_network.gd").read_text(encoding="utf-8")
        basket = json.loads(re.search(r"var demand := (\[.*?\])", code, re.S)[1])
        check(len(basket) == 12, "Unexpected household cycle")
        for i, good in enumerate(GOODS, FIRST):
            makers = [PROFILES[p] for p in PROFILES if any(r["good"] == good for r in RECIPES[p])]
            users = [PROFILES[p] for p in PROFILES if any(good in r["inputs"] for r in RECIPES[p])]
            usage = {"ore": "3 на производстве техники", "crystal": "2 в научном порту"}.get(good)
            usage = usage or (f"{basket.count(good)} в каждом порту" if good in basket else "—")
            levels = [TARGETS[p][good] for p in PROFILES]
            self.line(ws, i, [NAMES[good], ", ".join(makers) or "Износ станков", ", ".join(users) or "—",
                      *levels, usage], 40, highlight=[k + 3 for k, v in enumerate(levels) if v == max(levels)])
        row = FIRST + len(GOODS)
        self.band(ws, row + 1, 0, 9, "«Техника» означает производство оборудования. «Наука» объединяет исследования и медицину. «Снабжение» включает перевалку.", self.style(BG), 34)
        self.band(ws, row + 2, 0, 9, "Спрос жителей показан в единицах на порт. При нехватке товара или денег покупка срывается. После покупки станка на склад может поступить единица металлолома.", self.style(SEA, GREEN), 36)

    def examples(self):
        data = self.data
        totals = data["totals"]
        ws = self.sheet("Пример", "Две системы за один и тот же срок",
            f"Все 330 портов работали одновременно в течение {data['rounds']} смен ({int(data['elapsed_seconds'] // 60)} игровых минут). Сравните Sol и Lave с итогом по 73 системам.",
            "Прибыль в журнале получили местные перевозчики. Для расчёта собственного дохода используйте фактические суммы сделок на листе «Рейс».",
            [20, 17, 15, 17, 17, 17, 17, 18],
            ["Регион", "Портов", "Добыто,\nед.", "Выпущено,\nед.", "Потреблено,\nед.", "Не хватило,\nед.", "Доставок", "Прибыль,\nкр."],
            color=GOLD)
        for i, system in enumerate(("Sol", "Lave", "Все системы"), FIRST):
            values = data["examples"][system] if system in data["examples"] else totals
            self.line(ws, i, [system, values.get("ports", 330), *(values[k] for k in (
                "mined", "made", "consumed", "unmet", "shipments", "profit"))], 32,
                links={0: ("Порты", self.starts[system])} if system in self.starts else {0: ("Смены", 0)}, highlight=(6,))
        self.band(ws, 10, 0, 7, "Последние завершённые поставки в Sol     /     свежие сверху", self.style(SLATE, "white", bold=True))
        form = self.style(BG, SLATE, 11, True, "center")
        for a, b, text in [(0, 1, "Откуда"), (2, 3, "Куда"), (4, 5, "Товар"), (6, 6, "Единиц"), (7, 7, "Прибыль, кр.")]:
            self.band(ws, 11, a, b, text, form)
        history = data["examples"]["Sol"]["history"]
        places = {p.name: self.address[p.id] for p in self.ports if p.system == "Sol"}
        for row, label in enumerate(history, 12):
            match = re.fullmatch(r"(.+?) → (.+?) · (.+?) ×(\d+) · \+(\d+) кр\.", label)
            check(match, f"Unknown journal entry {label!r}")
            start, end, good, quantity, profit = match.groups()
            self.goto(ws, row, 0, start, "Порты", places[start], end=1)
            self.goto(ws, row, 2, end, "Порты", places[end], end=3)
            self.band(ws, row, 4, 5, good, self.style(BG), 31)
            ws.write_number(row, 6, int(quantity), self.style(BG, align="center"))
            ws.write_number(row, 7, int(profit), self.style(SEA, GREEN, bold=True, align="center"))
        row = 13 + len(history)
        self.band(ws, row, 0, 7, "Как читать результат", self.style(SLATE, "white", bold=True))
        sol, lave = data["examples"]["Sol"], data["examples"]["Lave"]
        self.band(ws, row + 1, 0, 7, f"В Sol {sol['ports']} портов. Число рейсов в пути на конец проверки — {sol['routes']}. Эти грузы уже отправлены, а прибыль учитывается только после разгрузки.", self.style(BG), 36)
        self.band(ws, row + 2, 0, 7, f"У Lave один порт. Жители купили {lave['consumed']} ед. товара. Местных рейсов между портами здесь нет. Это оставляет возможность привезти недостающее из другой системы.", self.style(BG), 36)
        self.band(ws, row + 3, 0, 7, "Смена начинается с разгрузки. Затем жители покупают товары, предприятия выбирают выпуск, перевозчики отправляют новые партии. Деньги покупателя остаются в резерве до доставки.", self.style(SEA, GREEN), 36)

    def series(self):
        data = self.data
        coverage, series = data["coverage"], data["timeline"]
        ws = self.sheet("Смены", "Итоги каждой смены",
            "В строке 0 показано начало наблюдения. Добыча, выпуск, потребление, дефицит и прибыль относятся к одной смене. Склад и транзит показывают остаток на конец смены.",
            f"За весь период использовано {coverage['deposits_used']} месторождений. Поставки завершились в {coverage['systems_with_shipments']} системах. Денежные балансы проверены {n(coverage['regional_balances_checked'])} раз.",
            [13, 13, 15, 15, 15, 15, 15, 17, 17, 15],
            ["Смена", "Минут\nот старта", "Добыто,\nед.", "Выпущено,\nед.", "Куплено\nжителями, ед.", "Не хватило,\nед.", "Доставок",
             "Прибыль,\nкр.", "На складах,\nед.", "В пути,\nед."], color=GOLD)
        for i, item in enumerate(series, FIRST):
            self.line(ws, i, [item["round"], item["round"] * 5, *(item[field] for field in
                      ("mined", "made", "consumed", "unmet", "shipments", "profit")),
                      sum(item["warehouse"].values()), sum(item["in_transit"].values())], 23, highlight=(6,))
        last = FIRST + len(series) - 1
        for col, color in [(2, "#84DBC8"), (3, "#9DC8EF"), (5, "#FFCA93")]:
            ws.conditional_format(FIRST, col, last, col, {"type": "data_bar", "bar_color": color})
        self.band(ws, last + 2, 0, 9,
                  f"Сохранение заняло {n(data['save_bytes'])} байт. Состояние после загрузки и результат следующей смены полностью совпали с непрерывным расчётом.",
                  self.style(SEA, GREEN), 32)
        ws = self.sheet("Запасы", "Как менялись остатки на складах",
            "График показывает три товара по всем портам. Ниже приведены значения по каждому товару в единицах. Грузы в пути учтены в отдельной таблице.",
            "Строка 0 показывает начальные запасы. В последующих строках приведены остатки после всех операций соответствующей смены.",
            [14] + [14] * len(GOODS), color=GOLD)
        ws.freeze_panes(0, 1)
        title_row = 22
        for key, label in [("warehouse", "На складах"), ("in_transit", "В пути")]:
            self.band(ws, title_row, 0, len(GOODS), label, self.style(SLATE, "white", bold=True))
            self.header(ws, title_row + 1, ["Смена", *(NAMES[g] for g in GOODS)])
            for i, item in enumerate(series, title_row + 2):
                self.line(ws, i, [item["round"], *(item[key].get(g, 0) for g in GOODS)], 23, highlight=(0,))
            title_row += len(series) + 3
        chart = self.book.add_chart({"type": "line"})
        for good, color in [("ice", GREEN), ("hydrogen", BLUE), ("rations", "#B95E15")]:
            col = 1 + GOODS.index(good)
            chart.add_series({"name": NAMES[good], "categories": ["Запасы", 24, 0, 24 + data["rounds"], 0],
                              "values": ["Запасы", 24, col, 24 + data["rounds"], col],
                              "line": {"color": color, "width": 2.5}})
        chart.set_title({"name": "Запасы льда, водорода и рационов"})
        chart.set_x_axis({"name": "Смена", "interval_unit": max(1, data["rounds"] // 12)})
        chart.set_y_axis({"name": "Единиц на складах", "num_format": "#,##0"})
        chart.set_legend({"position": "bottom"})
        chart.set_size({"width": 930, "height": 320})
        chart.set_chartarea({"border": {"none": True}})
        ws.insert_chart(5, 0, chart)

    def calculator(self):
        ws = self.sheet("Рейс", "Сколько останется после продажи",
            "Занесите в голубые поля суммы за всю партию из меню торговли. В расходах учтите заправку и услуги. Если их не было, введите ноль.",
            "Цены меняются с размером сделки. Итог за партию даёт более точную оценку, чем первая цена за единицу.",
            [24, 23, 21, 12, 16, 16, 15, 16, 16],
            ["Откуда", "Куда", "Товар", "Кол-во,\nед.", "Покупка,\nкр.", "Продажа,\nкр.", "Расходы,\nкр.", "Итог,\nкр.", "На единицу,\nкр."], color=GREEN)
        for row in range(FIRST, FIRST + 12):
            ws.set_row(row, 35)
            for col in range(7):
                ws.write_blank(row, col, None, self.style(SKY if row % 2 == 0 else "#EAF5FF", BLUE,
                              align="left" if col < 3 else "center", fmt=NUM if col >= 3 else None))
            k = row + 1
            ws.write_formula(row, 7, f'=IF(AND(COUNT(D{k}:G{k})=4,D{k}>0),F{k}-E{k}-G{k},"")',
                             self.style(SEA, GREEN, bold=True, align="center", fmt=NUM), "")
            ws.write_formula(row, 8, f'=IF(ISNUMBER(H{k}),H{k}/D{k},"")',
                             self.style(BG, INK, align="center", fmt='#,##0.00;[Red](#,##0.00);0'), "")
        ws.data_validation("C7:C18", {"validate": "list", "source": [NAMES[g] for g in GOODS]})
        for span, minimum in [("D7:D18", 1), ("E7:G18", 0)]:
            ws.data_validation(span, {"validate": "integer", "criteria": ">=", "value": minimum,
                                      "error_title": "Проверьте значение", "error_message": f"Введите целое число от {minimum}."})
        self.band(ws, 19, 0, 6, "Итого по заполненным рейсам, кр.", self.style(SLATE, "white", bold=True))
        ws.write_formula("H20", "=SUM(H7:H18)", self.style(SEA, GREEN, 12, True, "center", NUM), 0)
        self.band(ws, 21, 0, 8, "Записи хранятся только в этой книге. Сохраните свою копию. Суммы в скобках показывают убыток.", self.style(BG), 32)

    def write(self):
        self.home()
        self.directory()
        self.production()
        self.examples()
        self.series()
        self.calculator()
        self.shortages()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    data = json.loads(args.report.read_text(encoding="utf-8"))
    validate(data)
    check(args.output.suffix.lower() == ".xlsx" and args.output.resolve() != CATALOG, "Choose a new XLSX file")
    with xlsxwriter.Workbook(args.output, {"strings_to_formulas": False, "strings_to_urls": False}) as book:
        book.set_properties({"title": f"Elite {VERSION} · Экономика портов", "author": "Elite",
                             "comments": "Каталог 0.151.0, production_plan.gd, supply_network.gd, industry_survey.gd"})
        Guide(book, data).write()
    print(f"{args.output} · 330 портов · 73 системы · проверено смен — {data['rounds']}")


if __name__ == "__main__":
    main()
