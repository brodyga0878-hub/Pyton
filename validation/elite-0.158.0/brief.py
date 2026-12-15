"""Generate a portrait release brief using the two comparable gameplay runs."""
import hashlib
import json
from pathlib import Path
import sys
import fitz
from reportlab import rl_config
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas
from reportlab.lib.colors import HexColor
from plan_data import BLOCKS, GAPS

HERE = Path(__file__).parent
before, after, out = map(Path, sys.argv[1:4])
proof = json.loads((HERE / 'flight-views.json').read_text())
source = next(c for c in proof['captures'] if c['size'] == [1544,720])
old = (HERE.parents[1] / 'docs' / 'ELITE_AUDIT_0_147_RU.md').read_text().splitlines()
labels = {x.split('|')[1].strip():x.split('|')[2].strip() for x in old if x.count('|')==7}
for face,weight in [('OS','Regular'),('OS-B','Bold')]:
    pdfmetrics.registerFont(TTFont(face, '/usr/share/fonts/truetype/open-sans/OpenSans-'+weight+'.ttf'))

W,H = 540,848
rl_config.useA85 = 0
pdf=canvas.Canvas(str(out),pagesize=(W,H),invariant=True)
pdf.setTitle('Elite 0.158.0  /  План выпуска и сверка с DOS')
pdf.setAuthor('Elite')
navy='#102339'
ink='#1E354B'
quiet='#50677B'
teal='#006E69'
aqua='#62E6D1'
amber='#FFBD6A'
white='#FFFFFF'
border='#CCDBE3'
left=30
right=W-left


def box(x,y,w,h,fill):
    pdf.setFillColor(HexColor(fill))
    pdf.rect(x,H-y-h,w,h,fill=1,stroke=0)


def line(x,y,w,color=border):
    box(x,y,w,.8,color)


def txt(x,y,text,size=12,color=ink,bold=False,end=False):
    face='OS-B' if bold else 'OS'
    length=pdfmetrics.stringWidth(text, face, size)
    assert length <= (x if end else W-x)-12,(y,text,length)
    pdf.setFillColor(HexColor(color))
    pdf.setFont(face,size)
    (pdf.drawRightString if end else pdf.drawString)(x,H-y,text)


def para(x,y,text,width,size=12,color=ink,leading=16,bold=False):
    text_line=''
    for word in text.split():
        trial=(text_line+' '+word).strip()
        if pdfmetrics.stringWidth(trial,'OS-B' if bold else 'OS',size)>width:
            txt(x,y,text_line,size,color,bold)
            text_line=word
            y+=leading
        else:
            text_line=trial
    txt(x,y,text_line,size,color,bold)
    return y+leading


def frame(kind,key,x,y,width):
    info=source[kind][key]
    path=(before if kind=='before' else after)/info['file']
    assert hashlib.sha256(path.read_bytes()).hexdigest()==info['sha256']
    h=width*720/1544
    pdf.drawImage(str(path),x,H-y-h,width,h)
    return y+h


def header(n,section,title):
    pdf.bookmarkPage('sheet'+str(n))
    pdf.addOutlineEntry(title,'sheet'+str(n))
    box(0,0,W,92,navy)
    box(30,18,23,3,aqua)
    txt(30,38,'ELITE    /    0.158.0     •     ANDROID ARM64',10,aqua,True)
    txt(right,38,section,10,amber,True,True)
    txt(30,74,title,23,white,True)
    line(30,811,480)
    txt(30,832,'Сборка 183     /     Кандидат в релиз     /     Тестовая подпись',9,quiet)
    txt(right,832,f'{n:02}    /    06',10,teal,True,True)


