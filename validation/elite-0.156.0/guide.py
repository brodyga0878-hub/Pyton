"""Generate the Russian pocket guide from the actual captures in a delivery."""
from pathlib import Path
import sys
import json
from reportlab import rl_config
from reportlab.pdfbase import pdfmetrics as fonts
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen.canvas import Canvas
from reportlab.lib.colors import HexColor

rl_config.useA85 = 0
HERE = Path(__file__).parent
FILES = Path(sys.argv[1])
SCOUT = json.loads((HERE / 'scout-apk.json').read_text())
PREFIX = 'Elite-0.156.0-'
for name, weight in [('Open', 'Regular'), ('Bold', 'Bold')]:
    fonts.registerFont(TTFont(name, '/usr/share/fonts/truetype/open-sans/OpenSans-' + weight + '.ttf'))
W, H = 448, 742
bg, fg, dim, green, gold = '#0C1017', '#F6F7F9', '#C2CBD6', '#9AE798', '#FFD48C'
line, band = '#46525C', '#1B232F'
c = Canvas(str(FILES / (PREFIX + 'guide.pdf')), pagesize=(W, H), pageCompression=1)
c.setTitle('Elite 0.156.0   /   Полётная панель DOS')
c.setAuthor('Elite • Android')


def rect(x, y, w, h, color):
    c.setFillColor(HexColor(color))
    c.rect(x, H-y-h, w, h, fill=1, stroke=0)


def text(x, y, s, px=14, color=fg, face='Open', align='left'):
    width = fonts.stringWidth(s, face, px)
    left = x if align == 'left' else x-width if align == 'right' else x-width/2
    assert left >= 0 and left+width <= W and y <= H-8, (s, width, left, y)
    c.setFont(face, px)
    c.setFillColor(HexColor(color))
    c.drawString(left, H-y, s)


def para(y, s, x=22, px=14, leading=20):
    run = ''
    for word in s.split():
        trial = (run + ' ' + word).strip()
        if fonts.stringWidth(trial, 'Open', px) > W-x-21:
            text(x, y, run, px, dim)
            y += leading
            run = word
        else:
            run = trial
    text(x, y, run, px, dim)
    assert y <= 693, (y, run)
    return y


def page(n, subject, title):
    rect(0, 0, W, H, bg)
    c.bookmarkPage(str(n))
    c.addOutlineEntry(title, str(n))
    text(22, 30, 'E L I T E    /    0.156.0', 11, green, 'Bold')
    text(W-22, 30, subject.upper(), 10, dim, 'Bold', 'right')
    rect(22, 43, W-44, 1, line)
    text(22, 79, title, 26, fg, 'Bold')
    rect(22, H-36, W-44, 1, line)
    text(22, H-14, 'КАБИНА DOS     /     ANDROID ARM64', 10, dim, 'Bold')
    text(W-22, H-14, '%02d   /   05' % n, 11, green, 'Bold', 'right')


def image(name, y, width=W):
    file = name if name.startswith('Elite-') else PREFIX + name
    height = width*720/(1544 if name.startswith('1544') else 1280)
    c.drawImage(str(FILES / (file+'.png')), (W-width)/2, H-y-height, width, height)
    return y+height


def strip(name, y, x1, x2, scale, h=151):
    # Clip only the PDF viewport. The full in-game screenshot is embedded.
    c.saveState()
    crop = c.beginPath()
    left = (W-(x2-x1)*scale)/2
    crop.rect(left, H-y-h*scale, (x2-x1)*scale, h*scale)
    c.clipPath(crop, stroke=0)
    c.drawImage(str(FILES/(PREFIX+name+'.png')), left-x1*scale, H-y-h*scale, 1280*scale, 720*scale)
    c.restoreState()
    return y+h*scale


def heading(y, label, title):
    text(22, y, label, 13, green, 'Bold')
    text(56, y, title, 16, fg, 'Bold')
    return y+23


page(1, 'Один рейс в двух версиях', 'У Земли на одном корабле')
image('Elite-0.155.0-before', 97, 382)
text(33, 330, '0.155.0   /   Прежний компактный экран', 12, dim)
image('1280-earth', 349, 382)
text(33, 582, '0.156.0   /   Новая панель «Кабина DOS»', 12, green, 'Bold')
para(610, 'В «Настройках» выберите «Интерфейс», затем «Полётный экран» и «Кабина DOS». Панель появится после вылета. В старом сохранении с компактным экраном она уже включена. Прежние режимы остаются в списке.')
c.showPage()

