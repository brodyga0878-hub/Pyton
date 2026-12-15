"""Build the 0.155.0 pilot's workbook from the actual diplomacy_survey.gd report.
Usage: python3 diplomacy_book.py diplomacy-day-apk.json Elite-0.155.0-diplomacy.xlsx
Requires XlsxWriter and openpyxl.
"""
import argparse
import json
from pathlib import Path
from zipfile import ZipFile

import xlsxwriter
from openpyxl import load_workbook

NAVY, INK, SLATE = '#112942', '#173652', '#385673'
JADE, BLUE, RUST = '#007466', '#1665A2', '#A44B2A'
SNOW, MINT, ICE, WARM = '#F1F6FA', '#D6F2E9', '#DDECFB', '#FBE6D7'
RUNS = ['control', 'talks', 'escort']
LABELS = ['Контроль', 'Переговоры', 'С охраной']
DELTA = '+#,##0;-#,##0;0'
TIME = '[h]:mm'
DAY = 288
N = DAY + 1
RESULTS = ('delivered', 'robbed', 'lost')


def require(valid, label):
    if not valid:
        raise ValueError(label)


def validate(d):
    require(d['schema'] == 93 and d['version'] == '0.155.0' and d['errors'] == [], 'Build or simulation error')
    require(d['rounds'] == DAY and d['step_seconds'] == 300 and d['duration'] == 86400, 'Hours or cadence')
    require(d['flight']['deliveries'] == 12 and d['flight']['paid'] == 864, 'Common delivery')
    require(d['partner'] == 1 and len(d['factions']) == 2, 'Partner')
    c = d['comparison']
    windows = [n for n in range(1, N) if d['escort']['timeline'][n-1][1]['guarded'] > 0]
    require(len(windows) == c['guarded_shifts'] == d['guard_shifts'] * len(d['escort']['contracts']), 'Guard terms')
    require(c['zip_json_pairs'] == 18 and c['continued_shifts_checked'] == 3 * DAY, 'Restored games')
    require(d['control']['talk_cost'] == 0 < d['talks']['talk_cost'] == d['escort']['talk_cost'], 'Negotiation price')
    for scenario in RUNS:
        case = d[scenario]
        timeline = case['timeline']
        totals = c['outcomes'][scenario]
        require(len(timeline) == N and case['final'] == timeline[-1], 'Complete timeline')
        require([r['shift'] for r in case['checkpoints']] == [0, 7, 24, 72, 144, DAY] and
                case['continued_shifts'] == DAY, 'Checkpoint times')
        require(case['guard_cost'] == len(case['contracts']) * d['guard_price'], 'Guard cost')
        require(totals['input_cost'] == case['guard_cost'] + case['talk_cost'] and
                totals['pilot_credits'] == d['flight']['credits'] - totals['input_cost'] == case['credits'], 'Pilot balance')
        for field in ('sent', 'wars', 'fenced', 'cargo', *RESULTS):
            require(totals[field] == sum(row[field] for row in case['final']), 'Bad total ' + field)
        for field in RESULTS:
            require(c['during_guard'][scenario][field] == sum(
                timeline[n][1][field] - timeline[n-1][1][field] for n in windows), 'Guard windows')
        for side in range(2):
            looted = {}
            for n, rows in enumerate(timeline):
                row = rows[side]
                require(-100 <= row['score'] <= 100, 'Reputation')
                completed = sum(row[field] for field in RESULTS)
                load = d['shipment_units']
                require((row['sent'] - completed) * load == row['cargo'] in (0, load), 'In-flight goods')
                require(row['fenced'] == row['robbed'] * load, 'Fenced quantities')
                if n and row['robbed'] != timeline[n-1][side]['robbed']:
                    good = d['factions'][side]['goods'][(completed-1) % 2]
                    looted[good] = looted.get(good, 0) + load
                if n:
                    require(all(row[k] >= timeline[n-1][side][k] for k in (*RESULTS, 'wars', 'sent')), 'Counter regression')
            require(looted == case['loot'][side], 'Fence stock by product')
    for phase, action in d['interventions'].items():
        require(phase == d['control']['timeline'][action['shift']][1]['phase'] and
                action['new_phase'] == 'Перемирие' and action['cost'] > 0, 'Crisis mediation')


