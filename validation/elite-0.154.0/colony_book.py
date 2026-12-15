"""Generate a Russian workbook from a colony_survey.gd report with XlsxWriter.

python3 validation/elite-0.154.0/colony_book.py colony-day-apk.json Elite-0.154.0-colonies.xlsx
Requires openpyxl for the final workbook checks.
"""
import argparse
import json
from pathlib import Path
from zipfile import ZipFile

from openpyxl import load_workbook
import xlsxwriter

NAVY, INK, SLATE = '#112942', '#173652', '#385673'
JADE, BLUE, RUST = '#007466', '#1665A2', '#A44B2A'
SNOW, MINT, ICE, WARM = '#F1F6FA', '#D6F2E9', '#DDECFB', '#FBE6D7'
RUNS = ['autonomous', 'assisted']
LABELS = ['Без поставки', 'С поставкой']
GOODS = {'ore': 'Руда', 'ice': 'Лёд', 'crystal': 'Кристаллы', 'alloys': 'Сплавы'}
MILESTONES = ['outpost', 'shipyard', 'city']
CHANGE = '+#,##0;-#,##0;0'


def require(valid, label):
    if not valid:
        raise ValueError(label)


def validate(d):
    require(d['schema'] == 92 and d['version'] == '0.154.0' and d['errors'] == [], 'Version or run failure')
    require(d['rounds'] == 288 and d['step_seconds'] == 300 and d['duration'] == 86400, 'One-day survey')
    require(d['comparison']['home_control_matches'] == 289 and d['comparison']['zip_json_pairs'] == 10, 'Replay checks')
    require(d['flight']['reserve_before'] - d['flight']['reserve_after'] == d['assisted']['deliveries'] ==
            d['flight']['crystals'] and d['autonomous']['deliveries'] == 0, 'Pilot crystals')
    for scenario in RUNS:
        case = d[scenario]
        final = case['final']
        require(len(case['colonies']) == 6 and len(case['timeline']) == 289, 'Six colonies and complete chronology')
        require([r['shift'] for r in case['checkpoints']] == [3, 24, 72, 144, 288] and
                case['continued_shifts'] == 285 and case['timeline'][-1] == final, 'Checkpoints')
        for n, point in enumerate(case['timeline']):
            require(n == point['shift'] and point['population'] == sum(point['residents']), 'Population')
            require(point['fleet'] == 3 + sum(point['levels']), 'Fleet')
        for i, colony in enumerate(case['colonies']):
            for rank, field in enumerate(MILESTONES, 1):
                observed = next(r['shift'] for r in case['timeline'] if r['levels'][i] == rank)
                require(observed == colony[field], 'Construction timestamp')
        for row in case['deposits']:
            require(row['initial'] - row['drawn'] == row['remaining'] >= 24, 'Real reserves')
        for resource, draws in final['mined'].items():
            require(draws == sum(row['drawn'] for row in case['deposits'] if row['resource'] == resource), 'Resource extraction')
        require(d['autonomous']['final']['budget'] - case['paid'] == final['budget'], 'Faction credits')
    require([r['port'] for r in d['autonomous']['colonies']] == [r['port'] for r in d['assisted']['colonies']], 'Addresses')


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
        w.set_zoom(90 if index < 4 else 80)
        w.set_default_row(20)
        w.set_paper(9)
        if index == 4:
            w.set_landscape()
        else:
            w.set_portrait()
        w.center_horizontally()
        w.fit_to_pages(1, 0 if index == 4 else 1)
        w.set_margins(.28, .28, .48, .48)
        w.set_footer('&LElite   /   0.154.0&C' + name + '&R&P   /   &N')
        for col, width in enumerate(widths):
            w.set_column(col, col, width)
        self.band(0, f'ELITE     /     0.154.0      •      ТАРГОИДЫ      /      0{index}', color, 'white', 10, 21)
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
        self.ws.set_row(row, 43)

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


def hhmm(shift):
    return f'{shift // 12}:{(shift % 12) * 5:02d}'


