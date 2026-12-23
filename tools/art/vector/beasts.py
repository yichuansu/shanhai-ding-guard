"""每只异兽的古籍刻本矢量配方（作为尚未替换 AI 刻本原画的异兽的高品质绘制方案）。

说明：
  - 所有悬浮在脚底/身侧的脏线条（孤立波浪、孤立枯草、太阳射线、悬浮圆点）已全部清除；
  - 5 只鼎煞重做为商周青铜饕餮云气煞灵，与明清刻本异兽气质高度统一；
  - 已有 art_src/beasts/<id>/raw.jpg（大师级 AI 刻本原画）的异兽会被 render_all.py 自动保留不覆盖。
"""
import math
from kit import (Colors, HI, INK, SOFT, chevrons, ellipse, eye, fill_only, fin, flame, fur_strokes, group, head_ape,
                 head_bird, head_boar, head_deer, head_fox, head_horse, head_ox, head_snake, human_face, leg, line,
                 quadruped, scales, shape, spiral, stripes, tail_bushy, tail_snake, tail_tuft, tube, tube_marks, wing)


def dangkang():
    """状如豚而有牙，其鸣自叫，见则天下大穰。"""
    c = Colors("tu")
    back, body, front = quadruped(c, cx=240, cy=330, rx=125, ry=66, leg_len=88, leg_w=14, hump=0.25)
    out = back + tube([(118, 300), (96, 282), (104, 266), (118, 274)], [5, 4, 3], c.dark) + body + front
    out += chevrons(180, 290, 3, 9, 24, vertical=False, color=INK) + scales(170, 330, 4, 2, 9, INK)
    for x in range(160, 300, 16):
        out += shape(f"M{x},{278 - (x - 160) * 0.05:.1f} l6,-15 l6,13 Z", c.dark, 2.8)
    out += head_boar(372, 300, 1.15, c)
    return out


def lili():
    """状如豚，有距，其音如狗吠，见则其县多土功。"""
    c = Colors("tu")
    back, body, front = quadruped(c, cx=245, cy=320, rx=120, ry=64, leg_len=96, leg_w=15, hump=0.4, body_fill=c.dark)
    out = back + body + front
    for x in (176, 330):
        out += shape(f"M{x},{410} l-18,-6 l14,14 Z", HI, 3.2)
    out += scales(170, 300, 4, 3, 10, c.light)
    out += group(head_boar(0, 0, 1.1, c, tusk=True), "translate(372,330) rotate(18)")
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
    return out


def wenyao():
    """状如鲤鱼，鱼身而鸟翼，苍文而白首赤喙，见则天下大穰。"""
    c = Colors("shui", "huo")
    body = [(120, 330), (200, 300), (300, 292), (370, 304)]
    out = shape("M110,330 L50,272 L70,330 L48,392 Z", c.dark)
    out += wing(250, 288, 1.1, c, 5, -20)
    out += tube(body, [20, 46, 50, 36], c.base) + tube_marks(body, [20, 46, 50, 36], "scale", 3)
    out += shape("M340,280 C372,270 400,284 404,304 C400,322 376,334 344,328 Z", HI)
    out += shape("M398,296 L432,304 L398,314 Z", c.abase, 3.6)
    out += eye(374, 296, 0.9)
    out += fin(250, 336, 0.7, c, 110)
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
    out += line("M378,236 L440,214", INK, 7) + line("M378,236 L440,214", c.dark, 3.5) + line("M412,224 l10,-14 M426,218 l12,4", INK, 3)
    return out


def mingshe():
    """状如蛇而四翼，其音如磬，见则其邑大旱。"""
    c = Colors("jin")
    coil = [(96, 446), (222, 474), (338, 438), (304, 372), (194, 368), (226, 304), (324, 276), (366, 210)]
    out = wing(230, 396, 1.05, c, 5, -14, c.dark, c.base) + wing(246, 316, 1.15, c, 6, -42, c.dark, c.light)
    out += wing(276, 368, 0.85, c, 4, 8, c.dark, c.base) + wing(296, 292, 0.92, c, 5, -24, c.dark, c.light)
    out += tail_snake(coil, 1.65, c, c.light, marks="scale")
    out += tube_marks(coil, [24, 18, 8], "band", 5, c.dark, 2.0)
    out += group(head_snake(0, 0, 1.38, c, fill=HI), "translate(362,206) rotate(-14)")
    return out