class Book:
    def __init__(self, wb):
        self.wb = wb
        self.styles = {}

    def fmt(self, **kw):
        key = tuple(sorted(kw.items()))
        if key not in self.styles:
            self.styles[key] = self.wb.add_format({
                'font_name': 'Calibri', 'font_size': 11, 'font_color': INK, 'valign': 'vcenter', 'indent': 1, **kw})
        return self.styles[key]

    def band(self, row, text, bg=SLATE, fg='white', size=11, height=23, bold=True):
        self.ws.merge_range(row, 0, row, self.n-1, text,
                            self.fmt(bg_color=bg, font_color=fg, font_size=size, bold=bold, text_wrap=True))
        self.ws.set_row(row, height)

    def note(self, row, text, height=32):
        self.band(row, text, SNOW, SLATE, 10, height, False)

    def page(self, name, widths, title, caption, color, index):
        self.ws = self.wb.add_worksheet(name)
        w = self.ws
        self.n = len(widths)
        w.hide_gridlines(2)
        w.set_tab_color(color)
        w.set_zoom(90 if index < 3 else 80)
        w.set_default_row(20)
        w.set_paper(9)
        if index >= 3:
            w.set_landscape()
        w.center_horizontally()
        w.fit_to_pages(1, 0 if index >= 3 else 1)
        w.set_margins(.28, .28, .48, .48)
        w.set_footer('&LElite   /   0.155.0&C' + name + '&R&P   /   &N')
        for col, width in enumerate(widths):
            w.set_column(col, col, width)
        self.band(0, f'ELITE     /     0.155.0      •      ДИПЛОМАТИЯ      /      0{index}', color, 'white', 10, 21)
        self.band(1, title, NAVY, 'white', 18, 35)
        self.note(2, caption, 37)
        w.set_row(3, 7)
        w.freeze_panes(5, 2 if index >= 3 else 1)
        w.repeat_rows(0, 4)
        return w

    def head(self, row, titles):
        require(len(titles) == self.n, 'Column count')
        for c, name in enumerate(titles):
            self.ws.write(row, c, name, self.fmt(bold=True, bg_color=SLATE, font_color='white', align='center',
                                                text_wrap=True, indent=0, font_size=10))
        self.ws.set_row(row, 35)

    def line(self, row, values, emphasis=False, formats=None, colored=None, formulas=None):
        require(len(values) == self.n, 'Row width')
        for c, value in enumerate(values):
            bg, fg = (MINT, JADE) if emphasis else (SNOW if row % 2 == 0 else 'white', INK)
            bg, fg = (colored or {}).get(c, (bg, fg))
            number = (formats or {}).get(c, '#,##0')
            fmt = self.fmt(bg_color=bg, font_color=fg, bold=emphasis or c == 0,
                           align='left' if isinstance(value, str) else 'right', num_format=number, font_size=10)
            if formulas and c in formulas:
                self.ws.write_formula(row, c, formulas[c], fmt, value)
            else:
                self.ws.write(row, c, value, fmt)