def overview(b, d):
    a, z = [d[s] for s in RUNS]
    base, aid = [d['comparison']['results'][s] for s in RUNS]
    minutes = (base['all_cities'] - aid['all_cities']) * 5
    flight = d['flight']
    w = b.page('Сутки', [34, 17, 17, 16, 16],
               f"Шесть городов на {minutes} минут раньше",
               f"Пилот добыл {flight['crystals']} кристаллов на спутнике {flight['moon']} и вошёл в док Miackce. В одном рейсе груз остался в трюме, в другом его приняли строители.", JADE, 1)
    b.head(4, ['Показатель', *LABELS, 'Разница', 'Единица'])
    rows = [('Города во всех системах', base['all_cities']*5, aid['all_cities']*5, 'мин'),
            ('Все города заполнены', base['full_population']*5, aid['full_population']*5, 'мин'),
            ('Население через 6 ч', a['timeline'][72]['population'], z['timeline'][72]['population'], 'жители'),
            ('Население через 24 ч', base['population'], aid['population'], 'жители'),
            ('Флот через 24 ч', base['fleet'], aid['fleet'], 'корабли'),
            ('Выплачено пилоту', a['paid'], z['paid'], 'кр.'),
            ('Бюджет фракции', a['final']['budget'], z['final']['budget'], 'кр.'),
            ('Доверие', a['final']['trust'], z['final']['trust'], 'из 100'),
            ('Ремонт за единицу', a['repair_after'], z['repair_after'], 'кр.')]
    for r, (label, x, y, unit) in enumerate(rows, 5):
        b.line(r, [label, x, y, y-x, unit], r == 5, {3: CHANGE}, formulas={3: f'=C{r+1}-B{r+1}'})
    b.note(14, 'При доверии от 5 ремонт дешевеет, а на сборку верфи или города требуется на смену меньше. При нехватке материалов стройка может занять больше времени.', 35)
    chart = b.wb.add_chart({'type': 'scatter', 'subtype': 'straight'})
    chart.add_series({'name': 'Дополнительные жители', 'categories': ['Смены', 5, 0, 149, 0],
                      'values': ['Смены', 5, 4, 149, 4], 'line': {'color': JADE, 'width': 2.5}})
    chart.set_title({'name': 'Разница в населении за первые 12 часов', 'name_font': {'size': 13, 'color': INK}})
    chart.set_x_axis({'name': 'Смены с начала рейса', 'min': 0, 'max': 144, 'major_unit': 12, 'major_gridlines': {'visible': False}})
    chart.set_y_axis({'name': 'Жителей больше', 'min': 0, 'major_gridlines': {'visible': True, 'line': {'color': '#E3EBF3'}}})
    chart.set_legend({'none': True})
    chart.set_chartarea({'border': {'none': True}})
    chart.show_hidden_data()
    chart.set_size({'width': 665, 'height': 247})
    w.insert_chart('A17', chart, {'x_offset': 22})
    diff = [u['population'] - v['population'] for u, v in zip(z['timeline'], a['timeline'])]
    b.note(26, f'Наибольший разрыв составил {max(diff)} жителя. Впервые он наблюдался через {hhmm(diff.index(max(diff)))} после старта. К концу суток обе сети достигли общей вместимости.', 34)
    b.band(27, 'Проверка расчёта', BLUE)
    b.note(28, 'Пилот в домашнем доке дал те же результаты, что и рейс без поставки, во всех 289 точках. Разница рассчитана как результат с поставкой минус результат без неё.', 35)
    b.note(29, 'В каждом варианте проверены JSON и ZIP после смен 3, 24, 72, 144 и 288. Развитие после восстановления совпало с непрерывным расчётом за 570 смен в двух рейсах.', 35)
    b.note(30, 'Источник — данные двух рейсов на ресурсах APK Elite 0.154.0 в настольном Godot. Измеряется игровое время. Изменения запасов и населения не являются замером производительности телефона.', 38)


