"""Rebuild the Russian daily survey from the two published APK reports.

python3 validation/elite-0.153.0/economy_book.py CURRENT.json OUTPUT.xlsx
Requires XlsxWriter and openpyxl. Override the previous report with --previous.
"""
import argparse
from collections import Counter
import json
from pathlib import Path
from zipfile import ZipFile

from openpyxl import load_workbook
import xlsxwriter

HERE = Path(__file__).resolve().parent
OLD = HERE.parent / 'elite-0.152.0' / 'industry-day-apk.json'
GOODS = {'ore': 'Руда', 'ice': 'Лёд', 'crystal': 'Кристаллы', 'grain': 'Зерно',
         'rations': 'Рационы', 'hydrogen': 'Водород', 'alloys': 'Сплавы',
         'circuits': 'Микросхемы', 'medical': 'Медикаменты', 'power_cells': 'Энергоячейки',
         'scrap': 'Металлолом', 'machinery': 'Станки'}
# Matching DOS terminals from scripts/pirate_ports.gd.
SYSTEMS = {'1764890562': 'Wolf 359', '1764890600': 'Tau Ceti',
           '1764891285': 'Altair', '1764891364': 'Orrere',
           '1764891308': 'Riedquat', '1764891316': 'Orerve'}
NAVY, INK, SLATE = '#112942', '#173652', '#385673'
JADE, BLUE, RUST = '#007466', '#1665A2', '#A44B2A'
SNOW, MINT, ICE, WARM = '#F1F6FA', '#D6F2E9', '#DDECFB', '#FBE6D7'


def require(valid, label):
    if not valid:
        raise ValueError(label)


def read(path, version):
    d = json.loads(path.read_text(encoding='utf-8'))
    require(d['version'] == version and not d['errors'], 'Wrong or failed survey')
    require(d['rounds'] == 288 and d['step_seconds'] == 300 and d['elapsed_seconds'] == 86400, 'Duration')
    require(d['next_step_exact'] and d['restore_exact'], 'Restore failed')
    require(d['coverage']['systems'] == 73 and d['coverage']['ports'] == 330, 'Scope')
    require([r['round'] for r in d['timeline']] == list(range(289)), 'Missing shift')
    for key, value in d['totals'].items():
        require(sum(r[key] for r in d['timeline']) == value, 'Invalid daily total ' + key)
    return d


def verify(old, new):
    require(old['timeline'][0]['warehouse'] == new['timeline'][0]['warehouse'], 'Starting stock')
    require(old['catalog'] == new['catalog'], 'Terminal coverage')
    f = new['interstellar']
    legs = [r['interstellar'] for r in new['timeline']]
    current = recovered = ships = 0
    for i, t in enumerate(legs):
        current += t['departures'] - t['delivered'] - t['lost'] - t['robbed']
        recovered += t['stolen_units']
        ships += t['lost'] - t['returned']
        require(current == t['in_flight'] and recovered == t['loot'] and ships == t['replacements'], f'Shift {i}')
        require(t['available_capital'] + t['invested'] == f['initial_capital'], 'Carrier capital')
        require(t['net_regional_transfers'] + t['escrow'] == t['invested'], 'Escrow')
    for key, total in [('departures', 'departures'), ('delivered', 'delivered'), ('robbed', 'robbed'),
                       ('lost', 'lost'), ('returned', 'ships_returned'), ('delivered_units', 'units_delivered'),
                       ('stolen_units', 'loot_units')]:
        require(sum(t[key] for t in legs) == f[total], 'Fleet total ' + total)
    require(f['in_flight'] == current and f['cargo_in_transit'] == legs[-1]['cargo'], 'Pending shipments')
    require(f['units_dispatched'] == sum(f['units_dispatched_by_good'].values()) ==
            f['units_delivered'] + f['loot_units'] + f['units_lost'] + sum(f['cargo_in_transit'].values()), 'Cargo')
    loot = Counter()
    for port, info in f['loot_by_port'].items():
        require(port in SYSTEMS and info['goods'].keys() <= GOODS.keys(), 'Unknown dealer')
        loot.update(info['goods'])
    require(sum(loot.values()) == f['loot_units'] and f['units_dispatched_by_good'].keys() <= GOODS.keys(), 'Loot')
    return loot


