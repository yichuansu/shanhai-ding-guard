"""每只异兽的剪纸配方：按《山海经》原文的形貌，用 kit 的部件组合。毕方单独在 bifang.py。

每个函数返回 512×512 画布内的 SVG 片段，朝右、脚底在下方。
"""
from kit import (Colors, HI, INK, SOFT, chevrons, ellipse, eye, fin, flame, group, head_ape, head_bird,
                 head_boar, head_deer, head_fox, head_horse, head_ox, head_snake, human_face, leg, line,
                 quadruped, scales, shape, spiral, stripes, tail_bushy, tail_snake, tail_tuft, tube, tube_marks, wing)


def dangkang():
    """状如豚而有牙，其鸣自叫，见则天下大穰。"""
    c = Colors("tu")
    back, body, front = quadruped(c, cx=240, cy=330, rx=125, ry=66, leg_len=88, leg_w=14, hump=0.25)
    out = back + tube([(118, 300), (96, 282), (104, 266), (118, 274)], [5, 4, 3], c.dark) + body + front
    out += chevrons(180, 290, 3, 10, 26, vertical=False) + scales(170, 330, 4, 2, 9)
    for x in range(160, 300, 16):
        out += shape(f"M{x},{278 - (x - 160) * 0.05:.1f} l6,-16 l6,14 Z", c.dark, 3.5)
    out += head_boar(372, 300, 1.15, c)
    # 稻穗：大穰
    out += line("M88,470 q6,-40 22,-60", SOFT, 4) + line("M100,436 l12,-6 M104,424 l12,-6 M110,412 l10,-8", c.light, 4)
    return out


def lili():
    """状如豚，有距，其音如狗吠，见则其县多土功。"""
    c = Colors("tu")
    back, body, front = quadruped(c, cx=245, cy=320, rx=120, ry=64, leg_len=96, leg_w=15, hump=0.4, body_fill=c.dark)
    out = back + body + front
    for x in (176, 330):
        out += shape(f"M{x},{410} l-18,-6 l14,14 Z", HI, 4)
    out += scales(170, 300, 4, 3, 10, c.light)
    out += group(head_boar(0, 0, 1.1, c, tusk=True), "translate(372,330) rotate(18)")
    out += line("M380,470 l20,-14 M396,472 l24,-6 M360,474 l14,-16", c.light, 6)
    return out


def fuzhu():
    """状如白鹿而四角，见则其邑大水。"""
    c = Colors("shui")
    back, body, front = quadruped(c, cx=236, cy=318, rx=106, ry=48, leg_len=140, leg_w=10)
    out = back + tube([(140, 300), (118, 286), (122, 270)], [6, 5, 3], c.light) + body + front
    out += tube([(318, 300), (336, 250), (350, 222)], [24, 20, 16], c.base) + tube_marks([(318, 300), (336, 250), (350, 222)], [24, 20, 16], "chevron", 5)
    for (x, y) in [(190, 312), (226, 300), (262, 318), (210, 336)]:
        out += spiral(x, y, 7, c.light)
    out += head_deer(346, 214, 1.15, c, antlers=4)
    out += line("M60,482 q30,-10 60,0 t60,0", c.light, 5) + line("M300,486 q30,-10 60,0 t60,0", c.light, 5)
    return out


def huashe():
    """人面而豺身，鸟翼而蛇行，其音如叱呼，见则其邑大水。"""
    c = Colors("shui")
    tail = [(196, 330), (130, 380), (70, 440), (150, 470), (250, 462)]
    out = tail_snake(tail, 1.3, c)
    out += wing(250, 268, 1.0, c, 5, -30)
    out += shape("M190,320 C190,270 260,248 320,262 C360,272 368,312 344,340 C310,372 230,372 190,320 Z", c.base)
    out += leg(300, 340, 110, 13, c.base, -6, "claw") + leg(326, 334, 110, 13, c.dark, 6, "claw")
    out += chevrons(240, 300, 3, 9, 22, vertical=False)
    out += tube([(326, 284), (356, 240)], [26, 22], c.base)
    out += human_face(368, 214, 34, c)
    out += line("M60,486 q30,-12 60,0 t60,0 t60,0", c.light, 5)
    return out