def stages(b, d):
    a, z = [d[s] for s in RUNS]
    rows = list(zip(a['colonies'], z['colonies']))
    b.page('Постройки', [17, 15, 15, 15, 15, 15, 15], 'Когда открывались станции',
           'Время от начала рейса в часах и минутах. В каждой паре слева показан рейс без поставки, справа — с поставкой. Названия систем взяты из игры.', BLUE, 2)
    b.head(4, ['Система', 'Форпост\nбез поставки', 'Форпост\nс поставкой', 'Верфь\nбез поставки', 'Верфь\nс поставкой', 'Город\nбез поставки', 'Город\nс поставкой'])
    for row, (x, y) in enumerate(rows, 5):
        values = [entry[k]/288 for k in MILESTONES for entry in (x, y)]
        b.line(row, [x['name'], *values], formats={c: '[h]:mm' for c in range(1,7)},
               colored={c: (MINT, JADE) for c in (2,4,6) if values[c-1] < values[c-2]})
    b.band(12, 'Сколько минут заняло развитие', JADE)
    b.head(13, ['Система', 'До верфи\nбез поставки', 'До верфи\nс поставкой', 'До города\nбез поставки', 'До города\nс поставкой', 'Выигрыш к верфи', 'Выигрыш к городу'])
    for row,(x,y) in enumerate(rows,14):
        values = [entry[k]*5 for k in ['outpost_to_shipyard','shipyard_to_city'] for entry in (x,y)]
        b.line(row, [x['name'], *values, (x['shipyard']-y['shipyard'])*5, (x['city']-y['city'])*5],
               colored={6: (MINT, JADE)})
    b.note(20, '«До верфи» отсчитывается от открытия форпоста, «До города» — от открытия верфи. Выигрыш учитывает все этапы с начала рейса.', 32)
    b.band(22, 'Население каждой системы, жителей', BLUE)
    b.head(23, ['Система', 'Через 2 ч\nбез поставки', 'Через 2 ч\nс поставкой', 'Через 6 ч\nбез поставки', 'Через 6 ч\nс поставкой', 'За сутки\nбез поставки', 'За сутки\nс поставкой'])
    for i, (x,y) in enumerate(rows):
        values = [entry['timeline'][n]['residents'][i] for n in (24,72,288) for entry in (a,z)]
        b.line(i+24, [x['name'], *values])
    b.line(30, ['Итого', *[entry['timeline'][n]['population'] for n in (24,72,288) for entry in (a,z)]],
           True, formulas={c:f'=SUM({letter}25:{letter}30)' for c,letter in enumerate('BCDEFG',1)})


def resources(b, d):
    a, z = [d[s] for s in RUNS]
    b.page('Ресурсы', [27, 16, 15, 15, 15, 15, 15], 'Добыча и расход материалов',
           'Все количества в единицах товара. Добыча фракции сверена с фактическим истощением месторождений. Пилот добывал кристаллы на отдельном спутнике.', RUST, 3)
    b.head(4, ['Месторождение', 'Ресурс', 'Запас на старте', 'Добыто\nбез поставки', 'Добыто\nс поставкой', 'Остаток\nбез поставки', 'Остаток\nс поставкой'])
    paired = [{p['id']:p for p in entry['deposits']} for entry in (a,z)]
    require(paired[0].keys() == paired[1].keys() and len(paired[0]) == 4, 'Source pairing')
    for i,key in enumerate(sorted(paired[0])):
        x,y = [sources[key] for sources in paired]
        b.line(i+5, [x['site'], GOODS[x['resource']], x['initial'], x['drawn'], y['drawn'], x['remaining'], y['remaining']])
    p = d['flight']
    b.line(9, [p['moon'], 'Кристаллы', p['reserve_before'], p['crystals'], p['crystals'], p['reserve_after'], p['reserve_after']], True)
    b.note(10, f"Последняя строка показывает добычу пилота. В Miackce станция получила {p['crystals']} кристаллов только во втором рейсе. Пилот получил {z['paid']} кр.", 32)
    for start, run, label in [(12,a,'Без поставки пилота'), (20,z,'С поставкой пилота')]:
        b.band(start, label, BLUE if run is a else JADE)
        b.head(start+1, ['Материал', 'Начало', 'Добыча', 'Поставка пилота', 'Выплавка', 'Расход', 'Остаток'])
        for i,(key,name) in enumerate(GOODS.items()):
            r = start+2+i
            source, out = run['final'], run['balance']
            initial = d['starting_stock'][key]
            mined = source['mined'].get(key,0)
            aid = run['deliveries'] if key == 'crystal' else 0
            made = out['alloys_produced'] if key == 'alloys' else 0
            used = out['ore_converted'] if key == 'ore' else out['construction'][key]
            require(initial+mined+aid+made-used == source['stock'][key], 'Material balance ' + key)
            b.line(r, [name, initial, mined, aid, made, used, source['stock'][key]], formulas={6:f'=SUM(B{r+1}:E{r+1})-F{r+1}'})
    b.note(26, 'Две единицы руды дают одну единицу сплава. В расход включены выплавка из руды, возведение станций и пополнение флота.', 33)
    b.note(27, 'У обеих сетей к концу суток одинаковое число построек. Остатки отличаются, поскольку меняется порядок добычи и потребность в сырье.', 33)