def zhuyan():
    """状如猿，而白首赤足，见则大兵。"""
    c = Colors("jin", "huo")
    # 战猿长尾与精悍双腿、朱红赤足
    out = tube([(200, 378), (138, 356), (112, 290), (128, 256)], [8, 6, 4.5, 3], c.dark)
    out += leg(222, 386, 82, 16, c.dark, 10, "paw") + leg(284, 386, 82, 16, c.base, -6, "paw")
    out += shape("M196,462 C214,454 246,458 256,472 C244,484 206,484 196,468 Z", c.abase, 3.6)
    out += shape("M264,462 C284,454 316,458 324,472 C312,484 274,484 264,468 Z", c.abase, 3.6)
    # 宽厚躯干与胸毛刻纹
    out += shape("M198,256 C202,208 298,202 322,248 C342,298 322,390 260,398 C208,402 192,338 198,256 Z", c.base)
    out += fill_only("M226,260 C252,254 286,262 296,306 C298,354 272,382 246,376 C220,368 214,306 226,260 Z", c.light, 0.72)
    out += fur_strokes(216, 266, 92, 104, 14, INK)
    # 强健战臂与青铜古戈
    out += tube([(302, 256), (350, 298), (382, 356)], [16, 13, 10], c.base) + ellipse(384, 364, 15, 11, c.abase, sw=3.6)
    out += tube([(218, 262), (188, 322), (186, 380)], [15, 12, 9.5], c.dark)
    out += head_ape(294, 206, 1.32, c)
    # 青铜戈矛
    out += line("M376,422 L422,196", INK, 8.5) + line("M376,422 L422,196", "#9c6a27", 4.2)
    out += shape("M412,216 L432,162 L440,220 Z", HI, 3.4)
    out += shape("M416,226 L458,236 L418,248 Z", "#c9a25a", 3.0)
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
    return out


def lingling():
    """状如牛而虎文，其音如钦，见则天下大水。"""
    c = Colors("shui")
    back, body, front = quadruped(c, cx=236, cy=318, rx=130, ry=68, leg_len=104, leg_w=16, hump=0.32)
    out = back + tail_tuft(110, 298, 1.15, c) + body + front
    # 苍水牛身加清晰墨蓝虎纹与背脊毛刺
    out += stripes(144, 304, 330, 302, 7, 74, c.dark, 7.0)
    out += stripes(156, 300, 322, 300, 6, 56, INK, 3.2)
    out += head_ox(372, 286, 1.22, c)
    return out


def zhuru():
    """状如狐而鱼翼，其名自叫，见则其国有恐。"""
    c = Colors("huo")
    back, body, front = quadruped(c, cx=238, cy=340, rx=110, ry=48, leg_len=102, leg_w=10, foot="paw")
    out = back + tail_bushy(134, 328, 1.15, c) + body + front
    out += fin(248, 294, 1.18, c, -24) + fin(216, 302, 0.85, c, -52)
    out += spiral(198, 334, 9, c.light, 2.2) + chevrons(218, 324, 3, 8, 22, vertical=False, color=INK)
    out += head_fox(346, 294, 1.18, c)
    return out


def bibi():
    """状如狐而有翼，其音如鸿雁，见则天下大旱。"""
    c = Colors("huo")
    back, body, front = quadruped(c, cx=238, cy=346, rx=110, ry=48, leg_len=98, leg_w=10, foot="paw")
    out = back + tail_bushy(134, 334, 1.2, c) + body
    out += wing(248, 302, 1.2, c, 6, -32) + front
    out += head_fox(346, 300, 1.18, c)
    return out