header(1,'ПЛАН ВЫПУСКА','Что осталось до выпуска')
frame('after','earth',0,92,W)
txt(30,372,'8 блоков    /    16 условий приёмки',19,navy,True)
y=para(30,397,'APK можно испытывать. Для публичного выпуска ещё нужны проверки на Galaxy S23 Ultra, постоянная подпись и решение по правам на данные игры.',480,12)
for i,(name,desc,_) in enumerate(BLOCKS):
    ypos=453+i*33
    line(left,ypos-19,480)
    txt(left,ypos,f'{i+1:02}',12,teal,True)
    txt(62,ypos,name,12.5,navy,True)
    target=3 if i<4 else 4
    txt(right,ypos,'стр. '+str(target),10,quiet,False,True)
    pdf.linkRect('', 'sheet'+str(target), (left,H-ypos-8,right,H-ypos+16),relative=0, thickness=0)
box(30,721,480,72,'#E6F3F4')
txt(44,744,'Отдельная цель    /    сходство с DOS',12,teal,True)
para(44,763,'В 20 механиках остаются расхождения. Основание оценки и перечень работ приведены на страницах 5 и 6.',449,11.5)
pdf.showPage()

header(2,'ИГРОВЫЕ КАДРЫ','Как изменился полёт')
for y,kind,ver in [(116,'before','0.157.0'),(388,'after','0.158.0')]:
    txt(30,y,ver,12,teal,True)
    txt(right,y,'Тяга 70%    /    Облёт    /    1544 × 720',10,quiet,False,True)
    frame(kind,'thrust',left,y+10,480)
txt(30,657,'Тот же рейс у «Авраама Линкольна»',16,navy,True)
y=para(30,682,'На 45 корпусах появились новые панели, иллюминаторы и огни. Изменились съёмный добывающий модуль и работа двигателей. На трёх типах станций лучше видны секции, шлюз и разрешение на вход.',480,12)
y=para(30,y+12,'Сверены 39 пар кадров с одинаковой камерой и временем. При автоматической швартовке корпус сохранил 100%. Кадры получены в Godot под Linux из ресурсов двух APK. Телефонные FPS ещё не измерены.',480,11.5,quiet)
assert y<=810,y
pdf.showPage()

for g in range(2):
    header(g+3,'ПРИЁМКА    /    '+str(g+1)+' ИЗ 2',
           ['Проверки перед выпуском','Нагрузка и прохождение'][g])
    for i in range(4):
        index=g*4+i
        name,desc,tests=BLOCKS[index]
        top=123+i*173
        line(left,top-18,480)
        txt(30,top+3,f'{index+1:02}',14,teal,True)
        txt(61,top+3,name,14,navy,True)
        y=top+26
        for test,status,fact,criterion in tests:
            txt(61,y,test,11,teal,True)
            y=para(61,y+16,criterion,445,11.4,ink,14.6)+7
        assert y<=top+161,(name,y-top)
    pdf.showPage()

for g in range(2):
    header(5+g,'СВЕРКА DOS    /    '+str(g+1)+' ИЗ 2','Что осталось перенести')
    intro=[
        'Повторно рассмотрены 24 частичные строки из аудита 0.147.0. В четырёх снято основное ограничение. Ниже и на следующей странице перечислены оставшиеся 20 строк.',
        '20 частичных позиций — отдельная оценка. Все 102 механики заново не проверялись. Рабочий игровой аналог ещё не доказывает совпадение с оригиналом.'
    ][g]
    para(30,115,intro,480,11.8,quiet,15.2)
    for i,(code,desc) in enumerate(list(GAPS.items())[g*10:g*10+10]):
        y=181+63*i
        line(30,y-16,480)
        txt(30,y,code,10.6,teal,True)
        k=labels[code]
        end=para(90,y,k,420,11,navy,13.2,True)
        end=para(90,end+1,desc,420,10.6,ink,13.5)
        assert end<=y+55,(code,end-y)
    pdf.showPage()
pdf.save()
with fitz.open(out) as doc:
    assert len(doc)==6 and len(doc.get_toc())==6
    assert len(doc[0].get_links())==8 and len(doc[1].get_images())==2
    for page in doc:
        assert 'Сборка 183' in page.get_text()
        assert all(w[0]>=0 and w[1]>=0 and w[2]<=W+.5 and w[3]<=H+.5 for w in page.get_text('words'))
print('6 pages. Text bounds, 8 index links, outline and original frames verified.')
