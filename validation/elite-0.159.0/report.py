"""Generate the Russian PDF and XLSX handoff from the 20 DOS tasks and verified runs."""
from html import escape
from pathlib import Path
import json
import xlsxwriter
from reportlab.pdfgen import canvas
from reportlab import rl_config
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.lib.styles import ParagraphStyle
from reportlab.platypus import Paragraph
from mechanics import V, OLD, ROWS, READY, PART, MISSING

OUT = V.parents[1] / 'deliverables/elite-0.159.0'
BASE = 'Elite-0.159.0-'
FONT = Path('/usr/share/fonts/truetype/open-sans')
INK = '#112942'
TEAL = '#056969'
HINT = '#476176'
PAPER = '#F0F6F7'
YELLOW = '#8B5108'
RED = '#A53736'
COLOR = {READY: TEAL, PART: YELLOW, MISSING: RED}


def acceptance():
    for block, _, actions in OLD['BLOCKS']:
        for action in actions:
            yield [block] + [s.replace('0.158','0.159').replace('0.157','0.158').replace('код 183','код 184')
                             for s in action]


def book(source, apk, upgrade):
    doc = xlsxwriter.Workbook(OUT/(BASE+'mechanics.xlsx'))
    doc.set_properties({'title':'Elite 0.159.0 • 20 механик и приёмка Android', 'author':'Elite'})
    def fmt(**kwargs):
        return doc.add_format({'font_name':'Calibri','font_size':11,'valign':'vcenter','text_wrap':True,**kwargs})
    title = fmt(font_size=17,bold=True,bg_color=INK,font_color='#FFFFFF',indent=1)
    sub = fmt(font_color=TEAL,bg_color='#E6F4F3',indent=1)
    header = fmt(bold=True,bg_color=TEAL,font_color='#FFFFFF',indent=1)
    cell = [fmt(bg_color=color,font_color=INK,indent=1) for color in ('#FFFFFF', PAPER)]
    badges = {key:fmt(font_color=value,bg_color={READY:'#E4F6F0',PART:'#FFF2DD',MISSING:'#FDEBE9'}[key],bold=True,align='center') for key,value in COLOR.items()}
    def sheet(name,heading,deck,columns,widths,count,freeze=1):
        s=doc.add_worksheet(name)
        s.hide_gridlines(2)
        s.set_tab_color(TEAL)
        s.set_zoom(85)
        s.set_landscape()
        s.set_paper(9)
        s.fit_to_pages(1,0)
        s.set_margins(0.25,0.25,0.4,0.45)
        s.repeat_rows(0,2)
        s.set_footer('&LElite   /   0.159.0&R&P   /   &N')
        s.merge_range(0,0,0,len(columns)-1,heading,title)
        s.set_row(0,36)
        s.merge_range(1,0,1,len(columns)-1,deck,sub)
        s.set_row(1,36)
        s.set_row(2,30)
        for i,k in enumerate(columns):
            s.write(2,i,k,header)
            s.set_column(i,i,widths[i])
        s.autofilter(2,0,count+2,len(columns)-1)
        s.freeze_panes(3,freeze)
        return s
    s=sheet('20 механик','Elite    /    20 механик DOS    ·    0.159.0',
            'Проверено 7 конкретных критериев. У 12 пунктов остаются расхождения. Для 1 пункта нет исходных видео. Статус относится к задаче в строке.',
            ['Код','Механика','Статус','Что изменилось','Граница проверки или следующий шаг','Проверка Godot'],[12,25,17,51,51,29],20,2)
    for i,(code,name,status,result,limit,test) in enumerate(ROWS,3):
        s.set_row(i,118)
        for j,value in enumerate((code,name,status,result,limit,'test_'+test)):
            s.write(i,j,value,badges[status] if j==2 else cell[i%2])
    s=sheet('Критерии','Задачи из плана 0.158.0','Порядок и коды сохранены для сопоставления двух версий.',
        ['Код','Область','Исходный критерий'],[15,33,105],20)
    for i,(code,name,*_) in enumerate(ROWS,3):
        s.set_row(i,68)
        s.write_row(i,0,[code,name,OLD['GAPS'][code]],cell[i%2])
    s=sheet('Приёмка Android','До публичного выпуска    /    8 блоков    ·    16 условий',
        'Galaxy S23 Ultra, Android 17 / One UI 9 со слов владельца. Поле справа заполняется после приёмки. Автоматические тесты Godot проводились под Linux.',
        ['Блок','Проверка','Условие','Что известно','Как проверить','Результат и дата'],[22,25,18,42,55,26],16,2)
    for i,row in enumerate(acceptance(),3):
        s.set_row(i,128)
        s.write_row(i,0,row+[''],cell[i%2])
    runs=[('Исходники',name,'' if val is None else val) for name,val in source['suites'].items()]
    runs += [('Ресурсы APK',name,'' if val is None else val) for name,val in apk['suites'].items()]
    runs += [('Обновление',key,upgrade[key]) for key in ('old_checks','new_checks')]
    s=sheet('Тесты','Проверки    /    Godot 4.6.3',
        'Повторные проверки на ресурсах APK пересекаются с тестами исходников. Если в журнале нет числа отдельных проверок, ячейка оставлена пустой.',
        ['Среда','Набор','Проверок','Итог'],[24,62,18,23],len(runs))
    for i,row in enumerate(runs,3):
        s.set_row(i,22)
        s.write_row(i,0,[*row,'Пройдено'],cell[i%2])
    doc.close()


