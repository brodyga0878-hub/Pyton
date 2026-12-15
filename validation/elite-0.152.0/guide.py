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
P=Path(sys.argv[1])/'Elite-0.152.0'
for key,weight in [('OS','Regular'),('OSB','Bold')]:
 fm.registerFont(TTFont(key,'/usr/share/fonts/truetype/open-sans/OpenSans-'+weight+'.ttf'))
W,H=432,714
c=canvas.Canvas(str(P)+'-guide.pdf',pagesize=(W,H),pageCompression=1)
c.setTitle('Elite 0.152.0  /  Экономика портов')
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
 line(23,32,'E L I T E    /    0.152.0',11,mint,'OSB')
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
def title(y,s):
 line(23,y,s,17,fg,'OSB')
def panel(y,h):
 box(23,y,386,h,'#112D3F')

start(1,'Местная экономика','Что привезти в порт')
image('economy','Биржа в Лондоне   /   Игровой интерфейс из ресурсов APK')
title(406,'Где смотреть спрос')
y=para(23,434,'После посадки откройте «Биржа», затем «Снабжение» и «Экономика». Таблица «Закупки порта» показывает, что нужно местным предприятиям и жителям.')
title(y+36,'Вычтите товар, который уже в пути')
y=para(23,y+62,'На кадре Лондону нужно 32 единицы льда. На складе 20, перевозчик уже везёт 6. Остаётся привезти ещё 6. Коснитесь строки, чтобы перейти к товару на рынке.')
y=para(23,y+34,'Проверьте цену всей партии перед сделкой. Пока биржа открыта, игровое время стоит.',13,col=gold,leading=18)
end(y)

start(2,'Практика','Первый торговый рейс')
y=step(1,128,'Сохраните текущего пилота','В «Рейсах» нажмите «Сохранить копию». В «Меню» откройте «Отчёт» и сохраните ZIP вне игры. После этого можно начинать новый рейс у Земли.')
y=step(2,y,'Заработайте на первой доставке','На карте системы выберите Лондон №6. Включите автопилот. На бирже во вкладке «Рейсы» примите заказ до станции «Ли Цинчжао» №15.')
y=step(3,y,'Купите лёд на орбите','После стыковки сдайте посылку. Мы получили 234 кр. и купили две единицы льда за 60 кр. в группе «Основные» на вкладке «Рынок».')
y=step(4,y,'Вернитесь в Лондон','В контрольном рейсе мы дождались двух смен и продали лёд за 68 кр. На счёте осталось 242 кр. Доход от сделки составил 8 кр. до дозаправки.')
assert y<555,y
panel(539,116)
line(38,565,'Следите за временем',14,mint,'OSB')
y=para(38,588,'Смена длится пять игровых минут. Пока вы летите, другой перевозчик может закрыть часть спроса. Время следующей смены видно справа от заголовка.',13,356,fg,18)
end(y)

market=read("london-market-apk.json")["cases"]
start(3,'Цена льда','Как меняется цена')
y=para(23,120,'Три прогона одной и той же системы. Мы изменили только стартовый запас льда в Лондоне. Пилот в торговле не участвовал.',13.6)
line(23,196,'Закупочная цена, кр. за единицу',13,mint,'OSB')
left,right=52,393
def py(n):
 return 389-3.5*n
for tick in range(0,51,10):
 y=py(tick)
 box(left,y,right-left,.5,rule)
 line(44,y+4,str(tick),10,soft,'OS',True)
for tick in range(0,13,3):
 line(left+(right-left)*tick/12-4,407,str(5*tick),10,soft)
palette=[('shortage',gold,'Пустой склад'),('unchanged',mint,'19 единиц'),('surplus','#909DFD','96 единиц')]
for j,(key,color,label) in enumerate(palette):
 c.setStrokeColor(HexColor(color));c.setFillColor(HexColor(color));c.setLineWidth(2.1)
 points=[(left+(right-left)*i/12,H-py(row["bid"])) for i,row in enumerate(market[key])]
 for a,p in zip(points,points[1:]):c.line(*a,*p)
 for p in points:c.circle(*p,2.4,stroke=0,fill=1)
 x=25+j*126
 box(x,449,9,9,color)
 line(x+15,458,label,11.4,fg,'OSB')
line(23,429,'Игровые минуты с начала опыта',11,soft)
title(495,'Что сделал перевозчик')
y=para(23,523,'При пустом складе Лондон платил 45 кр. за единицу льда. Через пять минут из Новой Москвы отправилась первая партия. За час запас вырос с 0 до 28 единиц, цена снизилась до 29 кр.')
y=para(23,y+36,'При полном складе Лондон предлагал 11 кр. За час к нему не отправили ни одной партии льда.',13,col=gold,leading=18)
end(y)

start(4,'Производство','От добычи до продажи')
y=step(1,127,'Шахта проверяет месторождения','За смену шахта добывает до 4 единиц руды, 5 единиц льда или 3 кристаллов. Затраты за партию составляют один рацион и 8 кр. Работающий бур пилота имеет приоритет. На участке остаётся минимум 3 единицы.')
y=step(2,y,'Предприятие сравнивает варианты','Из двух единиц руды можно выпустить два сплава. Сплав и кристалл дают четыре микросхемы или три энергоячейки. Завод сверяет цены, склад, ожидаемые поставки и стоимость материалов.')
y=step(3,y,'Покупатель резервирует деньги','Перевозчик платит за товар и расходы на путь из своих средств. Пока партия в дороге, деньги покупателя остаются в резерве. Склад должен принять всю партию.')
assert y<532,y
panel(508,144)
line(38,534,'Рейс из Новой Москвы в Лондон',14,mint,'OSB')
r=market["shortage"][1]["shipments"][0]
assert [r[k] for k in ("sale","purchase","cost","profit")]==[215,108,7,100]
line(38,567,'215 − 108 − 7 = 100 кр.',21,fg,'OSB')
y=para(38,594,'Выручка за пять единиц льда за вычетом закупки и перевозки. После разгрузки прибыль распределяется жителям системы.',12.5,350,soft,17)
end(y)

start(5,'Границы модели','Что проверено')
a=read('industry-apk.json')
b=read('industry-8h-apk.json')
day=read('industry-day-apk.json')
y=para(23,124,'Для опыта мы одновременно активировали все 330 исторических портов в 73 системах. В обычной игре такой расчёт начинается после посещения системы.')
panel(193,225)
for x,s in [(35,'Показатель'),(225,'2 часа'),(308,'8 часов'),(394,'24 часа')]:
 line(x,220,s,12,mint,'OSB',x!=35)
for i,(k,label) in enumerate([('mined','Добыто, ед.'),('made','Выпущено, ед.'),('shipments','Доставок'),('consumed','Потреблено, ед.'),('unmet','Не хватило, ед.')]):
 y=258+i*34
 box(36,y-23,358,.5,rule)
 line(36,y,label,13,fg)
 for x,data in [(225,a),(308,b),(394,day)]:
  line(x,y,number(data['totals'][k]),13,fg,'OSB',True)
title(460,'Где возможен дефицит')
y=para(23,488,'За сутки порты не смогли удовлетворить 16,7% спроса в единицах товара. Между портами 50 систем ходят местные перевозчики. Ещё в 23 системах по одному участнику сети. Импорт из других систем может обеспечить пилот.')
y=para(23,y+34,'Детальный расчёт охватывает 12 товаров из 33. Результаты получены в Godot на компьютере из ресурсов APK. Проверки на телефоне ещё не было.',12.5,col=soft,leading=17)
end(y)
c.save()