def lihu():
    """状如鸳鸯而人足，其鸣自訆，见则其国多土功。"""
    c = Colors("tu")
    out = shape("M150,292 L82,258 L94,296 L78,318 Z", c.dark)
    for lx, col in ((236, c.dark), (278, c.base)):
        out += tube([(lx, 338), (lx + 5, 396), (lx, 448)], [11, 9, 8], col)
        out += shape(f"M{lx - 10},446 L{lx + 28},446 C{lx + 38},450 {lx + 38},464 {lx + 28},466 L{lx - 12},466 Z", HI, 3.6)
        out += line(f"M{lx + 10},458 l0,6 M{lx + 18},458 l0,6 M{lx + 26},456 l0,6", INK, 2.0)
    out += shape("M134,300 C160,248 250,236 306,252 C350,266 350,326 312,352 C270,380 180,366 134,300 Z", c.base)
    out += fill_only("M166,312 Q242,366 322,330 Q268,376 174,344 Z", c.dark, 0.42)
    out += wing(244, 290, 0.92, c, 6, 12)
    # 鸳鸯思羽（帆状装饰羽）
    out += shape("M258,248 C246,216 254,202 276,222 L280,248 Z", c.light, 3.4)
    out += tube([(304, 270), (332, 228)], [20, 16], c.base)
    out += head_bird(340, 206, 1.12, c, beak="duck", crest=True)
    return out


def jiegou():
    """状如凫而鼠尾，善登木，见则其国多疫。"""
    c = Colors("mu")
    # 长而卷曲的鼠尾，无悬浮小圆点和横贯长棒
    out = tube([(146, 326), (92, 360), (62, 412), (76, 456), (112, 466)], [7.5, 5.5, 3.8, 2.8, 2.0], c.light)
    out += leg(238, 356, 98, 7.5, c.dark, 5, "claw") + leg(274, 354, 98, 7.5, c.dark, -4, "claw")
    out += shape("M138,308 C168,260 252,250 302,264 C346,278 342,338 304,360 C262,382 174,368 138,308 Z", c.base)
    out += fill_only("M166,320 Q238,368 312,338 Q266,378 176,348 Z", c.dark, 0.42)
    out += wing(236, 300, 0.9, c, 6, 12)
    out += head_bird(328, 248, 1.12, c, beak="duck", crest=False)
    out += chevrons(292, 272, 3, 7, 14, vertical=True, color=INK)
    return out


def heyu():
    """状如彘而人面，黄身而赤尾……见则天下大水。"""
    c = Colors("shui", "huo")
    back, body, front = quadruped(c, cx=236, cy=330, rx=124, ry=64, leg_len=94, leg_w=14, hump=0.22)
    out = back + tube([(114, 308), (74, 286), (56, 298)], [8, 6.5, 4.5], c.abase) + body + front
    out += scales(168, 304, 5, 2, 10, INK)
    out += human_face(372, 284, 42, c, beard=True)
    return out


def youyou():
    """状如马而羊目，四角，牛尾，其音如獆狗，见则其国多狡客。"""
    c = Colors("jin")
    back, body, front = quadruped(c, cx=234, cy=320, rx=118, ry=54, leg_len=126, leg_w=11)
    out = back + tail_tuft(118, 298, 1.18, c, 104, 138) + body + front
    out += tube([(312, 298), (338, 248), (356, 222)], [26, 22, 18], c.base)
    out += line("M314,264 l-14,-22 M322,252 l-14,-22 M330,240 l-14,-22 M338,228 l-12,-20", c.dark, 4.0)
    out += head_horse(352, 212, 1.08, c, horns=4, goat_eye=True)
    return out


def longzhi():
    """状如狐，而九尾、九首、虎爪，名曰蠪蛭，其音如婴儿，是食人。"""
    c = Colors("mu")
    back, body, front = quadruped(c, cx=246, cy=348, rx=112, ry=52, leg_len=98, leg_w=12, foot="claw")
    tails = ""
    for i in range(9):
        tails += tail_bushy(142, 336, 0.88, c, 156 + i * 14, 114, c.base if i % 2 else c.dark)
    out = back + tails + body + front
    # 扇形排布的多首狐头，颈项相连而非悬浮
    neck_heads = [(290, 224), (324, 198), (362, 206), (394, 232), (308, 260), (350, 250), (388, 272)]
    for i, (hx, hy) in enumerate(neck_heads):
        out += tube([(334, 326), ((334 + hx) / 2, (326 + hy) / 2), (hx, hy + 14)], [13, 9, 7], c.dark if i % 2 else c.base)
    for i, (hx, hy) in enumerate(neck_heads):
        out += head_fox(hx, hy, 0.62, c, c.dark if i % 2 else c.base)
    out += head_fox(356, 292, 1.02, c)
    return out