class Book:
    def __init__(self, wb):
        self.wb = wb
        self.styles = {}
        self.body = {'font_name': 'Calibri', 'font_size': 11, 'font_color': INK,
                     'valign': 'vcenter', 'indent': 1}

    def fmt(self, **kw):
        key = tuple(sorted(kw.items()))
        if key not in self.styles:
            self.styles[key] = self.wb.add_format({**self.body, **kw})
        return self.styles[key]

    def band(self, row, text, bg=SLATE, fg='white', size=11, height=23, bold=True):
        self.ws.merge_range(row, 0, row, self.n-1, text,
                            self.fmt(bg_color=bg, font_color=fg, font_size=size, bold=bold, text_wrap=True))
        self.ws.set_row(row, height)

    def note(self, row, text, height=30):
        self.band(row, text, SNOW, SLATE, 10, height, False)

    def page(self, name, widths, title, caption, color, index):
        self.ws = self.wb.add_worksheet(name)
        w = self.ws
        self.n = len(widths)
        w.hide_gridlines(2)
        w.set_tab_color(color)
        w.set_zoom(90 if index < 4 else 75)
        w.set_default_row(20)
        w.set_paper(9)
        if index == 4:
            w.set_landscape()
        else:
            w.set_portrait()
        w.center_horizontally()
        w.fit_to_pages(1, 0 if index == 4 else 1)
        w.set_margins(.28, .28, .48, .48)
        w.set_footer('&LElite   /   0.153.0&C' + name + '&R&P   /   &N')
        for col, width in enumerate(widths):
            w.set_column(col, col, width)
        self.band(0, f'ELITE     /     0.153.0      •      ЭКОНОМИКА      /      0{index}', color, 'white', 10, 21)
        self.band(1, title, NAVY, 'white', 18, 35)
        self.note(2, caption, 33)
        w.set_row(3, 7)
        w.freeze_panes(5, 2 if index == 4 else 1)
        w.repeat_rows(0, 4)
        return w

    def head(self, row, titles):
        require(len(titles) == self.n, 'Column count')
        for c, name in enumerate(titles):
            self.ws.write(row, c, name, self.fmt(bold=True, bg_color=SLATE, font_color='white',
                                                align='center', text_wrap=True, indent=0, font_size=10))
        self.ws.set_row(row, 36)

    def line(self, row, values, emphasis=False, formats=None, colored=None, formulas=None):
        require(len(values) == self.n, 'Row width')
        for c, value in enumerate(values):
            bg, fg = (MINT, JADE) if emphasis else (SNOW if row % 2 == 0 else 'white', INK)
            bg, fg = (colored or {}).get(c, (bg, fg))
            number = (formats or {}).get(c, '#,##0')
            fmt = self.fmt(bg_color=bg, font_color=fg, bold=emphasis or c == 0,
                           align='left' if isinstance(value, str) else 'right', num_format=number)
            if formulas and c in formulas:
                self.ws.write_formula(row, c, formulas[c], fmt, value)
            else:
                self.ws.write(row, c, value, fmt)


