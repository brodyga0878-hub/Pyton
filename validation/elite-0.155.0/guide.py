from reportlab import rl_config
rl_config.useA85=0
from reportlab.pdfgen import canvas
from reportlab.lib.colors import HexColor
from reportlab.pdfbase import pdfmetrics as fm
from reportlab.pdfbase.ttfonts import TTFont
from pathlib import Path
import json
import sys
B=Path(__file__).parent
P=Path(sys.argv[1])/'Elite-0.155.0'
for key,weight in [('OS','Regular'),('OSB','Bold')]:
 fm.registerFont(TTFont(key,'/usr/share/fonts/truetype/open-sans/OpenSans-'+weight+'.ttf'))
W,H=432,714
c=canvas.Canvas(str(P)+'-guide.pdf',pagesize=(W,H),pageCompression=1)
c.setTitle('Elite 0.155.0  /  Первый контакт и дипломатия')
c.setAuthor('Elite • Android')
bg='#071522'; fg='#F0F6FF'; soft='#B4C7DC'; mint='#60E3C0'; gold='#FFCA75'; rule='#254057'
def box(x,y,w,h,color):
 c.setFillColor(HexColor(color)); c.rect(x,H-y-h,w,h,stroke=0,fill=1)
def line(x,y,s,size=14,color=fg,font='OS',end=False):
 w=fm.stringWidth(s,font,size)
 assert w<=W-x-20 if not end else w<=x-20,(s,w)
 c.setFont(font,size);c.setFillColor(HexColor(color))
 (c.drawRightString if end else c.drawString)(x,H-y,s)
def para(x,y,s,size=14,w=None,col=soft,leading=20):
 w=w or W-x-24
 phrase=''
 for word in s.split():
  if fm.stringWidth((phrase+' '+word).strip(),'OS',size)>w:
   line(x,y,phrase,size,col);y+=leading;phrase=''
  phrase=(phrase+' '+word).strip()
 if phrase:line(x,y,phrase,size,col)
 return y
def start(n,topic,title):
 box(0,0,W,H,bg)
 c.bookmarkPage(str(n));c.addOutlineEntry(title,str(n))
 line(23,32,'E L I T E    /    0.155.0',11,mint,'OSB')
 line(409,32,topic.upper(),10,soft,'OSB',True)
 box(23,46,W-46,0.8,rule)
 line(22,87,title,26,fg,'OSB')
 box(23,672,W-46,0.8,rule)
 line(23,695,'ПАМЯТКА ПИЛОТУ     /     ANDROID ARM64',10,soft,'OSB')
 line(409,695,'0%d   /   05'%n,11,mint,'OSB',True)
def image(name,legend):
 c.drawImage(str(P)+'-'+name+'.png',0,H-105-243,432,243,preserveAspectRatio=True)
 line(23,368,legend,10.5,soft,'OS')
def step(i,y,head,body):
 line(23,y,'0'+str(i),13,mint,'OSB')
 line(56,y,head,16,fg,'OSB')
 return para(56,y+22,body,13.7)+33
def end(y):
 assert y<664,y
 c.showPage()
def read(name):
 return json.loads((B/name).read_text(encoding="utf-8"))
def number(n):
 return format(n,",d").replace(","," ")