def fei():
    """状如牛而白首，一目而蛇尾，行水则竭，行草则死，见则天下大疫。"""
    c = Colors("jin")
    back, body, front = quadruped(c, cx=240, cy=318, rx=134, ry=74, leg_len=104, leg_w=17, hump=0.38, body_fill=c.dark)
    out = back + tail_snake([(112, 308), (64, 278), (44, 226), (76, 188), (112, 196)], 1.08, c, c.base, "band") + body + front
    out += scales(158, 292, 6, 3, 11, c.light)
    out += spiral(196, 286, 14, HI, 2.2) + spiral(286, 292, 12, HI, 2.2)
    out += head_ox(376, 282, 1.3, c, horns=True, one_eye=True, fill=HI)
    return out


def fenghuang():
    """状如鸡，五采而文，名曰凤皇……自歌自舞，见则天下安宁。"""
    c = Colors("huo", "tu")
    out = ""
    # 五彩华丽长凤尾
    for i, (ex, ey) in enumerate([(44, 178), (28, 256), (48, 338), (94, 404), (144, 444)]):
        pts = [(196, 300), (132 - i * 8, 270 - (3 - i) * 20), (ex, ey)]
        col = c.abase if i % 2 else c.base
        out += tube(pts, [13, 17, 5.5], col) + tube_marks(pts, [13, 17, 5.5], "chevron", 5, HI, 2.0)
        out += flame(ex, ey + 10, 0.36, -110 + i * 10, c.alight, inner=c.base, sw=3.0)
    out += leg(256, 358, 98, 8, c.adark, 6, "claw") + leg(290, 354, 98, 8, c.dark, -4, "claw")
    out += shape("M178,300 C208,248 280,238 322,254 C362,270 360,330 322,356 C280,384 208,370 178,300 Z", c.base)
    out += fill_only("M206,318 Q266,368 330,334 Q278,376 212,346 Z", c.dark, 0.4)
    out += wing(260, 278, 1.24, c, 7, -46, c.adark, c.abase)
    out += tube([(318, 274), (344, 218)], [22, 17], c.base) + chevrons(332, 232, 3, 7, 13, color=c.alight)
    out += head_bird(348, 198, 1.18, c, beak="short", crest=True)
    out += shape("M354,220 C350,238 360,250 370,242 Z", c.abase, 3.2)
    return out


def yinglong():
    """应龙处南极，杀蚩尤与夸父……旱而为应龙之状，乃得大雨。"""
    c = Colors("shui")
    body = [(56, 424), (158, 472), (272, 438), (304, 354), (362, 294), (402, 242)]
    out = wing(256, 326, 1.42, c, 7, -38, c.dark, c.base)
    out += wing(296, 304, 1.05, c, 5, -16, c.dark, c.light)
    out += leg(170, 446, 44, 10, c.dark, 6, "claw") + leg(250, 436, 44, 10, c.dark, -6, "claw")
    out += tube(body, [8, 30, 34, 30, 24, 20], c.base) + tube_marks(body, [8, 30, 34, 30, 24, 20], "scale", 3, HI, 2.0)
    out += leg(322, 336, 52, 10, c.base, -6, "claw")
    # 鹿角龙首与龙须
    out += line("M386,226 C378,194 396,174 414,164", INK, 7.5) + line("M386,226 C378,194 396,174 414,164", HI, 3.2)
    out += line("M392,196 l16,-14", INK, 5) + line("M392,196 l16,-14", HI, 2.2)
    out += group(head_snake(0, 0, 1.42, c, fill=c.base), "translate(400,238) rotate(-10)")
    out += line("M454,248 q32,12 40,42 M450,258 q22,24 16,52", INK, 2.6)
    return out