def comparison(b, old, new):
    w = b.page('Сравнение', [34, 17, 17, 16, 16], 'Снабжение за игровые сутки',
               'В обеих версиях одновременно активны 330 портов в 73 системах. За 288 смен по пять минут пилот не торговал.', JADE, 1)
    b.head(4, ['Показатель', '0.152.0', '0.153.0', 'Разница', 'Изменение, %'])
    rows = [('Недопоставка, ед.', 'unmet'), ('Потребление, ед.', 'consumed'),
            ('Добыча, ед.', 'mined'), ('Производство, ед.', 'made'),
            ('Местные доставки, рейсы', 'shipments'), ('Местная прибыль, кр.', 'profit')]
    data = [(label, old['totals'][k], new['totals'][k]) for label, k in rows]
    data += [(f'Недопоставка в {name}, ед.', old['examples'][name]['unmet'], new['examples'][name]['unmet'])
             for name in ['Sol', 'Lave']]
    for r, (label, a, z) in enumerate(data, 5):
        tone = (WARM, RUST) if label.startswith('Недопоставка') and z > a else (MINT, JADE)
        formulas = {3: f'=C{r+1}-B{r+1}', 4: f'=D{r+1}/B{r+1}'}
        if r == 5:
            formulas.update({1: "=SUM('Смены'!C6:C293)", 2: "=SUM('Смены'!D6:D293)"})
        b.line(r, [label, a, z, z-a, (z-a)/a], r == 5,
               {3: '+#,##0;-#,##0;0', 4: '+0.0%;-0.0%;0.0%'}, {4: tone}, formulas)
    b.note(13, 'Спрос удовлетворён лучше в целом. В Sol нехватка выросла, а в Lave сократилась. Местные перевозчики работают внутри одной системы.', 35)
    chart = b.wb.add_chart({'type': 'scatter', 'subtype': 'straight'})
    for col, version, color in [(4, '0.152.0', BLUE), (5, '0.153.0', JADE)]:
        chart.add_series({'name': version, 'categories': ['Смены', 5, 0, 292, 0],
                          'values': ['Смены', 5, col, 292, col], 'line': {'color': color, 'width': 2.5}})
    chart.show_hidden_data()
    chart.set_title({'name': 'Недопоставка с начала суток, ед.', 'name_font': {'size': 13, 'color': INK}})
    chart.set_x_axis({'name': 'Номер смены', 'min': 0, 'max': 288, 'major_unit': 24, 'major_gridlines': {'visible': False}})
    chart.set_y_axis({'num_format': '#,##0', 'min': 0, 'major_gridlines': {'visible': True, 'line': {'color': '#E3EBF3'}}})
    chart.set_legend({'position': 'bottom'})
    chart.set_chartarea({'border': {'none': True}})
    chart.set_size({'width': 680, 'height': 260})
    w.insert_chart('A16', chart, {'x_offset': 25})
    b.band(26, 'Как читать результаты', BLUE)
    b.note(27, 'На листе «Партии» показаны только межзвёздные перевозки. «Скупщики» показывает награбленное и потери. «Смены» содержит ход расчёта.', 33)
    b.note(28, 'Источники — industry-day-apk.json версий 0.152.0 и 0.153.0. Рынок рассчитан в Godot на ресурсах APK без полётов и событий кампании.', 32)
    b.note(29, 'В обеих версиях сохранение загрузилось точно. Следующая смена совпала с непрерывным расчётом. Нагрузка на смартфон здесь не измерялась.', 32)


