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
P=Path(sys.argv[1])/'Elite-0.153.0'
for key,weight in [('OS','Regular'),('OSB','Bold')]:
 fm.registerFont(TTFont(key,'/usr/share/fonts/truetype/open-sans/OpenSans-'+weight+'.ttf'))
W,H=432,714
c=canvas.Canvas(str(P)+'-guide.pdf',pagesize=(W,H),pageCompression=1)
c.setTitle('Elite 0.153.0  /  Пираты и грузовые рейсы')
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
 line(23,32,'E L I T E    /    0.153.0',11,mint,'OSB')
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
day=read('industry-day-apk.json')
trial=read('escort-apk.json')
fleet=day['interstellar']
assert day['version']==trial['version']=='0.153.0' and not day['errors']
start(1,'Пробный рейс','Вылет из Riedquat')
image('pirate-route','Из Lave до Riedquat всего 1,7 св. года. Справа видно предупреждение.')
y=step(1,402,'Сохраните свой рейс','В «Рейсах» нажмите «Сохранить копию». В «Отчёте» сохраните ZIP на телефоне. Загрузка другого рейса сменит активного пилота.')
y=step(2,y,'Откройте готовый рейс','Скачайте Elite-0.153.0-Riedquat.zip. В меню «Рейсы» нажмите «Загрузить файл» и выберите ZIP целиком. В трюме два рациона, на счету 34 кр.')
y=step(3,y,'Взлетите без поворотов','После выхода из дока держите тягу около 10 %. В контрольном вылете пират вышел на связь через 5,4 секунды.')
end(y-33)
start(2,'Карта системы','Как найти базу')
image('pirate-port','Треугольник отмечает базу. В списке справа её строка выделена цветом.')
y=para(23,399,'На карте системы введите «пират». Метка относится к конкретному порту. Остальные станции той же системы могут работать как обычно.',13.5)
for i,p in enumerate(trial['ports']):
 r=y+31+i*25
 if i%2==0: box(21,r-17,390,24,'#102637')
 line(29,r,p['system'],13.3,mint,'OSB')
 line(400,r,p['name'],13.3,fg,'OS',True)
y=para(23,r+33,'Адреса портов взяты из DOS. Контроль пиратов над ними введён для кампании Elite.',13.2,col=gold)
end(y)
start(3,'Встреча в полёте','Восемь секунд на ответ')
image('pirate-radio','Пример с медикаментами. В пробном рейсе пират потребует два рациона.')
y=step(1,402,'Откройте «Связь»','Пока вы выбираете ответ, полёт стоит на паузе. Кнопка показывает, сколько заберут из трюма. Отдайте груз, чтобы этот пират отстал.')
y=step(2,y,'Или закройте связь','Можно ускориться и уйти или вступить в бой. При пробитии защиты пират может забрать одну единицу товара и продолжить атаку.')
y=step(3,y,'Если корабль уничтожен','Всё, что осталось в трюме, пропадёт. Передайте сигнал бедствия из капсулы. После спасения вам выдадут базовый корабль.')
end(y-33)
start(4,'Биржа','Куда попадает добыча')
image('piracy','В Wolf 359 пираты забрали восемь единиц льда. Пилот уже выкупил одну.')
y=step(1,402,'Откройте «Снабжение» → «Риски»','Здесь видны рейсы торгового флота между системами. При ограблении вся партия уходит скупщику. При гибели корабля груз исчезает.')
y=step(2,y,'Проверьте склад на базе','Нажмите на цену и подтвердите сделку. За раз переходит одна единица товара. У скупщика собственная касса, склад может опустеть.')
y=step(3,y,'Защитите грузовые рейсы','В мирной системе охрана стоит 150 кр. за 12 смен. Победа над пиратом снижает риск на три смены. Смена длится пять игровых минут.')
end(y-33)
start(5,'Отчёт за игровые сутки','Итоги торгового флота')
line(23,120,'330 портов   /   73 системы   /   288 смен',15,mint,'OSB')
y=para(23,149,'В контрольном сценарии все порты активны с начала дня. В вашем рейсе перевозки развиваются по мере открытия и освоения систем.',13.7)
for i,row in enumerate([('Результат','Рейсы','Груз'),('Отправлено',fleet['departures'],fleet['units_dispatched']),('Доставлено',fleet['delivered'],fleet['units_delivered']),('Украдено',fleet['robbed'],fleet['loot_units']),('Уничтожено',fleet['lost'],fleet['units_lost']),('Ещё в пути',fleet['in_flight'],sum(fleet['cargo_in_transit'].values()))]):
 r=y+34+i*29
 if i%2==0: box(22,r-19,388,28,'#102637')
 color=[mint,fg,fg,gold,gold,fg][i]
 line(29,r,row[0],13.5,color,'OSB' if not i else 'OS')
 for x,j in [(300,1),(401,2)]: line(x,r,number(row[j]) if i else row[j],13.5,color,'OSB',True)
line(23,r+45,'Помогает ли охрана?',18,fg,'OSB')
y=para(23,r+70,'Отдельно проверили один рейс с медикаментами из Lave в Riedquat в 10 000 возможных моментов прибытия. При каждом сравнении менялась только защита.',13.7)
for i,(label,key) in enumerate([('Без защиты','unprotected'),('Охрана в Lave','hire_at_origin'),('После победы в Riedquat','victory_at_destination')]):
 r=y+31+i*27
 value=trial['outcomes'][key]
 line(23,r,label,13.2,soft)
 line(408,r,number(value['robbed']+value['lost'])+(' нападения' if key=='victory_at_destination' else ' нападений'),13.2,mint,'OSB',True)
y=para(23,r+33,'Индекс риска в игре показывает опасность системы. Фактический шанс нападения зависит от обоих концов маршрута и действующей охраны.',13,col=gold,leading=18)
end(y)
c.save()