def overview(b, d):
    result = d['comparison']
    outcomes = result['outcomes']
    f = d['flight']
    w = b.page('Итоги', [31,16,17,17,15,15], 'Сутки торговли с таргоидами',
               f"Во всех трёх рейсах пилот сдал {f['deliveries']} кристаллов в Miackce и получил {f['paid']} кр. "
               f"Во втором он провёл переговоры с Лигой за кристалл с рынка, в третьем дополнительно нанял охрану.", JADE, 1)
    b.head(4, ['Оба маршрута', *LABELS, 'Разница\nC − B', 'Разница\nD − C'])
    metrics = [('Войн за сутки', 'wars'), ('Отправлено рейсов', 'sent'), ('Успешных доставок', 'delivered'),
               ('Ограблений', 'robbed'), ('Погибло кораблей', 'lost'), ('Груз в пути, ед.', 'cargo'),
               ('У скупщиков, ед.', 'fenced'), ('Расходы пилота, кр.', 'input_cost'), ('У пилота осталось, кр.', 'pilot_credits')]
    for r, (label, field) in enumerate(metrics, 5):
        x, y, z = [outcomes[key][field] for key in RUNS]
        b.line(r, [label, x, y, z, y-x, z-y], field in ('wars', 'delivered'), {4: DELTA, 5: DELTA},
               formulas={4: f'=C{r+1}-B{r+1}', 5: f'=D{r+1}-C{r+1}'})
    b.note(14, 'В столбце E переговоры сравниваются с контролем. В столбце F показано, что изменилось после найма охраны. В итог входят все 24 часа, в том числе время после окончания контрактов.', 35)
    chart = b.wb.add_chart({'type': 'scatter', 'subtype': 'straight'})
    for i, (color, weight, dash) in enumerate([(RUST, 2.6, 'solid'), (BLUE, 2.3, 'long_dash'), (JADE, 1.8, 'solid')]):
        start = 5 + N * (2*i+1)
        chart.add_series({'name': LABELS[i], 'categories': ['Смены', start, 1, start+DAY, 1],
                          'values': ['Смены', start, 4, start+DAY, 4],
                          'line': {'color': color, 'width': weight, 'dash_type': dash}})
    chart.set_title({'name': 'Отношения Лиги с таргоидами', 'name_font': {'size': 13, 'color': INK}})
    chart.set_x_axis({'num_format': TIME, 'min': 0, 'max': 1, 'major_unit': 1/6, 'label_position': 'low',
                      'major_gridlines': {'visible': False}})
    chart.set_y_axis({'name': 'Баллы', 'min': -100, 'max': 100, 'major_unit': 25,
                      'major_gridlines': {'visible': True, 'line': {'color': '#E3EBF3'}}})
    chart.set_legend({'position': 'bottom'})
    chart.set_chartarea({'border': {'none': True}})
    chart.show_hidden_data()
    chart.set_size({'width': 725, 'height': 247})
    w.insert_chart('A17', chart, {'x_offset': 14})
    b.note(26, 'Шкала времени показывает часы после стыковки. При совпадении оценок линии на графике накладываются друг на друга. Все исходные значения доступны на листе «Смены».')
    b.band(27, 'Сопровождение на линии Лиги', BLUE)
    guard = result['during_guard']
    a, z = guard['talks'], guard['escort']
    b.note(28, f"За {result['guarded_shifts']} смен с охраной у Лиги доставлено партий — {z['delivered']}, ограблено транспортов — {z['robbed']}, потеряно кораблей — {z['lost']}. "
               f"За те же смены при одних переговорах — {a['delivered']}, {a['robbed']} и {a['lost']} соответственно.", 34)
    b.note(29, f"Кристалл стоил {d['talks']['talk_cost']} кр. Дополнительно потрачено {d['escort']['guard_cost']} кр. за охрану. "
               "После происшествий меняется расписание новых рейсов, поэтому итоги за сутки зависят и от событий после окончания охраны.", 36)
    b.note(30, f"Сверено пар JSON и ZIP — {result['zip_json_pairs']}, смен после загрузки — {result['continued_shifts_checked']}. "
               "Сравнение выполнено в настольном Godot с игровым временем. Данные описывают три конкретных рейса.", 33)