def cargo(b, new, loot):
    f = new['interstellar']
    w = b.page('Партии', [24, 15, 15, 15, 15, 16], 'Межзвёздные партии',
               f"За сутки {f['ships_used']} корабля обслужили {f['ports_used']} портов в {f['systems_used']} системах. Один рейс перевозит одну партию переменного объёма.", BLUE, 2)
    b.head(4, ['Итог', 'Партии', 'Доля партий', 'Груз, ед.', 'Доля груза', 'На партию, ед.'])
    states = [('Доставлено', f['delivered'], f['units_delivered']), ('Похищено', f['robbed'], f['loot_units']),
              ('Потеряно', f['lost'], f['units_lost']), ('Ещё в пути', f['in_flight'], sum(f['cargo_in_transit'].values())),
              ('Всего отправлено', f['departures'], f['units_dispatched'])]
    for r, (label, n, u) in enumerate(states, 5):
        formulas = {2: f'=B{r+1}/$B$10', 4: f'=D{r+1}/$D$10', 5: f'=IFERROR(D{r+1}/B{r+1},0)'}
        if r == 9:
            formulas.update({1: '=SUM(B6:B9)', 3: '=SUM(D6:D9)'})
        b.line(r, [label, n, n/f['departures'], u, u/f['units_dispatched'], u/n if n else None], r == 9,
               {2: '0.00%', 4: '0.00%', 5: '0.00'}, formulas=formulas)
    b.note(10, 'В пути остаются грузы, которые ещё не дошли до получателя к концу суток. Похищенные партии попали к скупщикам. При гибели корабля груз утрачен.', 33)
    b.band(11, 'Состав отправок и остатки в портах', JADE)
    b.head(12, ['Товар', 'Отправлено, ед.', 'Похищено, ед.', 'В пути, ед.', 'На складах в начале, ед.', 'На складах в конце, ед.'])
    values = []
    for good, n in sorted(f['units_dispatched_by_good'].items(), key=lambda pair: -pair[1]):
        values.append([GOODS[good], n, loot[good], f['cargo_in_transit'].get(good, 0),
                       new['timeline'][0]['warehouse'][good], new['timeline'][-1]['warehouse'][good]])
    require(len(values) == 12, 'Commodity count')
    for r, row in enumerate(values, 13):
        b.line(r, row)
    b.line(25, ['Все товары'] + [sum(r[c] for r in values) for c in range(1, 6)], True,
           formulas={c: f'=SUM({letter}14:{letter}25)' for c, letter in enumerate('BCDEF', 1)})
    w.conditional_format('B14:B25', {'type': 'data_bar', 'bar_color': '#79C6BD', 'min_type': 'num', 'min_value': 0})
    b.note(26, 'Склады охватывают все 330 портов. На остатки также влияют производство, добыча, потребление и местные рейсы. В пути учтены только межзвёздные партии.', 35)
    b.band(27, 'Капитал перевозчика к концу суток, кр.', BLUE)
    b.head(28, ['Начальный капитал', 'Свободно', 'Вложено', 'В резерве', 'Переводы регионов', 'Минимум свободных'])
    b.line(29, [f[k] for k in ['initial_capital', 'available_capital', 'invested', 'escrow', 'net_regional_transfers', 'minimum_available_capital']], True)
    b.note(30, 'Свободные деньги и вложения в закупку и перевозку дают начальный капитал. Резерв покупателей с учётом чистых переводов регионов равен вложениям.', 34)


def dealers(b, new, loot):
    f = new['interstellar']
    ports = sorted(f['loot_by_port'].items(), key=lambda p: -sum(p[1]['goods'].values()))
    require(len(ports) == 4, 'Expected four active dealers')
    b.page('Скупщики', [21, 17, 17, 17, 17, 14], 'Куда попал похищенный груз',
           'Показаны только порты с добычей к концу суток. Пилот ничего не покупал у скупщиков, поэтому их запасы равны объёму похищенного груза.', RUST, 3)
    b.head(4, ['Товар, ед.'] + [v['port'] + '\n' + SYSTEMS[k] for k, v in ports] + ['Всего'])
    for row, (good, qty) in enumerate(loot.most_common(), 5):
        b.line(row, [GOODS[good]] + [v['goods'].get(good, 0) for k, v in ports] + [qty],
               colored={c: (WARM, RUST) for c, (_, v) in enumerate(ports, 1) if good in v['goods']},
               formulas={5: f'=SUM(B{row+1}:E{row+1})'})
    end = 5 + len(loot)
    b.line(end, ['Итого'] + [sum(v['goods'].values()) for k, v in ports] + [f['loot_units']], True,
           formulas={c: f'=SUM({letter}6:{letter}{end})' for c, letter in enumerate('BCDEF', 1)})
    b.band(end+2, 'Что происходило в пути по четырёхчасовым интервалам', RUST)
    b.head(end+3, ['Игровые часы', 'Доставлено партий', 'Ограблено партий', 'Потеряно кораблей', 'Похищено, ед.', 'Пришло замен'])
    fields = ['delivered', 'robbed', 'lost', 'stolen_units', 'returned']
    series = [r['interstellar'] for r in new['timeline'][1:]]
    for i in range(6):
        group = series[i*48:(i+1)*48]
        b.line(end+4+i, [f'{4*i:02d}–{4*i+4:02d} ч'] + [sum(t[k] for t in group) for k in fields])
    b.line(end+10, ['За сутки'] + [sum(t[k] for t in series) for k in fields], True)
    b.note(end+11, 'В строке интервала учтены события, завершившиеся в эти четыре часа. Партия могла отправиться раньше. Замена возвращает корабль в доступный флот.', 35)
    b.note(end+12, 'Смена длится пять минут. На листе «Смены» можно отфильтровать ограбления и гибель кораблей по отдельности.', 28)