def bo():
    """状如马而白身黑尾，一角，虎牙爪，音如鼓音，是食虎豹，可以御兵。"""
    c = Colors("jin")
    back, body, front = quadruped(c, cx=236, cy=316, rx=120, ry=56, leg_len=126, leg_w=12, foot="claw", body_fill=HI)
    out = back + tube([(118, 296), (78, 302), (62, 362), (76, 404)], [10, 13, 11, 6], INK) + body + front
    out += tube([(316, 296), (340, 244), (356, 220)], [28, 24, 20], HI)
    out += line("M320,258 l-16,-20 M328,246 l-16,-20 M336,234 l-16,-20 M344,222 l-14,-18", INK, 4.8)
    out += head_horse(352, 210, 1.12, c, unicorn=True, fill=HI)
    out += shape("M408,236 l4,15 l6,-13 Z M420,238 l4,13 l5,-12 Z", HI, 2.4)
    return out


def kui():
    """状如牛，苍身而无角，一足……其光如日月，其声如雷，其名曰夔。"""
    c = Colors("tu")
    # 浑厚独足青铜神牛，去掉廉价太阳辐射直线
    out = tube([(250, 340), (256, 410), (248, 460)], [28, 23, 21], c.dark)
    out += shape("M214,454 L292,454 L300,482 L206,482 Z", INK, 3.0)
    out += shape("M126,298 C126,236 220,214 302,228 C364,238 384,298 352,340 C310,386 158,382 126,298 Z", c.base)
    out += fill_only("M158,322 Q242,374 342,334 Q282,384 166,348 Z", c.dark, 0.45)
    out += tail_tuft(132, 288, 1.05, c)
    # 雷纹云涡铭刻在身
    out += spiral(196, 286, 13, HI, 2.6) + spiral(250, 304, 14, HI, 2.6) + spiral(302, 284, 13, HI, 2.6)
    out += fur_strokes(168, 250, 148, 70, 12, INK)
    out += head_ox(378, 260, 1.24, c, horns=False)
    return out


def goumang():
    """东方句芒，鸟身人面，乘两龙。"""
    c = Colors("mu")
    out = ""
    for k, yy in enumerate((436, 468)):
        dragon = [(54 + k * 28, yy), (176, yy - 28), (298, yy + 10), (402 - k * 18, yy - 24)]
        out += tube(dragon, [6, 18, 16, 10], c.dark if k else c.base) + tube_marks(dragon, [6, 18, 16, 10], "scale", 3, HI, 1.9)
        out += group(head_snake(0, 0, 0.92, c), f"translate({402 - k * 18},{yy - 28})")
    rider = shape("M148,250 L68,218 L82,262 L64,300 Z", c.dark)
    rider += shape("M138,260 C168,210 260,198 302,216 C342,234 342,298 304,328 C262,360 178,348 138,260 Z", c.base)
    rider += fill_only("M168,284 Q240,336 312,306 Q266,352 174,316 Z", c.dark, 0.42)
    rider += wing(236, 246, 1.02, c, 6, -6)
    rider += tube([(300, 234), (326, 194)], [22, 17], c.base)
    rider += human_face(344, 168, 36, c, beard=True)
    rider += leg(232, 326, 62, 7.5, c.dark, 4, "claw") + leg(264, 322, 62, 7.5, c.dark, -4, "claw")
    out += group(rider, "translate(0,40)")
    return out


def tianwu():
    """朝阳之谷，神曰天吴，是为水伯……八首人面，八足八尾，皆青黄。"""
    c = Colors("shui", "tu")
    back, body, front = quadruped(c, cx=240, cy=346, rx=124, ry=60, leg_len=92, leg_w=12, foot="paw")
    tails = ""
    for i in range(8):
        tails += tail_bushy(128, 336, 0.72, c, 162 + i * 14, 104, c.abase if i % 2 else c.base)
    out = back + tails + body + front
    out += stripes(158, 330, 320, 330, 5, 62, c.abase, 6.5)
    heads = [(268, 212), (312, 186), (356, 188), (398, 214), (292, 256), (336, 236), (378, 260), (414, 294)]
    for hx, hy in heads:
        out += tube([(330, 320), ((330 + hx) / 2, (320 + hy) / 2 + 6), (hx, hy + 16)], [15, 10, 8], c.base)
    for hx, hy in heads:
        out += human_face(hx, hy, 22, c, beard=False)
    return out