def details(b, d):
    b.page('Фракции', [20, 15, 15, 17, 15, 15, 15], 'Рейсы, грузы и споры за орбиты',
           'Каждая отправка везёт три единицы товара. Украденные партии поступают на склад скупщика. '
           'При гибели транспорта игра списывает груз. В колонке «В пути» учтены рейсы, ожидающие разгрузки.', BLUE, 2)
    for i, faction in enumerate(d['factions']):
        start = 4 + 8*i
        b.band(start, f"{faction['name']}     /     {faction['origin']}  ↔  {faction['hive']}", BLUE if i == 0 else JADE)
        b.head(start+1, ['Сценарий', 'Отправки', 'Доставки', 'Ограбления', 'Гибель\nкораблей', 'В пути, ед.', 'Оценка\nв конце'])
        for j, key in enumerate(RUNS):
            row = d[key]['final'][i]
            b.line(start+2+j, [LABELS[j], *[row[k] for k in ['sent', *RESULTS, 'cargo', 'score']]], j == 2)
        first = []
        for j, key in enumerate(RUNS):
            n = next((k for k, point in enumerate(d[key]['timeline']) if point[i]['sent']), None)
            first.append(f"{LABELS[j].lower()} — {n*5} мин" if n is not None else f"{LABELS[j].lower()} — нет рейсов")
        b.note(start+5, 'До первого рейса после стыковки    /    ' + '  ·  '.join(first), 30)
        b.note(start+6, f"На пути в Miackce перевозят {faction['goods_names'][0].lower()}, на обратном пути — "
                        f"{faction['goods_names'][1].lower()}. Скупщик находится в системе {faction['system']} на станции {faction['port']}.", 32)
    b.band(20, 'Что оказалось у скупщиков, ед.', RUST)
    names = [name for faction in d['factions'] for name in faction['goods_names']]
    b.head(21, ['Сценарий', *names, 'Складов', 'Всего'])
    for j,key in enumerate(RUNS):
        amounts = [d[key]['loot'][i].get(good, 0) for i, faction in enumerate(d['factions']) for good in faction['goods']]
        r = 22+j
        b.line(r, [LABELS[j], *amounts, sum(bool(g) for g in d[key]['loot']), sum(amounts)],
               formulas={6:f'=SUM(B{r+1}:E{r+1})'})
    b.band(26, 'Отдельные проверки посредничества в разгар кризиса', SLATE)
    b.head(27, ['Состояние', 'Часы после\nстыковки', 'Кристалл, кр.', 'Оценка до', 'Оценка после', 'Решение', 'До рейса,\nсмен'])
    for j, action in enumerate(sorted(d['interventions'].values(), key=lambda a:a['shift'])):
        b.line(28+j, [action['phase'], action['shift']/DAY, action['cost'], action['before'], action['after'],
                      action['new_phase'], action['dispatch_after'] if action['dispatch_after'] >= 0 else 'Более 24'],
               formats={1:TIME})
    b.note(30, 'Для каждой проверки мы загрузили отдельную копию контрольного рейса и купили один кристалл для переговоров. '
               'Показано число смен до следующей отправки. Эти действия исключены из итогов трёх основных рейсов.', 38)


