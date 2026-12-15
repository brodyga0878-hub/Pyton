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
P=Path(sys.argv[1])/'Elite-0.154.0'
for key,weight in [('OS','Regular'),('OSB','Bold')]:
 fm.registerFont(TTFont(key,'/usr/share/fonts/truetype/open-sans/OpenSans-'+weight+'.ttf'))
W,H=432,714
c=canvas.Canvas(str(P)+'-guide.pdf',pagesize=(W,H),pageCompression=1)
c.setTitle('Elite 0.154.0  /  Цивилизация таргоидов')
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
 line(23,32,'E L I T E    /    0.154.0',11,mint,'OSB')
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
day=read('colony-day-apk.json')
start(1,'Первый контакт','Как найти первый улей')
image('thargoid','Город-улей Miackce • вид из игры со свободной камеры')
y=step(1,402,'Начните у Quwaack','Выберите «Рейс к таргоидам». В меню «Галактика» нажмите «Радиоскан». Рядом находится Miackce.')
y=step(2,y,'Добудьте кристаллы','На карте системы выберите спутник I-а. Нажмите «Авто». После посадки разверните модуль, через 25 секунд заберите его и дождитесь возврата.')
y=step(3,y,'Летите в Miackce','Взлетите и прыгните в Miackce. Через 10 игровых минут от начала рейса появится форпост. Выберите «Улей · Miackce» и нажмите «Авто».')
end(y-33)
start(2,'Пробный рейс','У входа в док')
image('approach-38','Стыковка из пробного ZIP • до станции около 38 метров')
y=step(1,402,'Сохраните своего пилота','В «Рейсах» нажмите «Сохранить копию». Через «Отчёт» сохраните ZIP. Загрузка пробного рейса сменит активного пилота.')
y=step(2,y,'Откройте скачанный ZIP','В «Рейсах» нажмите «Загрузить файл» и выберите Elite-0.154.0-Thargoids.zip без распаковки. В трюме 12 кристаллов, цель уже выбрана.')
y=step(3,y,'Нажмите «Авто»','Корабль обогнёт улей и выровняется по оси входа. На повороте станция ненадолго уйдёт из кадра. В проверочном рейсе стыковка заняла 37 секунд.')
end(y-33)
start(3,'Поставки','Как помочь колонии')
image('colony','«Освоение → Таргоиды» • первый форпост в Miackce')
y=step(1,402,'Уточните, что нужно станции','Miackce и Andvequ платят 72 кр. за кристалл. Phiandze и Vehoeth берут лёд по 38 кр. Soance и Misoho покупают руду по 43 кр.')
y=step(2,y,'Передайте груз в доке','Откройте «Освоение → Таргоиды». Нажмите «Передать груз» и подтвердите сделку. За каждую единицу начисляют одно очко доверия.')
y=step(3,y,'Заработайте доверие','После пяти поставок ремонт дешевле на 1 кр. за единицу повреждения. Сборка верфей и городов займёт на смену меньше, если хватит сырья.')
end(y-33)
start(4,'Развитие','Чем занят флот')
image('fleet','Три модели кораблей таргоидов • общий вид для сравнения')
y=step(1,402,'Разведка и добыча','Флот начинает с трёх кораблей. Каждые пять игровых минут он проверяет потребности стройки. Активный модуль пилота имеет приоритет.')
y=step(2,y,'Переработка и строительство','На единицу сплава уходят две единицы руды. Если хватает сплавов, льда и кристаллов, колония переходит на новый уровень и получает корабль.')
y=step(3,y,'Прокладывайте маршрут','В «Освоение → Таргоиды» выберите готовую станцию. Примите сигнал и задайте курс. Для дальних прыжков проверьте запас топлива.')
end(y-33)
start(5,'Наблюдения','Сутки в шести системах')
para(23,126,'Когда открывается станция каждого уровня без помощи пилота. Время дано от старта нового рейса в игровых часах и минутах.',14)
def clock(shift):
 return '%02d:%02d'%divmod(shift*5,60)
for i,(label,x) in enumerate(zip(['Система','Форпост','Верфь','Город'],[29,164,258,345])):
 line(x,210,label,13,mint,'OSB')
for i,col in enumerate(day['autonomous']['colonies']):
 y=245+i*35
 if i%2==0: box(23,y-23,386,33,'#10283B')
 line(29,y,col['name'],14,fg,'OSB')
 for x,k in zip([164,258,345],['outpost','shipyard','city']):
  line(x,y,clock(col[k]),14)
r=day['comparison']['results']
a,b=r['autonomous'],r['assisted']
line(23,470,'Если передать 12 кристаллов',17,gold,'OSB')
y=para(23,499,'В проверочном рейсе пилот получил 864 кр. в Miackce. Шестой город открылся через %s вместо %s. Выигрыш составил %d игровых минут.'%(clock(b['all_cities']),clock(a['all_cities']),5*(a['all_cities']-b['all_cities'])),14)
y=para(23,y+37,'К концу суток в обоих рейсах было по %s жителей и %d кораблю. Результат зависит от запасов месторождений, поставок и действий пилота.'%(number(a['population']),a['fleet']),14)
end(y)
c.save()