def dingsha(element):
    """九鼎崩裂逸出的青铜饕餮云气煞灵：袅袅盘旋的尖尾云烟 + 商周青铜兽面角冠，凌厉古朴。"""
    c = Colors(element)
    # 1. 底部斜卷收尖的墨烟煞尾 + 向右上腾起的云气躯壳
    out = shape(
        "M158,482 C196,458 182,424 150,398 C118,372 132,312 178,274 "
        "C164,234 188,188 228,162 C222,196 238,214 264,214 "
        "C292,214 312,194 316,158 C356,184 374,232 356,276 "
        "C392,306 396,364 358,404 C332,430 292,432 268,452 "
        "C244,472 204,486 158,482 Z",
        c.base, 4.2,
    )
    # 2. 云气内部深暗层与飞扬侧卷云角
    out += fill_only(
        "M184,386 C168,334 196,266 266,258 C330,252 360,308 338,364 "
        "C320,408 264,426 220,444 C206,426 192,408 184,386 Z",
        c.dark, 0.42,
    )
    out += shape("M148,326 C110,306 100,264 128,242 C124,268 144,284 170,288 Z", c.dark, 3.4)
    out += shape("M364,316 C400,296 406,258 378,238 C382,264 364,280 342,284 Z", c.dark, 3.4)
    # 3. 商周青铜饕餮兽面眉骨与鼻梁铭纹
    out += shape("M202,262 C234,232 296,232 328,262 C310,278 290,266 266,266 C242,266 220,278 202,262 Z", c.light, 3.0)
    out += line("M266,246 L266,356 M244,266 L266,282 L288,266", HI, 3.2)
    # 4. 凌厉斜吊饕餮双目（朝右凝视，凶煞威严）
    out += shape("M206,304 C224,292 248,298 258,314 C240,326 218,322 206,304 Z", HI, 2.8)
    out += f'<circle cx="236" cy="310" r="6.5" fill="{INK}"/>'
    out += shape("M332,304 C314,292 290,298 280,314 C298,326 320,322 332,304 Z", HI, 2.8)
    out += f'<circle cx="308" cy="310" r="6.5" fill="{INK}"/>'
    # 5. 饕餮尖牙裂口与卷云纹
    out += shape("M224,368 C252,354 286,354 314,368 C296,396 242,396 224,368 Z", INK, 2.8)
    out += shape("M238,366 l7,17 l7,-16 Z M286,366 l7,17 l7,-16 Z M262,364 l6,13 l6,-13 Z", HI, 1.8)
    out += spiral(196, 412, 13, HI, 2.2) + spiral(330, 396, 11, c.light, 2.2)
    return out


ACCENTS = {"wenyao": "huo", "jingwei": "huo", "zhuyan": "huo", "heyu": "huo", "fenghuang": "tu", "tianwu": "tu"}

BEASTS = {
    "dangkang": dangkang, "lili": lili, "fuzhu": fuzhu, "huashe": huashe, "wenyao": wenyao, "jingwei": jingwei,
    "mingshe": mingshe, "zhuyan": zhuyan, "xiangliu": xiangliu, "lingling": lingling, "zhuru": zhuru, "bibi": bibi,
    "lihu": lihu, "jiegou": jiegou, "heyu": heyu, "youyou": youyou, "longzhi": longzhi, "fei": fei,
    "fenghuang": fenghuang, "yinglong": yinglong, "bo": bo, "kui": kui, "goumang": goumang, "tianwu": tianwu,
    "dingsha_tu": lambda: dingsha("tu"), "dingsha_shui": lambda: dingsha("shui"), "dingsha_huo": lambda: dingsha("huo"),
    "dingsha_mu": lambda: dingsha("mu"), "dingsha_jin": lambda: dingsha("jin"),
}
