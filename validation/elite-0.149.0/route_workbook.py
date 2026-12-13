"""Usage: python3 route_workbook.py route.csv route.xlsx (requires XlsxWriter)."""
from pathlib import Path
import csv
import hashlib
import json
import sys
import xlsxwriter

source, output = map(Path, sys.argv[1:])
control = json.loads(Path(__file__).with_name('route.json').read_text())
assert hashlib.sha256(source.read_bytes()).hexdigest() == control['sha256_csv']
with source.open(encoding='utf-8') as stream:
    rows = list(csv.reader(stream))[1:]
assert len(rows) == control['jumps']
book = xlsxwriter.Workbook(output)
book.set_properties({'title': 'Elite 0.149.0  •  Гелион — Сердцевина', 'author': 'Elite'})
start = book.add_worksheet('Навигация')
route = book.add_worksheet('Маршрут')
navy, blue, teal, mist, gray = '#0A1D30', '#12395A', '#0E716D', '#E9F5F4', '#40536B'
def style(bg, color='white', size=11, bold=False, **args):
    return book.add_format(dict(font_name='Calibri', font_size=size, font_color=color, bold=bold,
                                bg_color=bg, valign='vcenter', indent=1) | args)
tag = style(teal, size=11, bold=True)
title = style(navy, size=19, bold=True)
head = style(blue, size=11, bold=True, text_wrap=True)
body = style('#F4F7FA', gray, 12, text_wrap=True)
marker = style(mist, teal, 12, True)
metric = style('#F4F7FA', blue, 16, True)
detail = style('#F4F7FA', gray, 11)
jump = style(teal, size=12, bold=True, underline=True)
for page in (start, route):
    page.hide_gridlines(2)
    page.set_tab_color(teal if page == route else blue)
    page.set_landscape()
    page.fit_to_pages(1,0)
    page.set_footer('&LElite   /   0.149.0&R&P   /   &N')
    page.set_margins(.35,.35,.4,.4)
start.set_column('A:A',23)
start.set_column('B:B',33)
start.set_column('C:C',29)
start.set_column('D:D',22)
def line(row, height, text, fmt=body):
    start.set_row(row, height)
    start.merge_range(row, 0, row, 3, text, fmt)
line(0,25,'ELITE    /    0.149.0      •      АТЛАС КАМПАНИИ',tag)
line(1,42,'Гелион  →  Сердцевина',title)
line(2,44,'Путевой лист для новой сетки. Первая строка ведёт к звезде в домашнем секторе. Затем каждый прыжок пересекает одну границу сектора. Маршрут можно пройти вручную по мере разведки.')
for col, label in enumerate(['Прыжки', 'Длина пути, св. лет', 'Пиковый расход', 'Ёмкость бака']):
    start.write(4,col,label,head)
start.set_row(4,25)
start.set_row(5,32)
for col, value in enumerate([control['jumps'],round(control['total_light_years'],2),control['peak_fare'],control['capacity']]):
    start.write(5,col,value,metric)
line(7,28,'Как пользоваться',tag)
line(8,46,'1. Откройте «Галактика → Радиоскан». В режиме «Именные» найдите текущую цель по игровому имени. Если её ещё нет, подлетите по предыдущим точкам и повторите сканирование.')
line(9,43,'2. Сверьте номер сектора и имя в кампании. Две системы могут иметь одно имя DOS. У некоторых дополнительных точек исторического имени нет.')
line(10,48,'3. Проверьте запас перед каждым прыжком. В таблице приведён расчёт при полном баке стартового корабля. Груз и двигатель меняют расход. Дозаправка и время в пути зависят от вашего рейса.')
line(12,27,'Перейти к участку маршрута',tag)
for j, n in enumerate((1, 501, 1001, 1501, 2001, 2501, 3001, len(rows)),13):
    row=rows[n-1]
    start.set_row(j,23)
    start.write_url(j,0,"internal:'Маршрут'!A"+str(n+4),jump,'Прыжок '+str(n))
    start.write(j,1,row[4],marker)
    start.write(j,2,'Сектор '+row[1]+' / '+row[2],detail)
    start.write(j,3,row[5] or '—',detail)
line(22,43,'В Godot на ресурсах подписанного APK проверены все переходы, дальность сканера и наличие каждой цели в списке кандидатов. Полёт с посадками и заправками по всему маршруту не моделировался.')
start.print_area('A1:D23')
start.fit_to_pages(1,1)
names=['Прыжок','X','Y','Имя в кампании','Запись DOS','Систем','Св. лет','Топливо','ID кампании']
for j, width in enumerate((13,11,11,32,25,13,14,14,18)):
    route.set_column(j,j,width)
route.set_row(0,30)
route.merge_range('A1:G1','ГЕЛИОН   /   ПУТЕВЫЕ ТОЧКИ ДО ЯДРА',tag)
route.merge_range('H1:I1','',jump)
route.write_url('H1',"internal:'Навигация'!A1",jump,'К памятке')
route.merge_range('A2:I2','X и Y — координаты сектора в игре. Расход указан для стартового корабля при полном баке.',body)
route.set_row(1,29)
route.set_row(3,30)
route.write_row(3,0,names,head)
route.freeze_panes(4,1)
route.repeat_rows(0,3)
route.autofilter(3,0,len(rows)+3,8)
route.set_default_row(18)
colors=('#FFFFFF','#F1F6F9',mist)
formats=[[style(c, teal if col in (0,3) else navy, 11, col in (0,3), num_format='0.00' if col==6 else 'General') for col in range(9)] for c in colors]
for i,r in enumerate(rows,4):
    level=2 if (i-4)%500==0 or i==len(rows)+3 else i%2
    values=[int(r[0]),int(r[1]),int(r[2]),r[4],r[5] or '—',int(r[6]),float(r[7]),int(r[8]),int(r[3])]
    for col,val in enumerate(values):
        route.write(i,col,val,formats[level][col])
route.conditional_format(4,5,len(rows)+3,5,{'type':'data_bar','bar_color':'#78C1BF',
                       'min_type':'num','min_value':0,'max_type':'num','max_value':62})
book.close()
