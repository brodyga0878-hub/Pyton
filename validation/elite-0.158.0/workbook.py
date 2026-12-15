"""Generate and validate the Russian release checklist from this folder."""
from pathlib import Path
import re
import sys
import textwrap

import openpyxl
import xlsxwriter
from plan_data import BLOCKS, GAPS, REVIEW

ROOT = Path(__file__).resolve().parents[2]
AUDIT = ROOT / 'docs' / 'ELITE_AUDIT_0_147_RU.md'
out = Path(sys.argv[1])
rows = []
for line in AUDIT.read_text().splitlines():
    cols = list(map(str.strip, line.split('|')[1:-1]))
    if len(cols) == 6 and cols[4] in ('Цикл', 'Часть'):
        rows.append(cols)
assert len(rows) == 102 and len(set(x[0] for x in rows)) == 102
assert {x[0] for x in rows if x[4] == 'Часть'} == set(GAPS) | set(REVIEW)
assert len(BLOCKS) == 8 and all(len(b[2]) == 2 for b in BLOCKS) and len(GAPS) == 20
book = xlsxwriter.Workbook(out)
book.set_properties({'title': 'Elite 0.158.0 • план выпуска', 'author': 'Elite'})
navy, blue, teal, amber = '#102339', '#224A6F', '#00756B', '#96480D'
font = 'Calibri'
def style(**kwargs):
    return book.add_format({'font_name': font, 'valign':'vcenter', 'font_size':11, **kwargs})

title = style(font_color='#FFFFFF', bg_color=navy, bold=True, font_size=16, indent=1)
sub = style(font_color='#144562', bg_color='#DEF1F5', text_wrap=True, indent=1)
head = style(font_color='#FFFFFF', bg_color=blue, bold=True, indent=1, text_wrap=True)
text = [style(text_wrap=True, indent=1, font_color=navy, bg_color=c) for c in ('#F1F6FA', '#FFFFFF')]
accent = style(font_color=teal, bg_color='#DDF4EE', bold=True, text_wrap=True, align='center')
flag = style(font_color=amber, bg_color='#FFF0D5', bold=True, text_wrap=True, align='center')
plain = style(font_color=blue, bg_color='#E6EFF7', bold=True, text_wrap=True, align='center')
link = style(font_color='#186098', underline=True, align='center', text_wrap=True)
counter = style(font_color=navy, bg_color='#DDF4EE', bold=True, font_size=15, align='center')
pass_fmt = book.add_format({'bg_color':'#B3EACB', 'font_color':'#075A3D'})
todo_fmt = book.add_format({'bg_color':'#FCE3DD', 'font_color':'#9D2D1C'})
sheets = [book.add_worksheet(x) for x in ('Сводка', 'Приёмка', 'Сверка DOS', 'Архив 102')]

def setup(ws, widths, caption, note, labels, last):
    ws.hide_gridlines(2)
    ws.set_zoom(85)
    ws.set_landscape()
    ws.set_paper(9)
    ws.fit_to_pages(1,0)
    ws.set_margins(.26,.26,.4,.45)
    ws.set_footer('&LElite   /   0.158.0&R&P   /   &N')
    ws.set_tab_color([teal, blue, amber, '#808CA0'][sheets.index(ws)])
    ws.freeze_panes(3, 1)
    ws.repeat_rows(0, 2)
    for i, width in enumerate(widths):
        ws.set_column(i,i,width)
    ws.merge_range(0,0,0,len(widths)-1,caption,title)
    ws.merge_range(1,0,1,len(widths)-1,note,sub)
    ws.set_row(0,35)
    ws.set_row(1,38)
    ws.set_row(2,32)
    ws.write_row(2,0,labels,head)
    if last:
        ws.autofilter(2,0,last+2,len(widths)-1)


def write_row(ws, row, vals, widths, accents=None):
    wrapped = max(len(textwrap.wrap(str(v),max(4,int(.88*w)-3))) for w,v in zip(widths,vals))
    ws.set_row(row,max(47,16*wrapped+12))
    for j,item in enumerate(vals):
        ws.write(row,j,item,(accents or {}).get(j,text[row%2]))


ws = sheets[0]
widths = [10,33,76,15,16]
setup(ws, widths, 'ELITE     /     План выпуска     •     0.158.0     /     183',
      'Восемь блоков публичного выпуска. Нажмите номер блока, чтобы перейти к двум условиям приёмки. Меняйте статус на втором листе. Счётчики пересчитаются автоматически.',
      ['№','Блок','Что нужно сделать','Открыто','Принято'],0)
for i,(name,desc,_) in enumerate(BLOCKS):
    write_row(ws,3+i,['',name,desc,'',''],widths)
    first = i*2+4
    ws.write_url(3+i,0,f"internal:'Приёмка'!A{first}",link,f'{i+1:02}')
    ws.write_formula(3+i,3,f'=2-E{4+i}',flag,2)
    ws.write_formula(3+i,4,f'=COUNTIF(\'Приёмка\'!D{first}:D{first+1},"Принято")',accent,0)