def wenyao():
    """状如鲤鱼，鱼身而鸟翼，苍文而白首赤喙，见则天下大穰。"""
    c = Colors("shui", "huo")
    body = [(120, 330), (200, 300), (300, 292), (370, 304)]
    out = shape("M110,330 L50,272 L70,330 L48,392 Z", c.dark)
    out += wing(250, 288, 1.1, c, 5, -20)
    out += tube(body, [20, 46, 50, 36], c.base) + tube_marks(body, [20, 46, 50, 36], "scale", 3)
    out += shape("M340,280 C372,270 400,284 404,304 C400,322 376,334 344,328 Z", HI)
    out += shape("M398,296 L432,304 L398,314 Z", c.abase, 4.5)
    out += eye(374, 296, 0.9)
    out += fin(250, 336, 0.7, c, 110)
    out += line("M160,470 q40,-16 80,0 t80,0", c.light, 5)
    return out


def jingwei():
    """状如乌，文首，白喙，赤足……常衔西山之木石，以堙于东海。"""
    c = Colors("mu", "huo")
    out = shape("M150,300 L60,262 L74,300 L58,340 Z", c.dark)
    out += leg(250, 360, 92, 7, c.abase, 6, "claw") + leg(282, 356, 92, 7, c.adark, -4, "claw")
    out += shape("M140,300 C170,250 250,236 300,250 C350,262 352,320 320,350 C280,384 190,370 140,300 Z", c.base)
    out += wing(250, 292, 0.9, c, 5, 10)
    out += head_bird(330, 232, 1.2, c, beak="short")
    out += chevrons(320, 210, 2, 7, 10, vertical=False)
    out += line("M378,236 L440,214", INK, 9) + line("M378,236 L440,214", c.dark, 5) + line("M412,224 l10,-14 M426,218 l12,4", INK, 4)
    out += line("M380,486 q30,-10 60,0", c.light, 5)
    return out


def mingshe():
    """状如蛇而四翼，其音如磬，见则其邑大旱。"""
    c = Colors("jin")
    coil = [(110, 450), (230, 470), (330, 440), (300, 380), (200, 380), (230, 320), (320, 290), (360, 230)]
    out = wing(230, 400, 1.0, c, 4, -10) + wing(260, 320, 1.0, c, 4, -40)
    out += tail_snake(coil, 1.6, c, marks="band")
    out += group(head_snake(0, 0, 1.4, c), "translate(358,224) rotate(-15)")
    out += spiral(420, 150, 12, SOFT) + spiral(444, 186, 8, SOFT)
    return out


def zhuyan():
    """状如猿，而白首赤足，见则大兵。"""
    c = Colors("jin", "huo")
    out = tube([(200, 380), (140, 360), (120, 300)], [8, 6, 4], c.dark)
    out += leg(222, 390, 80, 16, c.dark, 10, "paw") + leg(282, 390, 80, 16, c.base, -6, "paw")
    out += ellipse(232, 474, 26, 12, c.abase) + ellipse(290, 474, 26, 12, c.abase)
    out += shape("M200,260 C200,214 300,206 320,250 C340,300 320,392 260,400 C210,404 196,340 200,260 Z", c.base)
    out += scales(226, 280, 3, 3, 9, c.light)
    out += tube([(300, 260), (350, 300), (380, 360)], [16, 13, 11], c.base) + ellipse(384, 370, 16, 12, c.abase)
    out += tube([(220, 262), (190, 320), (186, 380)], [15, 12, 10], c.dark)
    out += head_ape(296, 214, 1.3, c)
    out += line("M386,350 L420,240", INK, 10) + line("M386,350 L420,240", c.light, 5) + shape("M412,232 l16,-30 l6,34 Z", HI, 4)
    return out


