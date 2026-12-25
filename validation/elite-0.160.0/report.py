"""Generate the mobile reading copy from this release's screenshots and checks."""
from pathlib import Path
import argparse
import json
from xml.sax.saxutils import escape

from reportlab import rl_config
from reportlab.lib.colors import HexColor
from reportlab.lib.styles import ParagraphStyle
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen.canvas import Canvas
from reportlab.platypus import Paragraph

here = Path(__file__).resolve().parent
cli = argparse.ArgumentParser(description=__doc__)
cli.add_argument("release", type=Path)
cli.add_argument("--checks", type=Path, default=here)
args = cli.parse_args()
base = args.release / "Elite-0.160.0"
fonts = Path("/usr/share/fonts/truetype/dejavu")
for font, suffix in (("Main", ""), ("Bold", "-Bold")):
    pdfmetrics.registerFont(TTFont(font, str(fonts / ("DejaVuSans" + suffix + ".ttf"))))

W, H, L = 460, 704, 26
U = W - 2*L
INK, TEAL, SOFT, ORANGE = "#102D36", "#006865", "#45636C", "#934517"
rl_config.useA85 = False
pdf = Canvas(str(base)+"-guide.pdf", pagesize=(W, H), pageCompression=1)
pdf.setTitle("Elite 0.160.0 • Путеводитель по обновлению")
pdf.setAuthor("Elite · Android")
number = 0


def text(x, pos, s, size=10, font="Main", color=INK):
    assert pdfmetrics.stringWidth(s, font, size) <= W - L - x + 1, s
    pdf.setFillColor(HexColor(color))
    pdf.setFont(font, size)
    pdf.drawString(x, H - pos, s)


def page(section, title):
    global y, number
    if number:
        print(f"Page {number} ends at {y:.1f}")
        assert y <= H - 31
        pdf.showPage()
    number += 1
    pdf.setFillColor(HexColor(INK))
    pdf.rect(0, H - 48, W, 48, stroke=0, fill=1)
    text(L, 30, "ELITE    /    0.160.0", 12, "Bold", "#98F5DB")
    text(225, 30, section.upper(), 10, "Bold", "#FFFFFF")
    text(L, 88, title, 23, "Bold")
    pdf.setStrokeColor(HexColor("#BDD4D1"))
    pdf.line(L, 37, W - L, 37)
    text(L, H - 16, "Android   •   ARM64   /   Сборка 185   /   Тестовая подпись", 9, "Main", SOFT)
    text(W - L - 31, H - 16, f"{number} / 5", 10, "Bold", TEAL)
    y = 104


def para(s, size=12, color=INK):
    global y
    block = Paragraph(escape(s), ParagraphStyle("main", fontName="Main", fontSize=size,
                      leading=size * 1.36, textColor=HexColor(color)))
    _, h = block.wrap(U, H)
    block.drawOn(pdf, L, H - y - h)
    y += h + 8


def label(s, warn=False):
    global y
    text(L, y + 15, s, 14, "Bold", ORANGE if warn else TEAL)
    y += 22


def picture(name):
    global y
    h = U * 720 / 1544
    pdf.drawImage(str(base) + "-" + name + ".png", L, H - y - h, U, h)
    y += h + 11


def read(key):
    return json.loads((args.checks / (key + ".json")).read_text())


def count(n):
    return f"{n:,}".replace(",", " ")


page("Начало игры", "Что изменилось")
para("Обновление затрагивает инерционный полёт, оснащение, поведение рейдеров, экспедицию Тёрнера, перенос пилота Commander и архив газет.")
picture("letter")
label("Сначала сохраните своего пилота")
para("Создайте именную копию рейса и выгрузите отдельный ZIP через «Отчёт». Устанавливайте обновление поверх прежней версии с тем же сертификатом. Если Android отклоняет установку, сохраните старое приложение и его данные.")
label("Как попробовать на учебном рейсе")
para("Откройте «Текущий рейс» → «Загрузить файл» и выберите Elite-0.160.0-London.zip без распаковки. В учебной копии вы в Лондоне на Cobra Mk III. На счету 5 млн кредитов, оба бака полны.")
para("Для начала расследования откройте «Особые операции» → «Тёрнер» → «Взять письмо».", color=TEAL)