def chronology(b, d):
    a, z = [d[s]['timeline'] for s in RUNS]
    w = b.page('Смены', [11,12,15,15,15,13,13,13,13,13,13,13,13,13], 'Динамика за игровые сутки',
               'Каждая строка отражает состояние в конце пятиминутной смены. Смена 0 — старт. Станции и верфи считаются вместе с перешедшими на следующий уровень.', JADE, 4)
    headers = ['Смена', 'Время', 'Жители\nбез поставки', 'Жители\nс поставкой', 'Разница\nжителей']
    for label in ['Станции','Верфи','Города','Флот']:
        headers.extend([label+'\nбез поставки', label+'\nс поставкой'])
    b.head(4, headers+['Доверие\nс поставкой'])
    for i,(x,y) in enumerate(zip(a,z)):
        values = [sum(n >= level for n in entry['levels']) for level in range(1,4) for entry in (x,y)]
        diff = y['population']-x['population']
        b.line(i+5, [i,i/288,x['population'],y['population'],diff,*values,x['fleet'],y['fleet'],y['trust']],
               i%12 == 0, {1:'[h]:mm',4:CHANGE}, {4:(ICE,BLUE)} if diff else {}, {4:f'=D{i+6}-C{i+6}'})
    w.autofilter(4,0,293,13)
    w.set_h_pagebreaks(list(range(30,294,24)))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('report',type=Path)
    parser.add_argument('output',type=Path)
    args = parser.parse_args()
    d = json.loads(args.report.read_text(encoding='utf-8'))
    validate(d)
    with xlsxwriter.Workbook(args.output) as workbook:
        workbook.set_properties({'title':'Elite • Развитие таргоидских поселений', 'author':'Elite'})
        book = Book(workbook)
        overview(book,d)
        stages(book,d)
        resources(book,d)
        chronology(book,d)
    with ZipFile(args.output) as archive:
        require(archive.testzip() is None, 'XLSX checksum')
    wb = load_workbook(args.output, data_only=True)
    require(len(wb.worksheets)==4 and len(wb['Сутки']._charts)==1, 'Expected one chart and four sheets')
    require(not any(c.data_type=='e' for w in wb for row in w for c in row), 'Spreadsheet error')
    require(wb['Смены'].max_row==294 and wb['Смены']['A294'].value==288, 'Last shift')
    for i,case in enumerate(RUNS):
        require(wb['Постройки'].cell(31,6+i).value==d[case]['final']['population'], 'Final residents')
        for n,key in enumerate(GOODS):
            require(wb['Ресурсы'].cell(15+i*8+n,7).value==d[case]['final']['stock'][key], 'Resource balance')
    wb.close()
    print('Compared both flights across 289 samples, 6 systems, 4 deposits and the pilot mine.')


if __name__ == '__main__':
    main()