def xiangliu():
    """共工之臣曰相柳氏，九首，以食于九山。"""
    c = Colors("shui")
    out = tail_snake([(40, 470), (160, 486), (300, 470), (380, 440), (330, 400), (230, 410)], 2.2, c)
    out += ellipse(250, 400, 90, 48, c.base)
    heads = [(130, 150), (180, 100), (240, 80), (300, 90), (360, 120), (410, 170), (150, 240), (420, 250), (300, 190)]
    for i, (hx, hy) in enumerate(heads):
        neck = [(250, 380), ((250 + hx) / 2 + (20 if i % 2 else -20), (380 + hy) / 2), (hx, hy + 20)]
        out += tube(neck, [20, 13, 11], c.base if i % 2 else c.dark) + tube_marks(neck, [20, 13, 11], "chevron", 6)
    for (hx, hy) in heads:
        out += head_snake(hx - 10, hy, 0.75, c)
    out += scales(190, 384, 5, 2, 10, c.light)
    return out


def lingling():
    """状如牛而虎文，其音如钦，见则天下大水。"""
    c = Colors("shui")
    back, body, front = quadruped(c, cx=240, cy=318, rx=128, ry=68, leg_len=100, leg_w=16, hump=0.3)
    out = back + tail_tuft(116, 300, 1.1, c) + body + front
    out += stripes(150, 300, 330, 300, 6, 70, INK, 8)
    out += head_ox(372, 288, 1.2, c)
    out += line("M60,486 q30,-10 60,0 t60,0", c.light, 5)
    return out


def zhuru():
    """状如狐而鱼翼，其名自叫，见则其国有恐。"""
    c = Colors("huo")
    back, body, front = quadruped(c, cx=240, cy=340, rx=110, ry=50, leg_len=100, leg_w=10, foot="paw")
    out = back + tail_bushy(136, 330, 1.1, c) + body + front
    out += fin(250, 296, 1.0, c, -20)
    out += chevrons(200, 330, 3, 8, 24, vertical=False)
    out += head_fox(346, 296, 1.15, c)
    return out


def bibi():
    """状如狐而有翼，其音如鸿雁，见则天下大旱。"""
    c = Colors("huo")
    back, body, front = quadruped(c, cx=240, cy=346, rx=110, ry=50, leg_len=96, leg_w=10, foot="paw")
    out = back + tail_bushy(136, 336, 1.15, c) + body
    out += wing(250, 304, 1.15, c, 6, -30) + front
    out += head_fox(346, 302, 1.15, c)
    for x in (100, 170, 380):
        out += line(f"M{x},488 l12,-10 l8,8 l14,-12", SOFT, 3.5)
    return out


def lihu():
    """状如鸳鸯而人足，其鸣自訆，见则其国多土功。"""
    c = Colors("tu")
    out = shape("M150,290 L90,262 L96,300 Z", c.dark)
    for lx, col in ((236, c.dark), (276, c.base)):
        out += tube([(lx, 340), (lx + 4, 400), (lx, 450)], [11, 9, 8], col)
        out += shape(f"M{lx - 10},446 L{lx + 26},446 C{lx + 36},450 {lx + 36},464 {lx + 26},466 L{lx - 12},466 Z", HI, 4.5)
        out += line(f"M{lx + 10},458 l0,6 M{lx + 18},458 l0,6 M{lx + 26},456 l0,6", INK, 2.5)
    out += shape("M136,300 C160,248 250,236 304,252 C350,266 350,326 312,352 C270,380 180,366 136,300 Z", c.base)
    out += wing(242, 292, 0.85, c, 5, 15)
    out += shape("M260,250 L246,214 L276,244 Z", c.light, 4)
    out += tube([(304, 270), (330, 230)], [20, 17], c.base)
    out += head_bird(338, 208, 1.1, c, beak="duck", crest=True)
    return out