page("Полёт и бой", "Гравитация и рейдеры")
label("Включение режима DOS")
para("В 119 системах с исходными таблицами масс откройте на карте системы «Траектория». Нажмите кнопку выбора поля до появления «Поле: DOS». Отключите стабилизацию, уберите тягу и отпустите тормоз. Ранее выбранный режим сохранится при обновлении.")
label("Как проверяли полёт")
para("На первом пролёте Земля — Луна сравнили выбор главного тела по правилу F606. Совпали все 301 отсчёт. Во втором пролёте расчёт дал смену тела через 8,856 с, по замерам с шагом в десятую секунды она видна на 8,9 с.")
para("У Quena A для ускорений ×1, ×4 и ×16 действует один шаг 1/16 с. Изменение самого шага, как в отдельном эксперименте с формулами DOS, дало разницу до 0,424 м за 16 с. Масштаб системы в игре адаптирован.", color=SOFT)
label("Что делает рейдер")
para("В конвоях исторических систем рейдер учитывает скорость цели, время полёта ракеты и препятствия. После пуска с подвески снимается одна ракета. Если ракеты кончились, противник продолжает стрелять лазером.")
para("После попадания при остатке корпуса до 32% рейдер может отступить. Повторный вход в бой и загрузка ZIP в том же рейде сохраняют расход боеприпасов. Новый вылет получает своё оснащение.")
label("Границы проверки", True)
para("Эта тактика применяется в конкретных встречах с конвоями. Для пиратских портов и отдельных заданий действуют собственные правила.")

page("Верфь и оснащение", "Что можно установить")
picture("equipment")
label("Сервис → Верфь → DOS → Оснащение")
para("В таблице 66 записей. У 65 есть игровое применение. Строка №13, New Equipment 4, остаётся резервной. Доступность зависит от корпуса, свободной массы, подвесок и задания.")
para("Верхняя и нижняя турели, кормовое и носовое орудия имеют отдельные крепления. Проверены направления выстрела, нагрев, поломки и ремонт. Добавлены мины, автоматическая РЭБ и защита живого груза.")
label("Ангар и спасение")
para("Fighter Launch Device занимает 100 т. Ангар для Stowmaster доступен на Griffin Carrier и Turner Class. Сопровождение и спасение работают автоматически. Самостоятельного полёта на аварийном истребителе пока нет.")
para("Цены, урон, дальность, ассортимент верфи и часть правил радиоэлектронной борьбы отличаются от DOS.", color=SOFT)

page("Сюжет и газеты", "Экспедиция Тёрнера")
label("Как найти статью")
para("В журнале выберите «Новости» и издание с действующей подпиской. Откройте «Архив DOS» → «Сюжет · спойлеры». Введите №391. Для сравнения нажмите EN, для возврата к переводу — РУС.")
picture("press")
para("Оба языка доступны в выбранном архиве. Вручную проверены 656 заголовков и 468 писем и реплик. Целиком переведены вручную 24 статьи. В остальных 632 статьях использован машинный перевод, возможны неточности.", 11.5)
label("Перед обменом корабля", True)
para("В New Rossyth действие «Взять Quest» заменяет ваш корабль и его вооружение. Сохраните копию рейса. В кампании 34 состояния и 7 финалов. Если после взлёта с Hotice 1 пропадёт вакцина, проверьте перехватчик INRA и подберите груз после боя.")
para("Окно в 48 часов и бак Quest на 240 единиц выбраны для этой версии. На проверенном пути туда и обратно потребовалось 190 единиц за 30 прыжков.", 11.5, SOFT)

page("Сохранения и проверка", "Как перенести рейс")
label("Файл Commander версии 0x11")
para("При импорте выберите корпус «Из DOS». В свободном полёте игра проверяет привязку к телу, его массу, координаты и запас высоты. При надёжном совпадении переносит положение и скорость относительно тела. Прежний автопилот не включается сам.")
para("Если данных недостаточно или кораблю грозит столкновение, используется безопасная точка входа. Для полной таблицы рынков сверяются номера объектов и типы портов. Остатки ограничены 96 т на товар.")
para("Проверены синтетические записи Commander. Для подтверждения переноса нужен настоящий файл из полёта. Полного восстановления всех целей миссий, движения NPC и состояния мира DOS пока нет.", color=ORANGE)
src, apk, upgrade = read("source-checks"), read("apk-checks"), read("upgrade")
assert not src["failures"] and not apk["failures"] and upgrade["status"] == "verified"
label("Проверки 0.160.0")
para(f'В {len(src["suites"])} наборах для исходников прошли {count(src["assertions"])} проверки. В {len(apk["suites"])} наборах для ресурсов APK прошла {count(apk["assertions"])} проверка. Часть сценариев совпадает. При обновлении с 0.159.0 проверено {upgrade["verified_old_files"]} файлов.')
label("Проверка на телефоне", True)
para("В облаке запускались ресурсы APK через Godot под Linux. Установку, обновление, сенсорное управление, возврат из фона, FPS и нагрев на Galaxy S23 Ultra ещё предстоит проверить.")
para("При ошибке откройте «Отчёт», сохраните ZIP и приложите его к сообщению с описанием последнего действия.", color=TEAL)
print(f"Page {number} ends at {y:.1f}")
assert number == 5 and y <= H - 31
pdf.save()