page(2, 'Стандартная раскладка', 'Что нажимать в полёте')
strip('1280-earth', 100, 0, 505, 0.70)
y = para(231, 'Круглый штурвал меняет курс. Для крена сдвигайте красный ползунок. Верх шкалы со стрелками меняет ход времени, нижняя кнопка включает паузу.')
strip('1280-earth', y+18, 395, 881, 0.66)
y = para(y+144, 'Красный диск показывает корабли рядом. Вертикальные линии передают высоту контактов. Коснитесь диска для открытия сканера. «Меню» открывает приборы, настройки и «Отчёт».')
strip('1280-earth', y+17, 779, 1280, 0.67)
y = para(y+143, 'Кнопки «−» и «+» меняют тягу или заданную скорость. Удерживайте «СТОП» для торможения и двойную стрелку для форсажа. «Цель» выбирает следующий объект. Крайняя правая клавиша на дуге управляет автопилотом.')
c.showPage()

page(3, 'Первые четыре клавиши', 'Как устроена дуга')
para(106, 'Справа от шкалы времени выберите один из четырёх разделов. Следующие значки меняются вместе с ним. Подержите значок 0,6 секунды, чтобы узнать его действие без запуска команды.')
y = 190
for n, (file, title, desc) in enumerate([
    ('1280-cockpit', 'Полёт', '6-я клавиша включает вид из кабины, 7-я даёт обзор назад, 9-я показывает корабль сзади, 10-я включает облёт.'),
    ('1280-f2', 'Корабль и приборы', 'После четырёх вкладок идут топливо, настройки, отчёт, журнал, освоение и съёмка.'),
    ('1280-f3', 'Карты и курс', '5-я клавиша открывает цели, 6-я — карту системы, 7-я — галактику. Прыжок выполняется с карты галактики.'),
    ('1280-f4', 'Связь и журнал', '5-я открывает связь, 6-я — журнал, 7-я — освоение. Для загрузки сохранения используйте 11-ю клавишу.'),
], 1):
    text(22, y, str(n).zfill(2), 13, green, 'Bold')
    text(54, y, title, 15, fg, 'Bold')
    end = strip(file, y+7, 232, 1280, 0.38)
    para(end+16, desc, px=13, leading=17)
    y += 132
c.showPage()

page(4, 'Пробный рейс   /   Earth.zip', 'Как зайти в док')
image('1544-clearance', 98)
y = heading(336, '01', 'Сохраните свой рейс')
y = para(y, 'В разделе «Рейсы» нажмите «Сохранить копию». Через «Отчёт» сохраните ещё и ZIP. Загрузка пробного архива сменит активного пилота.', x=56)
y = heading(y+35, '02', 'Откройте Earth.zip без распаковки')
y = para(y, 'Нажмите «Рейсы», затем «Загрузить файл». После загрузки цель — Земля. Слева в 50 м находится «Авраам Линкольн». Откройте «Меню», затем «Цели» и выберите станцию.', x=56)
y = heading(y+35, '03', 'Выберите способ швартовки')
para(y, 'Для автоматического захода нажмите крайнюю правую клавишу на дуге. Для ручного запросите допуск, совместите ось и крен со станцией, следите за скоростью. Нажмите «Швартовка», когда вход разрешён.', x=56)
c.showPage()

page(5, 'Пробный рейс   /   Scouts.zip', 'Куда летят разведчики')
image('scouts', 96, 404)
y = heading(354, '01', 'Примите сигнал в Vehoeth')
y = para(y, 'В подготовленном рейсе у вас экономичный двигатель, насос и восемь канистр. В «Освоении» откройте «Таргоиды» и прокрутите левую колонку до «Дальней разведки».', x=56)
y = heading(y+32, '02', 'Проверьте находку на Pleione 3c')
y = para(y, 'Примите сигнал и проложите курс. Откройте галактику и нажмите «Прыжок». После прибытия выберите планету в отчёте разведчиков и включите автопилот.', x=56)
y = heading(y+32, '03', 'Добудьте руду и вернитесь к улью')
para(y, 'Разверните модуль, дождитесь добычи и заберите его до взлёта. В рейсе с возвратом в Vehoeth %d ед. руды принесли %d кр. Разведка пока только определяет места для будущих станций.' % (SCOUT['extraction']['ore'], SCOUT['sold']['credits']-SCOUT['start']['credits']), x=56)
c.showPage()
c.save()