def jiegou():
    """状如凫而鼠尾，善登木，见则其国多疫。"""
    c = Colors("mu")
    out = line("M40,470 Q260,440 470,460", INK, 16) + line("M40,470 Q260,440 470,460", c.dark, 9)
    out += tube([(150, 320), (90, 360), (60, 420), (80, 456)], [7, 5, 3, 2], c.light)
    out += leg(240, 360, 70, 7, c.dark, 4, "claw") + leg(272, 360, 70, 7, c.dark, -4, "claw")
    out += shape("M140,310 C170,262 250,252 300,266 C344,280 340,340 302,362 C260,384 176,370 140,310 Z", c.base)
    out += wing(236, 304, 0.8, c, 5, 15)
    out += head_bird(326, 250, 1.1, c, beak="duck")
    for (x, y) in [(400, 330), (424, 300), (390, 290)]:
        out += f'<circle cx="{x}" cy="{y}" r="5" fill="{c.light}" stroke="{INK}" stroke-width="3"/>'
    return out


def heyu():
    """状如彘而人面，黄身而赤尾……食人，亦食虫蛇，见则天下大水。"""
    c = Colors("shui", "huo")
    back, body, front = quadruped(c, cx=240, cy=330, rx=124, ry=64, leg_len=92, leg_w=14, hump=0.2)
    out = back + tube([(118, 310), (80, 290), (60, 300)], [7, 6, 4], c.abase) + body + front
    out += scales(170, 304, 5, 2, 10, c.light)
    out += human_face(374, 290, 40, c)
    out += tube([(80, 470), (130, 450), (170, 476)], [6, 5, 3], c.light)
    return out


def youyou():
    """状如马而羊目，四角，牛尾，其音如獆狗，见则其国多狡客。"""
    c = Colors("jin")
    back, body, front = quadruped(c, cx=236, cy=320, rx=118, ry=54, leg_len=124, leg_w=11)
    out = back + tail_tuft(120, 300, 1.1, c, 100, 140) + body + front
    out += tube([(314, 300), (340, 250), (356, 224)], [26, 22, 18], c.base)
    out += line("M318,262 l-10,-24 M326,250 l-10,-24 M334,238 l-10,-24", c.dark, 5)
    out += head_horse(352, 214, 1.05, c, horns=4, goat_eye=True)
    return out


def longzhi():
    """状如狐，而九尾、九首、虎爪，名曰蠪蛭，其音如婴儿，是食人。"""
    c = Colors("mu")
    back, body, front = quadruped(c, cx=250, cy=350, rx=110, ry=52, leg_len=96, leg_w=11, foot="claw")
    tails = ""
    for i in range(9):
        tails += tail_bushy(146, 340, 0.85, c, 160 + i * 14, 110, c.base if i % 2 else c.dark)
    out = back + tails + body + front
    for i, (hx, hy) in enumerate([(300, 230), (330, 210), (370, 230), (310, 270)]):
        out += head_fox(hx, hy, 0.7, c, c.dark if i % 2 else c.base)
    out += head_fox(350, 290, 1.05, c)
    return out


def fei():
    """状如牛而白首，一目而蛇尾，行水则竭，行草则死，见则天下大疫。"""
    c = Colors("jin")
    back, body, front = quadruped(c, cx=240, cy=320, rx=132, ry=72, leg_len=100, leg_w=17, hump=0.35, body_fill=c.dark)
    out = back + tail_snake([(116, 310), (70, 280), (50, 230), (80, 200)], 1.0, c, c.dark, "band") + body + front
    out += scales(160, 296, 6, 3, 11, c.base)
    out += head_ox(376, 286, 1.25, c, horns=True, one_eye=True, fill=HI)
    for x in (110, 160, 300, 360, 420):
        out += line(f"M{x},488 q-6,-24 -20,-30 M{x},488 q6,-20 18,-24", SOFT, 3.5)
    return out