ws.merge_range('A12:C12','Условия приёмки     /     У каждого пункта свой сценарий проверки',head)
ws.write_formula('D12','=SUM(D4:D11)',counter,16)
ws.write_formula('E12','=SUM(E4:E11)',counter,0)
ws.set_row(11,32)
for i,note in enumerate([
    'Отдельная цель — сходство с DOS. Из 24 прежних частичных позиций в четырёх снято основное ограничение, в 20 остаётся работа. Эти цифры не складываются с условиями выпуска.',
    'В архиве приведены исходные оценки 0.147.0 по 102 механикам. «Цикл» означает работающий игровой аналог. Повторный аудит остальных 78 строк в этой версии не проводился.',
    'Проверка на Samsung Galaxy S23 Ultra с Android 17 и One UI 9 ещё впереди. До удаления тестовой сборки сохраните каждый важный рейс в отдельный ZIP вне папки игры.'
]):
    ws.merge_range(13+i,0,13+i,4,note,sub if i != 1 else text[0])
    ws.set_row(13+i,34)

ws = sheets[1]
widths=[10,24,29,20,47,63,29]
setup(ws,widths,'01     /     Публичный выпуск     •     16 условий',
      'Поле «Статус» можно менять. В последнем столбце запишите модель, версию, дату, ссылку на результат или номер ошибки. «Принято» ставится после проверки соответствующего критерия.',
      ['Код','Блок','Сценарий','Статус','Что известно сейчас','Когда можно принять','Результат / ошибка'],16)
for i,(name,_,cases) in enumerate(BLOCKS):
    for j,(case,status,fact,criterion) in enumerate(cases):
        write_row(ws,3+i*2+j,[f'{i+1}.{j+1}', name, case,status,fact,criterion,''],widths,{0:plain,3:flag})
ws.data_validation('D4:D19',{'validate':'list','source':['Нужно решение','На телефоне','Повторить','В работе','Есть ошибка','Принято']})
for status,fmt in [('Принято',pass_fmt),('Есть ошибка',todo_fmt)]:
    ws.conditional_format('D4:D19',{'type':'cell','criteria':'==','value':'"'+status+'"','format':fmt})

ws = sheets[2]
widths=[13,39,26,85,18]
setup(ws,widths,'02     /     Сходство с DOS     •     20 частичных позиций и 4 улучшения',
      'Повторно рассмотрены только прежние 24 частичные строки. «Сдвиг» означает, что решена основная проблема строки. Для утверждения о полной идентичности потребуется дополнительная сверка.',
      ['Код','Механика','Оценка 0.158','Что осталось или изменилось','Сверка 0.147'],24)
for i,(k,desc) in enumerate([*GAPS.items(), *REVIEW.items()]):
    number = next(j for j,x in enumerate(rows) if x[0]==k)
    write_row(ws,3+i,[k,rows[number][1],'Частично' if k in GAPS else 'Сдвиг',desc,''],widths,
              {0:plain,2:flag if k in GAPS else accent})
    ws.write_url(3+i,4,f"internal:'Архив 102'!A{number+4}",link,'Открыть')

ws = sheets[3]
widths=[12,34,55,61,15,13,13,13,13]
setup(ws,widths,'03     /     Историческая сверка     •     0.147.0',
      'Архивный снимок на момент аудита. Ссылки справа ведут на исходные материалы старой версии. Изменения 0.148–0.158 отражены на листе «Сверка DOS».',
      ['Код','Механика','DOS','Android 0.147.0','Было','DOS','Ещё DOS','Игра','Тест'],102)
for i,(code,name,dos,android,status,refs) in enumerate(rows):
    write_row(ws,3+i,[code,name,dos,android,status],widths,{0:plain,4:flag if status=='Часть' else accent})
    links = re.findall(r'\[([^]]+)\]\(([^)]+)\)', refs)
    assert links[-2][0]=='Код' and links[-1][0]=='Тест'
    for j,(label,url) in enumerate(links):
        if url.startswith('../'):
            path=url[3:]
            assert (ROOT/path.split('#')[0]).is_file()
            url='https://github.com/brodyga0878-hub/Pyton/blob/0c5aa8aad6e8e7fa0e4820109e0465d5d83907b1/'+path
        col=5+j if label=='DOS' else (7 if label=='Код' else 8)
        ws.write_url(3+i,col,url,link,label)
book.close()
for cache in (False,True):
    wb=openpyxl.load_workbook(out,data_only=cache)
    assert [s.max_row for s in wb]==[16,19,27,105]
    if cache:
        assert wb.worksheets[0]['D12'].value==16 and wb.worksheets[0]['E12'].value==0
    assert max(x.height or 0 for ws in wb for x in ws.row_dimensions.values()) < 400
    assert len(wb.worksheets[1].data_validations.dataValidation)==1
    assert all(wb.worksheets[3].cell(row,col).hyperlink for row in range(4,106) for col in (6,8,9))
    wb.close()
print('Workbook verified • 8 blocks / 16 acceptance cases / 24 reviewed / 102 historical')
