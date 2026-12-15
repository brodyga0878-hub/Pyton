"""Generate the Russian pocket guide from the actual captures in a delivery."""
from pathlib import Path
import sys
from reportlab import rl_config
from reportlab.pdfbase import pdfmetrics as fonts
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen.canvas import Canvas
from reportlab.lib.colors import HexColor

rl_config.useA85 = 0
HERE = Path(__file__).parent
FILES = Path(sys.argv[1])
BEFORE = HERE.parents[1] / 'deliverables/elite-0.156.0/Elite-0.156.0-1544-earth.png'
PREFIX = 'Elite-0.157.0-'
for name, weight in [('Open', 'Regular'), ('Bold', 'Bold')]:
    fonts.registerFont(TTFont(name, '/usr/share/fonts/truetype/open-sans/OpenSans-' + weight + '.ttf'))
W, H = 448, 742
bg, fg, dim, green, gold = '#07121D', '#F6F7F9', '#C2CBD6', '#60E8FC', '#FFD48C'
line, band = '#46525C', '#1B232F'
c = Canvas(str(FILES / (PREFIX + 'guide.pdf')), pagesize=(W, H), invariant=1, pageCompression=1)
c.setTitle('Elite 0.157.0   /   Кабина HD')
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
    text(22, 30, 'E L I T E    /    0.157.0', 11, green, 'Bold')
    text(W-22, 30, subject.upper(), 10, dim, 'Bold', 'right')
    rect(22, 43, W-44, 1, line)
    text(22, 79, title, 26, fg, 'Bold')
    rect(22, H-36, W-44, 1, line)
    text(22, H-14, 'КАБИНА HD     /     ANDROID ARM64', 10, dim, 'Bold')
    text(W-22, H-14, '%02d   /   05' % n, 11, green, 'Bold', 'right')


def view(name, y, width=W, crop=None):
    """Place a whole game frame under an optional PDF clipping window."""
    path = BEFORE if name == 'before' else FILES / (PREFIX + name + '.png')
    fw = 1544 if name.startswith('1544') or name == 'before' else 1280
    x0, y0, x1, y1 = crop or (0, 0, fw, 720)
    assert 0 <= x0 < x1 <= fw and 0 <= y0 < y1 <= 720
    scale = width/(x1-x0)
    left = (W-width)/2
    bottom = y + (y1-y0)*scale
    c.saveState()
    clip = c.beginPath()
    clip.rect(left, H-bottom, width, bottom-y)
    c.clipPath(clip, stroke=0)
    c.drawImage(str(path), left-scale*x0, H-y-(720-y0)*scale, fw*scale, 720*scale)
    c.restoreState()
    return bottom


def marker(y, label, title):
    text(22, y, label, 13, gold, 'Bold')
    text(54, y, title, 15, fg, 'Bold')


page(1, 'Сравнение у Земли', 'Кабина высокого разрешения')
view('before', 98, 418)
text(19, 312, '0.156.0    /    Кабина DOS', 12, dim, 'Bold')
view('1544-earth', 330, 418)
text(19, 546, '0.157.0    /    Кабина HD', 12, green, 'Bold')
para(579, 'Откройте «Настройки → Интерфейс → Полётный экран». Вариант HD включён на Android по умолчанию. «Кабина DOS» вернёт исходную пиксельную панель. Оба кадра получены в одной точке рейса Earth.zip у станции «Авраам Линкольн».')
c.showPage()

page(2, 'Стандартная раскладка', 'Что нажимать в полёте')
y = view('1280-earth', 105, 360, (0, 569, 445, 720))
y = para(y+22, 'Штурвал меняет курс. Красный ползунок управляет креном. Рядом со штурвалом находятся часы для ускорения времени и клавиша паузы.')
y = view('1280-earth', y+20, 365, (372, 569, 816, 720))
y = para(y+21, 'На радаре показаны контакты и их высота. Жёлтые метки поворачиваются вместе с креном. Коснитесь красного диска, чтобы открыть сканер.')
y = view('1280-earth', y+20, 365, (799, 569, 1280, 720))
para(y+21, 'Надпись «СТОП» обозначает тормоз, двойная стрелка — форсаж. Удерживайте эти клавиши для манёвра. Кнопка с крылатой буквой А управляет автопилотом.')
c.showPage()

page(3, 'Первые четыре клавиши', 'Как устроена дуга')
para(108, 'Раздел подсвечен янтарным, активная камера — голубым. Удерживайте значок 0,6 секунды для подсказки. Огонь, тормоз и форсаж действуют сразу.')
for i, (section, instructions) in enumerate([
    ('Полёт и камеры', '6-я клавиша включает вид из кабины, 7-я даёт обзор назад, 9-я показывает корабль сзади, 10-я включает облёт.'),
    ('Корабль и приборы', 'После четырёх вкладок идут топливо, настройки, отчёт, журнал, освоение и съёмка.'),
    ('Карты и курс', '5-я клавиша открывает цели, 6-я — карту системы, 7-я — галактику. Прыжок выполняется с карты галактики.'),
    ('Связь и журнал', '5-я клавиша открывает связь, 6-я — журнал, 7-я — освоение. Для загрузки сохранения используйте 11-ю клавишу.'),
]):
    y = 188 + i * 133
    marker(y, '0%d' % (i+1), section)
    y = view('1280-f%d' % (i+1), y+9, 414, (228, 569, 1280, 720))
    para(y+18, instructions, px=13, leading=17)
c.showPage()

page(4, 'Быстрое меню', 'Как сохранить отчёт')
y = view('1544-menu', 102, 353, (20, 11, 448, 356))
y = para(y+27, 'Нажмите «Меню» рядом с радаром. В правой колонке выберите «Отчёт» со знаком предупреждения. Сохраните ZIP с данными рейса и журналом событий. Если произошла ошибка, приложите архив к сообщению.')
y = view('1544-left', y+25, 415, (0, 537, 1544, 720))
text(22, y+23, 'Управление левой рукой', 15, green, 'Bold')
para(y+45, 'Откройте «Настройки → Экран» и выберите «Действия слева». Штурвал переместится вправо, тяга и автопилот — влево. Текст и значки останутся читаемыми.')
c.showPage()

page(5, 'Пробный рейс Earth.zip', 'Как зайти в док')
view('1544-docking', 100)
marker(345, '01', 'Сохраните свой рейс')
y = para(369, 'В «Рейсах» нажмите «Сохранить копию». Через «Отчёт» сохраните ZIP. Загрузка пробного рейса сменит активного пилота.', x=54)
marker(y+40, '02', 'Откройте Earth.zip без распаковки')
y = para(y+64, 'Выберите «Рейсы → Загрузить файл». После загрузки корабль окажется примерно в 50 м от станции. Пока целью остаётся Земля.', x=54)
marker(y+40, '03', 'Выберите станцию')
para(y+64, 'В «Меню → Цели» найдите «Авраам Линкольн». Для автоматического захода нажмите крайнюю клавишу с буквой А. При проверке стыковка заняла около 10 секунд игрового времени.', x=54)
c.showPage()
c.save()