def fenghuang():
    """状如鸡，五采而文，名曰凤皇……自歌自舞，见则天下安宁。"""
    c = Colors("huo", "tu")
    out = ""
    for i, (ex, ey) in enumerate([(40, 200), (30, 280), (60, 360), (110, 420)]):
        pts = [(200, 300), (140 - i * 10, 280 - (3 - i) * 20), (ex, ey)]
        out += tube(pts, [14, 18, 6], c.abase if i % 2 else c.base) + tube_marks(pts, [14, 18, 6], "chevron", 5)
        out += flame(ex, ey + 12, 0.35, -110, c.alight, sw=4)
    out += leg(258, 360, 96, 8, c.adark, 6, "claw") + leg(290, 356, 96, 8, c.dark, -4, "claw")
    out += shape("M180,300 C210,250 280,240 320,256 C360,272 358,330 322,356 C280,384 210,370 180,300 Z", c.base)
    out += wing(260, 280, 1.2, c, 6, -50, c.adark, c.abase)
    out += tube([(318, 276), (342, 220)], [22, 18], c.base) + chevrons(330, 236, 2, 7, 14)
    out += head_bird(346, 200, 1.15, c, beak="short", crest=True)
    out += shape("M354,222 C350,240 360,252 370,244 Z", c.abase, 4)
    return out


def yinglong():
    """应龙处南极，杀蚩尤与夸父……旱而为应龙之状，乃得大雨。"""
    c = Colors("shui")
    body = [(60, 420), (160, 470), (270, 440), (300, 360), (360, 300), (400, 250)]
    out = wing(260, 330, 1.35, c, 6, -40)
    out += leg(170, 450, 40, 10, c.dark, 6, "claw") + leg(250, 440, 40, 10, c.dark, -6, "claw")
    out += tube(body, [8, 30, 34, 30, 24, 20], c.base) + tube_marks(body, [8, 30, 34, 30, 24, 20], "scale", 3)
    out += leg(320, 340, 50, 10, c.base, -6, "claw")
    out += line("M386,232 C380,200 396,180 410,170", INK, 9) + line("M386,232 C380,200 396,180 410,170", HI, 4)
    out += group(head_snake(0, 0, 1.4, c), "translate(398,244) rotate(-10)")
    out += line("M454,252 q30,10 40,40 M450,262 q20,24 16,50", INK, 3)
    for x in (380, 420, 460):
        out += line(f"M{x},120 l-8,24 M{x + 14},130 l-8,24", SOFT, 3)
    return out


def bo():
    """状如马而白身黑尾，一角，虎牙爪，音如鼓音，是食虎豹，可以御兵。"""
    c = Colors("jin")
    back, body, front = quadruped(c, cx=236, cy=316, rx=120, ry=56, leg_len=126, leg_w=12, foot="claw", body_fill=HI)
    out = back + tube([(118, 296), (80, 300), (64, 360), (76, 400)], [10, 12, 10, 6], INK) + body + front
    out += tube([(316, 296), (340, 244), (356, 220)], [28, 24, 20], HI)
    out += line("M322,256 l-14,-22 M330,244 l-14,-22 M338,232 l-14,-22", INK, 6)
    out += head_horse(352, 212, 1.1, c, unicorn=True, fill=HI)
    out += shape("M408,236 l4,14 l6,-12 Z M420,238 l4,12 l5,-11 Z", HI, 3)
    return out


def kui():
    """状如牛，苍身而无角，一足……其光如日月，其声如雷，其名曰夔。"""
    c = Colors("tu")
    out = ""
    for i in range(12):
        import math
        a = math.radians(i * 30)
        out += line(f"M{250 + math.cos(a) * 150:.0f},{280 + math.sin(a) * 150:.0f} L{250 + math.cos(a) * 190:.0f},{280 + math.sin(a) * 190:.0f}", c.light, 6)
    out += tube([(250, 340), (256, 410), (248, 460)], [26, 22, 20], c.dark)
    out += shape("M218,456 L290,456 L298,482 L210,482 Z", INK, 3)
    out += shape("M130,300 C130,240 220,220 300,232 C360,242 380,300 350,340 C310,384 160,380 130,300 Z", c.base)
    out += tail_tuft(136, 290, 1.0, c)
    out += spiral(200, 290, 12, c.light) + spiral(250, 306, 12, c.light) + spiral(300, 286, 12, c.light)
    out += head_ox(378, 262, 1.2, c, horns=False)
    out += line("M430,180 l-20,30 l16,0 l-18,34", INK, 6) + line("M430,180 l-20,30 l16,0 l-18,34", c.alight, 3)
    return out