def pdf(source,apk,upgrade):
    rl_config.useA85 = 0
    for name,file in (('OS','OpenSans-Regular.ttf'),('OSB','OpenSans-Bold.ttf')):
        pdfmetrics.registerFont(TTFont(name,str(FONT/file)))
    W,H=A4
    c=canvas.Canvas(str(OUT/(BASE+'mechanics.pdf')),pagesize=A4)
    c.setTitle('Elite 0.159.0 • 20 механик DOS')
    c.setAuthor('Elite')
    def word(x,y,s,size=11,bold=False,tint=INK):
        c.setFillColor(colors.HexColor(tint))
        c.setFont('OSB' if bold else 'OS',size)
        c.drawString(x,H-y,s)
    def line(y):
        c.setStrokeColor(colors.HexColor('#CFDCE4'))
        c.line(38,H-y,W-38,H-y)
    def para(x,y,text,width=510,size=10,tint=INK,bold=False):
        obj=Paragraph(escape(text),ParagraphStyle('copy',fontName='OSB' if bold else 'OS',fontSize=size,leading=size*1.38,textColor=colors.HexColor(tint)))
        _,height=obj.wrap(width,H)
        obj.drawOn(c,x,H-y-height)
        return y+height
    def page(number,topic,headline):
        word(38,40,'ELITE    /    0.159.0     •     ANDROID   184',10,True,TEAL)
        word(410,40,topic,9,True,HINT)
        word(38,82,headline,23,True)
        line(103)
        line(797)
        word(38,818,'Тестовая сборка ARM64     /     Проверки в Godot под Linux',9,False,HINT)
        word(527,818,f'{number} / 6',9,True,HINT)
    page(1,'ИТОГИ ОБНОВЛЕНИЯ','20 механик в новой сборке')
    for x,n,title,tint in [(38,'7','критериев выполнено',TEAL),(225,'12','частично реализованы',YELLOW),(421,'1','нет исходных AVI',RED)]:
        word(x,147,n,27,True,tint)
        word(x,168,title,10.6,True)
    para(38,185,'В трёх новых разделах можно выбрать корабль DOS, торговать по перечню из 33 товаров и начать экспедицию Тёрнера. Подробные результаты по каждому пункту приведены на следующих страницах.',515,11)
    c.drawImage(str(OUT/(BASE+'market.png')),38,H-496,width=518,height=518*720/1544)
    word(38,513,'Биржа в Лондоне. Экран из ресурсов подписанного APK, размер 1544 × 720.',9,False,HINT)
    word(38,553,'Как попробовать изменения',16,True)
    y=571
    for step,detail in [('01','Сохраните своего пилота в именной слот и отдельно выгрузите ZIP через «Отчёт». В каждом архиве хранится один рейс.'),
            ('02','Откройте «Текущий рейс» → «Загрузить файл» и выберите Elite-0.159.0-London.zip без распаковки. Это отдельный учебный рейс на Cobra Mk III с 5 000 000 кр.'),
            ('03','В Лондоне откройте «Биржа» → «Рынок DOS» или «Сервис» → «Верфь» → «DOS». Письмо Джо доступно в «Особые операции» → «Тёрнер».')]:
        word(38,y+12,step,10,True,TEAL)
        y=para(69,y,detail,483,10.6)+15
    assert y<789
    c.showPage()
    for block,title in enumerate(('Системы и сохранения','Добыча, биржа и корабли','Экипаж, задания и бой','Трафик, закон и сообщения')):
        page(block+2,f'МЕХАНИКИ    {block*5+1:02d} – {block*5+5:02d}',title)
        for row,(code,name,status,done,limit,test) in enumerate(ROWS[block*5:block*5+5]):
            y=123+row*134
            word(38,y+10,code,10,True,TEAL)
            word(98,y+10,name,13,True)
            word(479,y+10,status,9.3,True,COLOR[status])
            y2=para(38,y+20,done,515,10.2)
            y2=para(38,y2+6,limit,515,9.8,HINT)
            if y2>y+123: raise RuntimeError((name,y2-y))
            if row!=4:line(y+121)
        c.showPage()
    page(6,'ПРОВЕРКА И ВЫПУСК','Границы проверки')
    y=126
    for name,description in [('Исходники и APK',f"В исходниках пройдены все наборы ({len(source['suites'])}). Число проверок в журналах — {source['assertions']:,}. Повторно проверен запуск ресурсов APK и 21 набор с {apk['assertions']:,} проверкой. Наборы пересекаются.".replace(',', ' ')),
       ('Переход с 0.158.0',f"Проверены {upgrade['verified_old_files']} файлов из прошлой версии. Обе сборки используют схему 93. При открытии сохранения совпадают баланс, обязательства, грузы и склады. После обновления цен меняется выбор новых рейсов. Сверены пять смен при загрузке по трём путям."),
       ('Что означает статус','«Проверено» означает, что выполнен указанный критерий из предыдущего плана. Это не оценка процента всей игры. Для остальных пунктов на страницах 2–5 приведены конкретные расхождения.'),
       ('Что ещё требует телефона','На Galaxy S23 Ultra нужно проверить обновление, холодный запуск, касания, фон и восстановление после остановки процесса. Нужны замеры кадров и нагрева, а также длительный перелёт с сохранением.'),
       ('Публикация','Сборка подписана тестовым сертификатом. До публичного выпуска нужны решение о постоянной подписи и проверка прав на название, данные и материалы. В таблице Excel перечислены восемь блоков приёмки.')]:
        word(38,y+12,name,13,True,TEAL)
        y=para(38,y+21,description,515,10.8)+23
    assert y<790
    c.showPage()
    c.save()


if __name__ == '__main__':
    source, apk, upgrade = [json.loads((V/name).read_text()) for name in ('source-checks.json','apk-checks.json','upgrade.json')]
    assert not source['failures'] and not apk['failures'] and apk['startup_passed'] and upgrade['status']=='verified'
    book(source,apk,upgrade)
    pdf(source,apk,upgrade)