def periods(b, old, new):
    w = b.page('Смены', [11, 12, 14, 14, 14, 14, 13, 16, 13, 12, 12, 12, 12, 13, 13, 14],
               'Ход рынка за 288 смен',
               'Время отсчитывается от старта. Недопоставка приведена в единицах товара. Рейсы и потери указаны за смену, грузы и партии в пути — на конец смены.', BLUE, 4)
    b.head(4, ['Смена', 'Время', 'Нехватка\n0.152.0', 'Нехватка\n0.153.0', 'С начала\n0.152.0', 'С начала\n0.153.0',
               'Местные\nдоставки', 'Межзвёздные\nотправки', 'Доставлено\nпартий', 'Ограблено\nпартий', 'Потери\nкораблей',
               'Пришло\nзамен', 'В пути,\nпартий', 'Доставлено,\nед.', 'Похищено,\nед.', 'В пути,\nед.'])
    w.set_row(4, 46)
    a = z = 0
    for x, y in zip(old['timeline'][1:], new['timeline'][1:]):
        a += x['unmet']
        z += y['unmet']
        n = y['round']
        t = y['interstellar']
        values = [n, n/288, x['unmet'], y['unmet'], a, z, y['shipments'], t['departures'], t['delivered'],
                  t['robbed'], t['lost'], t['returned'], t['in_flight'], t['delivered_units'], t['stolen_units'], sum(t['cargo'].values())]
        b.line(n+4, values, n % 12 == 0, {1: '[h]:mm'},
               {c: (WARM, RUST) for c in (9, 10) if values[c]},
               formulas={4: f'=SUM(C$6:C{n+5})', 5: f'=SUM(D$6:D{n+5})'})
    w.autofilter(4, 0, 292, 15)
    w.set_h_pagebreaks(list(range(29, 293, 24)))


def audit(output, old, new):
    with ZipFile(output) as package:
        require(package.testzip() is None, 'Invalid workbook')
    wb = load_workbook(output, data_only=True)
    require(len(wb.worksheets) == 4 and len(wb['Сравнение']._charts) == 1, 'Sheet layout')
    require(not any(c.data_type == 'e' for ws in wb for row in ws for c in row), 'Spreadsheet errors')
    data = list(wb['Смены'].iter_rows(min_row=6, values_only=True))
    require(len(data) == 288 and data[-1][4:6] == (old['totals']['unmet'], new['totals']['unmet']), 'Cumulative shortage')
    f = new['interstellar']
    for col, key in [(7, 'departures'), (8, 'delivered'), (9, 'robbed'), (10, 'lost'), (13, 'units_delivered'), (14, 'loot_units')]:
        require(sum(row[col] for row in data) == f[key], 'Reopened sheet ' + key)
    require(wb['Партии']['B26'].value == f['units_dispatched'] and wb['Партии']['C26'].value == f['loot_units'], 'Products')
    require(next(row[5] for row in wb['Скупщики'].values if row[0] == 'Итого') == f['loot_units'], 'Dealers')
    wb.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('current', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--previous', type=Path, default=OLD)
    args = parser.parse_args()
    old, new = read(args.previous, '0.152.0'), read(args.current, '0.153.0')
    loot = verify(old, new)
    with xlsxwriter.Workbook(args.output) as workbook:
        workbook.set_properties({'title': 'Elite 0.153.0 • Снабжение за сутки', 'author': 'Elite'})
        b = Book(workbook)
        comparison(b, old, new)
        cargo(b, new, loot)
        dealers(b, new, loot)
        periods(b, old, new)
    audit(args.output, old, new)
    print(f'Checked 4 sheets, 288 shifts and both APK reports in {args.output}')


if __name__ == '__main__':
    main()