def goumang():
    """东方句芒，鸟身人面，乘两龙。"""
    c = Colors("mu")
    out = ""
    for k, yy in enumerate((440, 470)):
        dragon = [(60 + k * 30, yy), (180, yy - 26), (300, yy + 10), (400 - k * 20, yy - 24)]
        out += tube(dragon, [6, 18, 16, 10], c.dark if k else c.base) + tube_marks(dragon, [6, 18, 16, 10], "scale", 3)
        out += group(head_snake(0, 0, 0.9, c), f"translate({400 - k * 20},{yy - 30})")
    rider = shape("M150,250 L70,220 L82,262 L66,300 Z", c.dark)
    rider += shape("M140,260 C170,210 260,200 300,218 C340,236 340,300 304,330 C262,362 180,350 140,260 Z", c.base)
    rider += wing(236, 248, 0.95, c, 6, 0)
    rider += tube([(300, 236), (326, 196)], [22, 18], c.base)
    rider += human_face(342, 170, 34, c)
    rider += leg(230, 330, 60, 7, c.dark, 4, "claw") + leg(262, 326, 60, 7, c.dark, -4, "claw")
    out += group(rider, "translate(0,40)")
    for (lx, ly) in [(110, 160), (420, 300), (440, 120)]:
        out += shape(f"M{lx},{ly} q14,-20 28,0 q-14,20 -28,0 Z", c.light, 3.5)
    return out


def tianwu():
    """朝阳之谷，神曰天吴，是为水伯……八首人面，八足八尾，皆青黄。"""
    c = Colors("shui", "tu")
    back, body, front = quadruped(c, cx=240, cy=346, rx=124, ry=60, leg_len=90, leg_w=12, foot="paw")
    tails = ""
    for i in range(8):
        tails += tail_bushy(130, 336, 0.7, c, 165 + i * 14, 100, c.abase if i % 2 else c.base)
    out = back + tails + body + front
    out += stripes(160, 330, 320, 330, 5, 60, c.abase, 7)
    heads = [(270, 214), (312, 188), (356, 190), (396, 216), (292, 256), (336, 236), (378, 262), (414, 296)]
    for hx, hy in heads:
        out += tube([(330, 320), ((330 + hx) / 2, (320 + hy) / 2 + 6), (hx, hy + 16)], [16, 11, 9], c.base)
    for hx, hy in heads:
        out += human_face(hx, hy, 22, c)
    return out


def dingsha(element):
    """九鼎崩裂时溢出的浊气：一团向上翻卷的烟，两个空洞的眼，尾部打旋。"""
    c = Colors(element)
    out = shape("M196,470 C150,452 160,404 196,410 C178,370 188,316 228,290 C272,262 336,276 350,330 "
                "C362,376 336,412 304,432 C326,444 344,462 334,484 C304,474 280,466 258,470 C238,484 212,482 196,470 Z", c.base)
    out += shape("M232,300 C246,262 300,250 320,280 C300,272 268,276 250,300 Z", c.light, 4)
    out += spiral(206, 444, 14, c.light) + spiral(300, 452, 10, c.dark)
    # 斜吊的空洞眼、锯齿嘴：浊气是凶物
    out += shape("M244,334 L282,344 L276,360 C262,362 250,352 244,334 Z", INK, 3)
    out += shape("M324,336 L292,346 L298,360 C310,362 320,352 324,336 Z", INK, 3)
    out += line("M254,392 l10,-10 l10,12 l10,-12 l10,12 l10,-10", INK, 4)
    out += line("M176,384 l-16,-14 M168,410 l-20,-4", c.dark, 4)
    return out