def events(b, d):
    w = b.page('События', [14, 14, 20, 26, 24, 26, 14, 23], 'Споры, охрана и потери',
               'Время от стыковки до первого замера события. При ограблении показан получатель груза. При гибели корабля указано количество уничтоженного товара. '
               'Обычные отправки и прибытия доступны на листе «Смены».', RUST, 3)
    b.head(4, ['Смена', 'Время', 'Сценарий', 'Фракция', 'Событие', 'Товар', 'Единиц', 'Итог'])
    r = 5
    for step in range(N):
        for j,key in enumerate(RUNS):
            timeline = d[key]['timeline']
            for i,faction in enumerate(d['factions']):
                curr = timeline[step][i]
                prev = timeline[step-1][i] if step else curr
                head = [step, step/DAY, LABELS[j], faction['name']]
                lines = []
                if curr['phase'] != prev['phase']:
                    lines.append([curr['phase'], '', None, f"Оценка {curr['score']:+d}"])
                if i == d['partner'] and step == 0 and d[key]['talk_cost'] > 0:
                    lines.append(['Переговоры пилота', 'Кристалл', 1, f"−{d[key]['talk_cost']} кр."])
                for field, event in [('robbed', 'Ограбление'), ('lost', 'Потеря корабля')]:
                    if curr[field] > prev[field]:
                        serial = sum(curr[k] for k in RESULTS)
                        good = faction['goods_names'][(serial-1) % 2]
                        lines.append([event, good, d['shipment_units'], faction['system'] if field == 'robbed' else 'Груз уничтожен'])
                if step in d[key]['contracts'] and i == d['partner']:
                    lines.append(['Найм охраны', '', None, f"−{d['guard_price']} кр."])
                for line in lines:
                    tone = (WARM,RUST) if line[0] in ('Война', 'Блокада', 'Ограбление', 'Потеря корабля') else (MINT,JADE)
                    b.line(r, head + line, formats={1:TIME}, colored={4:tone})
                    r += 1
    w.autofilter(4, 0, r-1, 7)


def timeline(b, d):
    w = b.page('Смены', [11,12,19,25,11,19,12,13,13,13,12,11,13,13,13], 'Пять минут между замерами',
               'Время отсчитывается от стыковки. Показаны накопленные итоги по каждому маршруту. «Охрана» — число оставшихся смен по контракту на момент замера. '
               'Через фильтры можно выбрать сценарий и фракцию.', JADE, 4)
    b.head(4, ['Смена', 'Время', 'Сценарий', 'Фракция', 'Баллы', 'Отношения', 'Отправки', 'Доставки',
               'Кражи', 'Гибель', 'В пути, ед.', 'Войны', 'Блокады', 'Охрана', 'У скупщика, ед.'])
    r = 5
    for j,key in enumerate(RUNS):
        for i, faction in enumerate(d['factions']):
            for step, pair in enumerate(d[key]['timeline']):
                point = pair[i]
                tone = {5:(WARM,RUST)} if point['phase'] in ('Война', 'Блокада') else {}
                if point['guarded']:
                    tone[13] = (ICE,BLUE)
                numbers = [point[k] for k in ('score', 'phase', 'sent', *RESULTS, 'cargo', 'wars', 'wins', 'guarded', 'fenced')]
                b.line(r, [step,step/DAY,LABELS[j],faction['name'],*numbers], step%12 == 0, {1:TIME}, tone)
                r += 1
    w.autofilter(4,0,r-1,14)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('report', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    d = json.loads(args.report.read_text(encoding='utf-8'))
    validate(d)
    with xlsxwriter.Workbook(args.output) as workbook:
        workbook.set_properties({'title':'Elite • Торговля и дипломатия таргоидов', 'author':'Elite'})
        b = Book(workbook)
        overview(b, d)
        details(b, d)
        events(b, d)
        timeline(b, d)
    with ZipFile(args.output) as archive:
        require(archive.testzip() is None, 'XLSX checksum')
    wb = load_workbook(args.output, data_only=True)
    require(len(wb.worksheets) == 4 and len(wb['Итоги']._charts[0].series) == 3, 'Three series and four sheets')
    require(not any(c.data_type == 'e' for w in wb for row in w for c in row), 'Spreadsheet error')
    require(wb['Смены'].max_row == 5 + N*6 and wb['Смены'].cell(5+N*6,1).value == DAY, 'Complete data')
    for i, key in enumerate(RUNS):
        totals = d['comparison']['outcomes'][key]
        require(wb['Итоги'].cell(8,i+2).value == totals['delivered'], 'Deliveries')
        require(wb['Фракции'].cell(23+i,7).value == totals['fenced'], 'Fence balance')
    wb.close()
    print('Compared 3 pilots, 2 partners, 289 observations per route and the actual stolen goods.')


if __name__ == '__main__':
    main()