day=read('diplomacy-day-apk.json')
trip=read('contact-apk.json')
assert day['errors']==[] and trip['crisis']['mediated'][0]['score']==22
start(1,'Два пробных рейса','Улей принимает гостей')
image('convoy','Судно Содружества приближается к Miackce • игровая камера')
y=step(1,402,'Сохраните своего пилота','В «Рейсах» нажмите «Сохранить копию». Через «Отчёт» сохраните ZIP. Загрузка пробного рейса сменит активного пилота.')
y=step(2,y,'Выберите один из двух архивов','Contact — выбор задания. Phiandze — война за орбиты. В «Рейсах» нажмите «Загрузить файл». Откройте скачанный ZIP без распаковки.')
y=step(3,y,'Откройте «Дипломатию»','В «Освоении» выберите «Таргоиды», затем «Дипломатия». Оба рейса начинаются в доке Miackce.')
end(y-33)
start(2,'Рейс Contact','Кому помочь первым')
image('contact','Семь кристаллов, полный бак и 252 кр. • решение ещё впереди')
y=step(1,402,'Выберите фракцию','Нажмите «Переговоры» и подтвердите расход одного кристалла. Содружеству нужен замер планеты Miackce I, Лиге — астероида.')
y=step(2,y,'Нажмите «Взять задание»','Выберите цель на карте, взлетите и нажмите «Авто». После посадки запишите замер в «Дипломатии» или возьмите его из атласа.')
y=step(3,y,'Вернитесь в «Улей · Miackce»','Взлетите и включите «Авто». За отчёт в доке дадут координаты шести систем и скидку 1 кр. за единицу топлива.')
end(y-33)
start(3,'Рейс Phiandze','Когда начинается война')
image('war','Лига спорит за Phiandze, Содружество продолжает торговлю')
y=step(1,402,'Проверьте отношения','У каждой фракции своя оценка от −100 до +100. Для торговли нужно +10 и открытая верфь. При −20 и ниже возможна война.')
y=step(2,y,'Посмотрите на последствия','В пробном рейсе Лига уже вступила в войну. Без вашего участия через 20 игровых минут она блокирует снабжение Phiandze. Стыковка доступна.')
y=step(3,y,'Сравните решения','Заново загрузите архив Phiandze. У Лиги нажмите «Переговоры». Подтвердите расход кристалла. В этом рейсе оценка вырастет с −23 до +22.')
end(y-33)
start(4,'Посредничество','Как вернётся торговля')
image('truce','Перемирие после встречи с Лигой • осталось шесть кристаллов')
y=step(1,402,'Дождитесь следующей смены','Перемирие длится шесть смен по пять игровых минут. При оценке от +10 поставки возобновятся.')
y=step(2,y,'Проследите за рейсом','В 01:24 по часам пробного рейса Лига отправляет груз. В 01:44 в Miackce прибывают первые три единицы товара.')
y=step(3,y,'Нанимайте охрану перед рейсом','За 120 кр. риск на 12 смен снижается в пять раз. Срок идёт и во время перемирия. Автопродления нет.')
end(y-33)
start(5,'Сутки перевозок','Цена решений')
para(23,126,'Три варианта одного полёта. В каждом пилот передал 12 кристаллов в Miackce. В таблицу вошли рейсы обеих держав за 24 игровых часа.',14)
for x,head in [(27,'Решение'),(183,'Дошли'),(254,'Кражи'),(325,'Потери')]:
 line(x,215,head,13,mint,'OSB')
comp=day['comparison']
for i,(key,label) in enumerate([('control','Без участия'),('talks','Переговоры'),('escort','С охраной')]):
 y=252+i*38
 if i%2==0: box(23,y-24,386,34,'#10283B')
 line(27,y,label,14,fg,'OSB')
 for x,k in zip([184,255,326],['delivered','robbed','lost']):
  line(x,y,str(comp['outcomes'][key][k]),14)
line(23,380,'Что дала охрана Лиги',17,gold,'OSB')
a,b=comp['during_guard']['talks'],comp['during_guard']['escort']
y=para(23,411,'За %d смен с охраной Лига завершила %d рейсов без потерь. За те же смены после одних переговоров было %d доставок и одно ограбление.'%(comp['guarded_shifts'],b['delivered'],a['delivered']),14)
y=para(23,y+35,'За полные сутки в рейсе с охраной погибло больше судов. После первой спасённой партии меняется расписание, следующие рейсы приходятся на другие моменты. Три договора покрывают только три часа.',14)
y=para(23,y+35,'Украденное попадёт к скупщикам в Riedquat или Wolf 359. При гибели судна груз пропадает. Замена транспорта занимает пять смен.',14)
end(y)
c.save()