## 用了点缀五行的异兽（处理脚本压色板时要保留这些颜色）。
ACCENTS = {"wenyao": "huo", "jingwei": "huo", "zhuyan": "huo", "heyu": "huo", "fenghuang": "tu", "tianwu": "tu"}

BEASTS = {
    "dangkang": dangkang, "lili": lili, "fuzhu": fuzhu, "huashe": huashe, "wenyao": wenyao, "jingwei": jingwei,
    "mingshe": mingshe, "zhuyan": zhuyan, "xiangliu": xiangliu, "lingling": lingling, "zhuru": zhuru, "bibi": bibi,
    "lihu": lihu, "jiegou": jiegou, "heyu": heyu, "youyou": youyou, "longzhi": longzhi, "fei": fei,
    "fenghuang": fenghuang, "yinglong": yinglong, "bo": bo, "kui": kui, "goumang": goumang, "tianwu": tianwu,
    "dingsha_tu": lambda: dingsha("tu"), "dingsha_shui": lambda: dingsha("shui"), "dingsha_huo": lambda: dingsha("huo"),
    "dingsha_mu": lambda: dingsha("mu"), "dingsha_jin": lambda: dingsha("jin"),
}


def ding():
    """铜鼎：三足双耳，鼎腹一圈饕餮纹（以夔龙、云雷纹简化），青铜色加铜绿。"""
    from kit import f
    bronze, bronze_dark, bronze_light, patina = "#9c6a27", "#6d5a3a", "#c9a25a", "#2f7d6d"
    out = ""
    for lx, tilt in ((170, -8), (256, 0), (342, 8)):
        out += shape(f"M{lx - 18},{360} L{lx + 18},{360} L{lx + 12 + tilt},{470} C{lx + 10 + tilt},{482} {lx - 10 + tilt},{482} {lx - 12 + tilt},{470} Z", bronze_dark)
        out += shape(f"M{lx - 22 + tilt},{462} L{lx + 22 + tilt},{462} L{lx + 18 + tilt},{484} L{lx - 18 + tilt},{484} Z", bronze, 4)
    for ex in (150, 362):
        out += shape(f"M{ex - 22},{196} L{ex - 22},{130} L{ex + 22},{130} L{ex + 22},{196} L{ex + 10},{196} L{ex + 10},{144} L{ex - 10},{144} L{ex - 10},{196} Z", bronze)
    out += shape("M110,200 L402,200 L392,226 L120,226 Z", bronze_light)
    out += shape("M120,224 C112,300 150,372 256,378 C362,372 400,300 392,224 Z", bronze)
    out += shape("M128,250 L384,250 L376,300 L136,300 Z", bronze_dark, 4)
    # 饕餮纹：正中一对大眼加卷云
    out += ellipse(226, 274, 14, 10, bronze_light, sw=3.5) + ellipse(286, 274, 14, 10, bronze_light, sw=3.5)
    out += f'<circle cx="226" cy="274" r="4" fill="{INK}"/><circle cx="286" cy="274" r="4" fill="{INK}"/>'
    out += line("M256,256 L256,296 M244,260 L256,268 L268,260", bronze_light, 3.5)
    for sx in (160, 196, 316, 352):
        out += spiral(sx, 274, 9, bronze_light)
    # 云雷纹：鼎沿下一圈回纹
    for x in range(132, 380, 24):
        out += line(f"M{x},{214} l0,-6 l14,0 l0,8 l-8,0", bronze_dark, 2.5)
    # 铜绿斑
    for (px, py, r) in ((168, 330, 12), (330, 340, 9), (250, 352, 7), (360, 236, 6)):
        out += f'<ellipse cx="{px}" cy="{py}" rx="{r * 1.4:.0f}" ry="{r}" fill="{patina}" opacity="0.8"/>'
    out += line("M150,320 C200,350 300,352 360,322", bronze_light, 3)
    return out
