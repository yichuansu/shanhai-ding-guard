"""古籍木刻版画风格矢量部件库。

坐标：512×512 画布，异兽朝右，脚底在下方。函数返回 SVG 片段字符串。
设计目标：线条粗细克制有古籍刻本韵味（告别粗笨油漆边与卡通圆脸），
水属明度校准至花青石蓝（与手绘刻本原画完全同色系，绝不糊黑）。
"""
import math
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
import palette  # noqa: E402

INK = "#" + palette.INK["ink"]
SOFT = "#" + palette.INK["ink_soft"]
HI = "#" + palette.INK["highlight"]
WASH = "#" + palette.INK["ink_wash"]
LINE = 4.4

# 校准后的刻本矿物色：水属提亮到花青石蓝，与相柳/化蛇/文鳐鱼刻本原画高度统一
WOODBLOCK_ELEMENTS = {
    "mu": ("1f5a3f", "317f5c", "88bca0"),
    "huo": ("7e2c1f", "bc4430", "e2917a"),
    "tu": ("7c5b22", "ba8c36", "e4c582"),
    "jin": ("848f95", "c6ced3", "f0ece2"),
    "shui": ("20364c", "3c5c7a", "88abc4"),
}


class Colors:
    def __init__(self, element, accent=None):
        d, b, l = WOODBLOCK_ELEMENTS[element]
        self.dark, self.base, self.light = "#" + d, "#" + b, "#" + l
        if accent:
            ad, ab, al = WOODBLOCK_ELEMENTS[accent]
            self.adark, self.abase, self.alight = "#" + ad, "#" + ab, "#" + al
        else:
            self.adark, self.abase, self.alight = self.dark, self.base, self.light


def f(v):
    return f"{v:.1f}"


def shape(d, fill, sw=LINE, extra=""):
    return f'<path d="{d}" fill="{fill}" stroke="{INK}" stroke-width="{sw}" stroke-linejoin="round" stroke-linecap="round" {extra}/>'


def fill_only(d, fill, opacity=1.0):
    op = f' opacity="{opacity:.2f}"' if opacity < 0.99 else ""
    return f'<path d="{d}" fill="{fill}" stroke="none"{op}/>'


def line(d, color=INK, sw=2.4):
    return f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{sw}" stroke-linejoin="round" stroke-linecap="round"/>'


def ellipse(cx, cy, rx, ry, fill, rot=0, sw=LINE):
    return (f'<ellipse cx="{f(cx)}" cy="{f(cy)}" rx="{f(rx)}" ry="{f(ry)}" transform="rotate({rot} {f(cx)} {f(cy)})" '
            f'fill="{fill}" stroke="{INK}" stroke-width="{sw}"/>')


def group(content, transform):
    return f'<g transform="{transform}">{content}</g>'


# ---------- 管状体：脖子、尾巴、蛇身、腿 ----------

def _catmull(points, samples=8):
    out = []
    pts = [points[0]] + list(points) + [points[-1]]
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for s in range(samples):
            t = s / samples
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                                    + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3) for k in range(2)))
    out.append(points[-1])
    return out


def _lerp_widths(widths, n):
    if len(widths) == 1:
        return [widths[0]] * n
    out = []
    for i in range(n):
        t = i / (n - 1) * (len(widths) - 1)
        k = min(int(t), len(widths) - 2)
        out.append(widths[k] + (widths[k + 1] - widths[k]) * (t - k))
    return out


def tube_outline(points, widths):
    """沿折线生成平滑、粗细渐变的封闭轮廓。widths 是沿途的半宽。"""
    c = _catmull(points)
    w = _lerp_widths(widths, len(c))
    left, right = [], []
    for i, (x, y) in enumerate(c):
        a = c[max(i - 1, 0)]
        b = c[min(i + 1, len(c) - 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        L = math.hypot(dx, dy) or 1
        nx, ny = -dy / L, dx / L
        left.append((x + nx * w[i], y + ny * w[i]))
        right.append((x - nx * w[i], y - ny * w[i]))
    poly = left + right[::-1]
    return "M" + " L".join(f"{f(x)},{f(y)}" for x, y in poly) + " Z", c, w


def tube(points, widths, fill, sw=LINE):
    d, _, _ = tube_outline(points, widths)
    return shape(d, fill, sw)


def tube_marks(points, widths, kind="chevron", every=3, color=INK, sw=2.1, skip_ends=2):
    """沿管状体刻纹：chevron 羽纹、band 横纹、scale 鱼/蛇鳞。"""
    _, c, w = tube_outline(points, widths)
    out = []
    for i in range(skip_ends * 2, len(c) - skip_ends * 2, every):
        x, y = c[i]
        a, b = c[i - 1], c[i + 1]
        ang = math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))
        r = w[i] * 0.56
        if kind == "chevron":
            d = f"M{-r * 0.55:.1f},{-r * 0.9:.1f} L{r * 0.45:.1f},0 L{-r * 0.55:.1f},{r * 0.9:.1f}"
            out.append(f'<path d="{d}" transform="translate({f(x)},{f(y)}) rotate({ang:.1f})" fill="none" stroke="{color}" stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round" opacity="0.72"/>')
        elif kind == "band":
            rr = w[i] * 0.92
            d = f"M0,{-rr:.1f} Q{rr * 0.35:.1f},0 0,{rr:.1f}"
            out.append(f'<path d="{d}" transform="translate({f(x)},{f(y)}) rotate({ang:.1f})" fill="none" stroke="{color}" stroke-width="{sw * 1.9:.1f}" stroke-linecap="round" opacity="0.78"/>')
        elif kind == "scale":
            d = f"M{-r:.1f},{-r * 0.15:.1f} a{r:.1f},{r * 0.8:.1f} 0 0,0 {r * 2:.1f},0"
            out.append(f'<path d="{d}" transform="translate({f(x)},{f(y)}) rotate({ang + 90:.1f})" fill="none" stroke="{color}" stroke-width="{sw}" stroke-linecap="round" opacity="0.68"/>')
    return "".join(out)


# ---------- 刻本纹样与毛发皴擦 ----------

def chevrons(x, y, n, size=8, gap=14, vertical=True, color=INK):
    out = []
    for i in range(n):
        cx, cy = (x, y + i * gap) if vertical else (x + i * gap, y)
        out.append(line(f"M{f(cx - size)},{f(cy - size * 0.55)} L{f(cx)},{f(cy + size * 0.25)} L{f(cx + size)},{f(cy - size * 0.55)}", color, 2.0))
    return "".join(out)


def scales(x0, y0, cols, rows, r=8, color=INK):
    out = []
    for row in range(rows):
        for col in range(cols):
            x = x0 + col * r * 2.1 + (row % 2) * r * 1.05
            y = y0 + row * r * 1.35
            out.append(line(f"M{f(x)},{f(y)} a{r},{r * 0.8:.1f} 0 0,0 {r * 2},0", color, 2.0))
    return "".join(out)


def fur_strokes(x0, y0, w, h, count=14, color=INK):
    """古籍刻本短毛发排线，赋予躯干自然的版画肌理。"""
    out = []
    for i in range(count):
        t = (i + 0.5) / count
        rx = x0 + w * t
        ry = y0 + math.sin(i * 2.3) * h * 0.38
        ln = 10 + (i % 3) * 4
        out.append(line(f"M{f(rx)},{f(ry)} q{f(-ln * 0.3)},{f(ln * 0.5)} {f(-ln * 0.65)},{f(ln)}", color, 1.8))
    return "".join(out)


def spiral(x, y, r, color=INK, sw=2.4):
    return line(f"M{f(x + r)},{f(y)} a{r},{r} 0 1,0 {-r},{r} a{r * 0.55:.1f},{r * 0.55:.1f} 0 1,0 {r * 0.2:.1f},{-r * 0.9:.1f}", color, sw)


def stripes(x0, y0, x1, y1, n, length, color=INK, sw=5.5):
    """虎纹：有粗细收尖感的弯刀斑纹。"""
    out = []
    for i in range(n):
        t = (i + 0.5) / n
        x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
        d = (f"M{f(x - 3)},{f(y - length * 0.48)} Q{f(x + sw * 1.1)},{f(y)} {f(x - 1)},{f(y + length * 0.48)} "
             f"Q{f(x + sw * 0.15)},{f(y)} {f(x - 3)},{f(y - length * 0.48)} Z")
        out.append(fill_only(d, color, 0.85))
    return "".join(out)


# ---------- 火焰、祥云 ----------

FLAME = ("M0,0 C-22,-12 -30,-40 -18,-66 C-12,-80 -22,-92 -34,-100 C-6,-98 8,-80 4,-60 "
         "C10,-70 16,-78 14,-92 C32,-74 34,-46 24,-26 C20,-14 12,-4 0,0 Z")


def flame(x, y, s, rot, fill, inner=None, sw=3.8):
    out = f'<path d="{FLAME}" transform="translate({x},{y}) rotate({rot}) scale({s})" fill="{fill}" stroke="{INK}" stroke-width="{sw / s:.2f}" stroke-linejoin="round"/>'
    if inner:
        out += f'<path d="M0,-8 C-10,-20 -10,-40 -2,-56 C4,-40 10,-26 0,-8 Z" transform="translate({x},{y}) rotate({rot}) scale({s})" fill="{inner}"/>'
    return out


# ---------- 眼、古籍刻本神人面 ----------

def eye(x, y, size=1.0, look=1):
    w, h = 10.5 * size, 5.2 * size
    out = shape(
        f"M{f(x - w)},{f(y)} C{f(x - w * 0.45)},{f(y - h * 1.25)} {f(x + w * 0.45)},{f(y - h * 1.25)} {f(x + w)},{f(y)} "
        f"C{f(x + w * 0.45)},{f(y + h * 1.0)} {f(x - w * 0.45)},{f(y + h * 1.0)} {f(x - w)},{f(y)} Z",
        HI, max(1.8, 2.2 * size),
    )
    out += f'<circle cx="{f(x + 1.8 * size * look)}" cy="{f(y)}" r="{f(2.9 * size)}" fill="{INK}"/>'
    # 上眼睑剑眉线，立刻去掉呆滞感
    out += line(f"M{f(x - w * 1.15)},{f(y - h * 0.55)} Q{f(x)},{f(y - h * 1.95)} {f(x + w * 1.15)},{f(y - h * 0.65)}", INK, max(1.6, 2.1 * size))
    return out


def human_face(x, y, r, c, beard=True):
    """明清刻本神人面容：端庄古朴、发髻飘发、长剑眉、凤眼、鼻梁与长须，告别外星人表情包。"""
    skin = "#e7dfd0"
    hair = "#2c3431"
    # 脑后长发与发冠
    out = shape(
        f"M{f(x - r * 0.2)},{f(y - r * 0.95)} C{f(x - r * 1.15)},{f(y - r * 0.85)} {f(x - r * 1.35)},{f(y + r * 0.15)} {f(x - r * 1.05)},{f(y + r * 0.95)} "
        f"C{f(x - r * 0.65)},{f(y + r * 0.72)} {f(x - r * 0.45)},{f(y + r * 0.35)} {f(x - r * 0.25)},{f(y - r * 0.2)} Z",
        hair, max(2.4, r * 0.11),
    )
    # 顶部小发髻
    out += ellipse(x - r * 0.25, y - r * 1.02, r * 0.34, r * 0.24, hair, -12, max(2.2, r * 0.1))
    # 侧脸轮廓（额-鼻梁-下颌，古籍版画线描）
    out += shape(
        f"M{f(x - r * 0.55)},{f(y - r * 0.72)} C{f(x + r * 0.25)},{f(y - r * 1.02)} {f(x + r * 0.82)},{f(y - r * 0.55)} {f(x + r * 0.82)},{f(y - r * 0.15)} "
        f"L{f(x + r * 0.96)},{f(y + r * 0.12)} L{f(x + r * 0.78)},{f(y + r * 0.25)} "
        f"C{f(x + r * 0.76)},{f(y + r * 0.72)} {f(x + r * 0.35)},{f(y + r * 0.96)} {f(x - r * 0.12)},{f(y + r * 0.92)} "
        f"C{f(x - r * 0.65)},{f(y + r * 0.84)} {f(x - r * 0.82)},{f(y + r * 0.25)} {f(x - r * 0.55)},{f(y - r * 0.72)} Z",
        skin, max(2.6, r * 0.12),
    )
    # 耳廓与发丝
    out += line(f"M{f(x - r * 0.42)},{f(y - r * 0.08)} C{f(x - r * 0.62)},{f(y - r * 0.05)} {f(x - r * 0.58)},{f(y + r * 0.34)} {f(x - r * 0.38)},{f(y + r * 0.32)}", INK, max(1.6, r * 0.07))
    # 威严双眉与凤眼
    out += line(f"M{f(x - r * 0.05)},{f(y - r * 0.36)} Q{f(x + r * 0.25)},{f(y - r * 0.52)} {f(x + r * 0.52)},{f(y - r * 0.34)}", INK, max(1.8, r * 0.09))
    out += eye(x + r * 0.28, y - r * 0.16, r / 30.0)
    # 嘴唇与飘须
    out += line(f"M{f(x + r * 0.35)},{f(y + r * 0.46)} Q{f(x + r * 0.58)},{f(y + r * 0.42)} {f(x + r * 0.74)},{f(y + r * 0.48)}", INK, max(1.6, r * 0.07))
    if beard:
        out += shape(
            f"M{f(x + r * 0.22)},{f(y + r * 0.66)} C{f(x + r * 0.48)},{f(y + r * 0.72)} {f(x + r * 0.72)},{f(y + r * 0.68)} {f(x + r * 0.76)},{f(y + r * 0.88)} "
            f"C{f(x + r * 0.62)},{f(y + r * 1.25)} {f(x + r * 0.32)},{f(y + r * 1.28)} {f(x + r * 0.16)},{f(y + r * 0.96)} Z",
            hair, max(1.8, r * 0.08),
        )
    return out


# ---------- 四足兽 ----------

def leg(x, y, length, w, fill, bend=10, foot="hoof"):
    """带关节收细与肌肉走势的兽腿。foot: hoof 蹄 / paw 爪 / claw 利爪。"""
    pts = [(x, y), (x + bend * 0.75, y + length * 0.44), (x - bend * 0.15, y + length * 0.78), (x + bend * 0.15, y + length)]
    out = tube(pts, [w * 1.15, w * 0.82, w * 0.58, w * 0.62], fill)
    fx, fy = x + bend * 0.15, y + length
    if foot == "hoof":
        out += shape(f"M{f(fx - w * 0.72)},{f(fy - 2)} L{f(fx + w * 0.92)},{f(fy - 2)} L{f(fx + w * 1.18)},{f(fy + w * 0.92)} L{f(fx - w * 0.78)},{f(fy + w * 0.92)} Z", INK, 2.8)
    elif foot == "paw":
        out += ellipse(fx + w * 0.35, fy + w * 0.25, w * 1.15, w * 0.65, fill, sw=3.6)
        out += line(f"M{f(fx + w * 0.6)},{f(fy + w * 0.2)} l{f(w * 0.7)},{f(w * 0.35)} M{f(fx + w * 0.95)},{f(fy + w * 0.05)} l{f(w * 0.6)},{f(w * 0.3)}", INK, 2.4)
    elif foot == "claw":
        out += ellipse(fx + w * 0.2, fy + w * 0.2, w * 0.95, w * 0.55, fill, sw=3.4)
        for k in (-1, 0, 1):
            out += line(f"M{f(fx + w * 0.3)},{f(fy + w * 0.15)} q{f(w * 0.65)},{f(w * 0.15 + k * 2)} {f(w * 1.05 + k * w * 0.15)},{f(w * 0.85 - abs(k) * 1.5)}", INK, 3.6)
    return out


def quad_body(cx, cy, rx, ry, fill, hump=0.0, shade=None, hi=None):
    """自然解剖弧度的兽躯干：胸廓饱满、腰腹微收、附腹底暗影与背脊刻本毛纹。"""
    d = (f"M{f(cx - rx)},{f(cy + ry * 0.05)} "
         f"C{f(cx - rx * 1.02)},{f(cy - ry * (0.92 + hump * 0.6))} {f(cx - rx * 0.28)},{f(cy - ry * (1.06 + hump))} {f(cx + rx * 0.38)},{f(cy - ry * 0.96)} "
         f"C{f(cx + rx * 1.02)},{f(cy - ry * 0.84)} {f(cx + rx * 1.06)},{f(cy + ry * 0.52)} {f(cx + rx * 0.58)},{f(cy + ry * 0.86)} "
         f"C{f(cx + rx * 0.12)},{f(cy + ry * 0.96)} {f(cx - rx * 0.36)},{f(cy + ry * 0.78)} {f(cx - rx * 0.72)},{f(cy + ry * 0.76)} "
         f"C{f(cx - rx * 0.98)},{f(cy + ry * 0.62)} {f(cx - rx * 1.02)},{f(cy + ry * 0.26)} {f(cx - rx)},{f(cy + ry * 0.05)} Z")
    out = shape(d, fill)
    if shade:
        sd = (f"M{f(cx - rx * 0.82)},{f(cy + ry * 0.42)} "
              f"Q{f(cx - rx * 0.1)},{f(cy + ry * 0.76)} {f(cx + rx * 0.72)},{f(cy + ry * 0.56)} "
              f"Q{f(cx + rx * 0.2)},{f(cy + ry * 0.95)} {f(cx - rx * 0.72)},{f(cy + ry * 0.74)} Z")
        out += fill_only(sd, shade, 0.45)
    if hi:
        hd = f"M{f(cx - rx * 0.65)},{f(cy - ry * 0.58)} Q{f(cx + rx * 0.05)},{f(cy - ry * (0.86 + hump * 0.5))} {f(cx + rx * 0.62)},{f(cy - ry * 0.52)}"
        out += line(hd, hi, 3.2)
    out += fur_strokes(cx - rx * 0.58, cy - ry * 0.25, rx * 1.15, ry * 0.65, 11, INK)
    return out


def quadruped(c, cx=250, cy=330, rx=120, ry=62, leg_len=110, leg_w=13, foot="hoof", hump=0.0, body_fill=None):
    """返回 (后层腿, 躯干, 前层腿)，方便在中间插尾巴、翅膀。"""
    bf = body_fill or c.base
    back = leg(cx - rx * 0.56, cy + ry * 0.36, leg_len, leg_w, c.dark, 8, foot) + leg(cx + rx * 0.46, cy + ry * 0.36, leg_len, leg_w, c.dark, -8, foot)
    front = leg(cx - rx * 0.76, cy + ry * 0.46, leg_len * 0.96, leg_w, bf, 11, foot) + leg(cx + rx * 0.64, cy + ry * 0.46, leg_len * 0.96, leg_w, bf, -4, foot)
    return back, quad_body(cx, cy, rx, ry, bf, hump, shade=c.dark, hi=c.light), front


# ---------- 头 ----------

def head_boar(x, y, s, c, tusk=True, face=None):
    out = shape(f"M{f(x - 40 * s)},{f(y + 10 * s)} C{f(x - 42 * s)},{f(y - 34 * s)} {f(x + 4 * s)},{f(y - 44 * s)} {f(x + 34 * s)},{f(y - 20 * s)} "
                f"L{f(x + 62 * s)},{f(y - 8 * s)} L{f(x + 64 * s)},{f(y + 22 * s)} C{f(x + 30 * s)},{f(y + 40 * s)} {f(x - 20 * s)},{f(y + 40 * s)} {f(x - 40 * s)},{f(y + 10 * s)} Z", c.base)
    out += shape(f"M{f(x - 22 * s)},{f(y - 30 * s)} L{f(x - 10 * s)},{f(y - 62 * s)} L{f(x + 4 * s)},{f(y - 30 * s)} Z", c.dark, 3.8)
    out += ellipse(x + 63 * s, y + 7 * s, 8 * s, 16 * s, c.light, sw=3.6)
    out += f'<circle cx="{f(x + 62 * s)}" cy="{f(y + 2 * s)}" r="{f(2.4 * s)}" fill="{INK}"/><circle cx="{f(x + 62 * s)}" cy="{f(y + 13 * s)}" r="{f(2.4 * s)}" fill="{INK}"/>'
    if tusk:
        out += shape(f"M{f(x + 44 * s)},{f(y + 22 * s)} C{f(x + 54 * s)},{f(y + 28 * s)} {f(x + 52 * s)},{f(y + 2 * s)} {f(x + 36 * s)},{f(y - 6 * s)} C{f(x + 44 * s)},{f(y + 8 * s)} {f(x + 42 * s)},{f(y + 16 * s)} {f(x + 44 * s)},{f(y + 22 * s)} Z", HI, 3.2)
    out += eye(x + 18 * s, y - 12 * s, s * 0.9) if face is None else ""
    return out


def head_ox(x, y, s, c, horns=True, one_eye=False, fill=None):
    hf = fill or c.base
    out = ""
    if horns:
        out += shape(f"M{f(x - 10 * s)},{f(y - 26 * s)} C{f(x - 36 * s)},{f(y - 52 * s)} {f(x - 14 * s)},{f(y - 82 * s)} {f(x + 10 * s)},{f(y - 90 * s)} C{f(x - 2 * s)},{f(y - 66 * s)} {f(x + 4 * s)},{f(y - 46 * s)} {f(x + 14 * s)},{f(y - 28 * s)} Z", HI, 3.6)
        out += shape(f"M{f(x + 8 * s)},{f(y - 28 * s)} C{f(x + 28 * s)},{f(y - 52 * s)} {f(x + 42 * s)},{f(y - 72 * s)} {f(x + 34 * s)},{f(y - 84 * s)} C{f(x + 26 * s)},{f(y - 64 * s)} {f(x + 16 * s)},{f(y - 44 * s)} {f(x + 2 * s)},{f(y - 28 * s)} Z", c.light, 3.4)
    out += shape(f"M{f(x - 34 * s)},{f(y - 4 * s)} C{f(x - 34 * s)},{f(y - 36 * s)} {f(x + 10 * s)},{f(y - 40 * s)} {f(x + 34 * s)},{f(y - 20 * s)} "
                 f"C{f(x + 52 * s)},{f(y - 6 * s)} {f(x + 62 * s)},{f(y + 14 * s)} {f(x + 52 * s)},{f(y + 30 * s)} C{f(x + 30 * s)},{f(y + 44 * s)} {f(x - 20 * s)},{f(y + 34 * s)} {f(x - 34 * s)},{f(y - 4 * s)} Z", hf)
    out += ellipse(x + 46 * s, y + 20 * s, 13 * s, 11 * s, c.light, sw=3.4)
    out += f'<circle cx="{f(x + 47 * s)}" cy="{f(y + 18 * s)}" r="{f(2.6 * s)}" fill="{INK}"/>'
    out += shape(f"M{f(x - 24 * s)},{f(y - 18 * s)} L{f(x - 46 * s)},{f(y - 22 * s)} L{f(x - 24 * s)},{f(y - 5 * s)} Z", c.dark, 3.4)
    out += line(f"M{f(x + 28 * s)},{f(y + 30 * s)} Q{f(x + 44 * s)},{f(y + 32 * s)} {f(x + 52 * s)},{f(y + 24 * s)}", INK, 2.2)
    out += eye(x + 16 * s, y - 10 * s, s * (1.65 if one_eye else 0.92))
    return out


def head_deer(x, y, s, c, antlers=4, fill=None):
    hf = fill or c.base
    out = ""
    for k in range(antlers // 2):
        bx = x - 4 * s + k * 12 * s
        tip = -70 - k * 10
        out += line(f"M{f(bx)},{f(y - 24 * s)} C{f(bx - 10 * s)},{f(y - 50 * s)} {f(bx - 30 * s)},{f(y + tip * s * 0.7)} {f(bx - 34 * s)},{f(y + tip * s)}", INK, 7 * s)
        out += line(f"M{f(bx)},{f(y - 24 * s)} C{f(bx - 10 * s)},{f(y - 50 * s)} {f(bx - 30 * s)},{f(y + tip * s * 0.7)} {f(bx - 34 * s)},{f(y + tip * s)}", HI, 3.2 * s)
        out += line(f"M{f(bx - 16 * s)},{f(y - 52 * s)} l{f(14 * s)},{f(-18 * s)}", INK, 5.5 * s) + line(f"M{f(bx - 16 * s)},{f(y - 52 * s)} l{f(14 * s)},{f(-18 * s)}", HI, 2.5 * s)
    out += shape(f"M{f(x - 26 * s)},{f(y)} C{f(x - 24 * s)},{f(y - 30 * s)} {f(x + 6 * s)},{f(y - 32 * s)} {f(x + 22 * s)},{f(y - 16 * s)} L{f(x + 58 * s)},{f(y + 4 * s)} "
                 f"C{f(x + 62 * s)},{f(y + 12 * s)} {f(x + 56 * s)},{f(y + 20 * s)} {f(x + 46 * s)},{f(y + 20 * s)} C{f(x + 20 * s)},{f(y + 22 * s)} {f(x - 18 * s)},{f(y + 22 * s)} {f(x - 26 * s)},{f(y)} Z", hf)
    out += shape(f"M{f(x - 14 * s)},{f(y - 20 * s)} L{f(x - 40 * s)},{f(y - 36 * s)} L{f(x - 10 * s)},{f(y - 6 * s)} Z", c.dark, 3.2)
    out += eye(x + 8 * s, y - 8 * s, s * 0.85)
    out += f'<circle cx="{f(x + 54 * s)}" cy="{f(y + 8 * s)}" r="{f(2.8 * s)}" fill="{INK}"/>'
    return out


def head_horse(x, y, s, c, horns=0, unicorn=False, goat_eye=False, fill=None):
    hf = fill or c.base
    out = ""
    if unicorn:
        out += shape(f"M{f(x + 4 * s)},{f(y - 24 * s)} L{f(x + 38 * s)},{f(y - 90 * s)} L{f(x + 20 * s)},{f(y - 22 * s)} Z", HI, 3.6)
        out += line(f"M{f(x + 12 * s)},{f(y - 36 * s)} L{f(x + 26 * s)},{f(y - 54 * s)} M{f(x + 18 * s)},{f(y - 54 * s)} L{f(x + 30 * s)},{f(y - 70 * s)}", SOFT, 2.0)
    for k in range(horns):
        bx = x - 8 * s + k * 9 * s
        out += shape(f"M{f(bx)},{f(y - 24 * s)} C{f(bx - 14 * s)},{f(y - 44 * s)} {f(bx - 6 * s)},{f(y - 64 * s)} {f(bx + 5 * s)},{f(y - 68 * s)} C{f(bx)},{f(y - 50 * s)} {f(bx + 4 * s)},{f(y - 38 * s)} {f(bx + 8 * s)},{f(y - 26 * s)} Z", HI if k % 2 else c.light, 3.2)
    out += shape(f"M{f(x - 22 * s)},{f(y + 6 * s)} C{f(x - 24 * s)},{f(y - 30 * s)} {f(x + 8 * s)},{f(y - 34 * s)} {f(x + 24 * s)},{f(y - 20 * s)} L{f(x + 68 * s)},{f(y + 12 * s)} "
                 f"C{f(x + 74 * s)},{f(y + 22 * s)} {f(x + 66 * s)},{f(y + 38 * s)} {f(x + 50 * s)},{f(y + 36 * s)} C{f(x + 20 * s)},{f(y + 32 * s)} {f(x - 18 * s)},{f(y + 28 * s)} {f(x - 22 * s)},{f(y + 6 * s)} Z", hf)
    out += shape(f"M{f(x - 10 * s)},{f(y - 22 * s)} L{f(x - 24 * s)},{f(y - 48 * s)} L{f(x + 4 * s)},{f(y - 26 * s)} Z", c.dark, 3.2)
    if goat_eye:
        out += ellipse(x + 10 * s, y - 8 * s, 9 * s, 5.5 * s, HI, sw=2.6) + line(f"M{f(x + 4 * s)},{f(y - 8 * s)} l{f(12 * s)},0", INK, 2.8)
    else:
        out += eye(x + 10 * s, y - 8 * s, s * 0.85)
    out += f'<circle cx="{f(x + 60 * s)}" cy="{f(y + 19 * s)}" r="{f(2.8 * s)}" fill="{INK}"/>'
    out += line(f"M{f(x + 36 * s)},{f(y + 28 * s)} L{f(x + 64 * s)},{f(y + 26 * s)}", INK, 2.0)
    return out


def head_fox(x, y, s, c, fill=None):
    hf = fill or c.base
    out = shape(f"M{f(x - 6 * s)},{f(y - 20 * s)} L{f(x - 10 * s)},{f(y - 64 * s)} L{f(x + 16 * s)},{f(y - 26 * s)} Z", c.dark, 3.4)
    out += shape(f"M{f(x + 10 * s)},{f(y - 24 * s)} L{f(x + 16 * s)},{f(y - 66 * s)} L{f(x + 32 * s)},{f(y - 22 * s)} Z", hf, 3.4)
    out += shape(f"M{f(x - 26 * s)},{f(y + 4 * s)} C{f(x - 24 * s)},{f(y - 26 * s)} {f(x + 10 * s)},{f(y - 32 * s)} {f(x + 30 * s)},{f(y - 16 * s)} L{f(x + 70 * s)},{f(y + 5 * s)} "
                 f"L{f(x + 40 * s)},{f(y + 24 * s)} C{f(x + 10 * s)},{f(y + 30 * s)} {f(x - 20 * s)},{f(y + 26 * s)} {f(x - 26 * s)},{f(y + 4 * s)} Z", hf)
    out += shape(f"M{f(x + 22 * s)},{f(y + 12 * s)} L{f(x + 68 * s)},{f(y + 6 * s)} L{f(x + 40 * s)},{f(y + 24 * s)} Z", HI, 2.6)
    out += f'<circle cx="{f(x + 69 * s)}" cy="{f(y + 5 * s)}" r="{f(3.6 * s)}" fill="{INK}"/>'
    out += eye(x + 16 * s, y - 8 * s, s * 0.85)
    return out


def head_bird(x, y, s, c, beak="long", crest=False, fill=None):
    hf = fill or c.base
    out = ""
    if crest:
        out += flame(x - 8 * s, y - 14 * s, 0.42 * s, -78, c.light, sw=3.2) + flame(x, y - 18 * s, 0.36 * s, -52, hf, sw=3.2)
    out += ellipse(x, y, 24 * s, 20 * s, hf, sw=4.2)
    if beak == "long":
        out += shape(f"M{f(x + 18 * s)},{f(y - 7 * s)} L{f(x + 98 * s)},{f(y + 5 * s)} L{f(x + 20 * s)},{f(y + 9 * s)} Z", HI, 3.6)
    elif beak == "short":
        out += shape(f"M{f(x + 18 * s)},{f(y - 7 * s)} L{f(x + 54 * s)},{f(y + 2 * s)} L{f(x + 20 * s)},{f(y + 9 * s)} Z", HI, 3.6)
    elif beak == "duck":
        out += shape(f"M{f(x + 16 * s)},{f(y - 4 * s)} C{f(x + 40 * s)},{f(y - 8 * s)} {f(x + 56 * s)},{f(y)} {f(x + 54 * s)},{f(y + 8 * s)} C{f(x + 40 * s)},{f(y + 12 * s)} {f(x + 26 * s)},{f(y + 12 * s)} {f(x + 16 * s)},{f(y + 8 * s)} Z", c.alight, 3.6)
    out += line(f"M{f(x + 20 * s)},{f(y + 2 * s)} L{f(x + 48 * s)},{f(y + 3 * s)}", INK, 1.8)
    out += eye(x + 6 * s, y - 3 * s, s * 0.8)
    return out


def head_snake(x, y, s, c, fill=None):
    hf = fill or c.base
    out = shape(f"M{f(x - 22 * s)},{f(y)} C{f(x - 20 * s)},{f(y - 22 * s)} {f(x + 18 * s)},{f(y - 26 * s)} {f(x + 48 * s)},{f(y - 7 * s)} "
                f"C{f(x + 54 * s)},{f(y + 4 * s)} {f(x + 46 * s)},{f(y + 16 * s)} {f(x + 26 * s)},{f(y + 16 * s)} C{f(x + 6 * s)},{f(y + 18 * s)} {f(x - 20 * s)},{f(y + 16 * s)} {f(x - 22 * s)},{f(y)} Z", hf)
    # 颔下刻本须刺
    out += line(f"M{f(x - 16 * s)},{f(y - 16 * s)} l{f(-14 * s)},{f(-10 * s)} M{f(x - 12 * s)},{f(y - 18 * s)} l{f(-12 * s)},{f(-16 * s)}", INK, 2.4 * s)
    out += line(f"M{f(x + 46 * s)},{f(y + 6 * s)} l{f(14 * s)},{f(2 * s)} l{f(6 * s)},{f(-5 * s)} M{f(x + 60 * s)},{f(y + 8 * s)} l{f(6 * s)},{f(6 * s)}", "#b9402c", 2.4)
    out += eye(x + 18 * s, y - 6 * s, s * 0.85)
    return out


def head_ape(x, y, s, c, face_fill=None):
    """古籍刻本白首战猿面：棱角眉弓、狮鬃白毛、威严战意。"""
    out = shape(
        f"M{f(x - 32 * s)},{f(y + 6 * s)} C{f(x - 36 * s)},{f(y - 28 * s)} {f(x - 8 * s)},{f(y - 42 * s)} {f(x + 18 * s)},{f(y - 32 * s)} "
        f"C{f(x + 36 * s)},{f(y - 22 * s)} {f(x + 36 * s)},{f(y + 16 * s)} {f(x + 22 * s)},{f(y + 30 * s)} "
        f"C{f(x + 2 * s)},{f(y + 38 * s)} {f(x - 26 * s)},{f(y + 30 * s)} {f(x - 32 * s)},{f(y + 6 * s)} Z",
        HI, 4.2,
    )
    out += ellipse(x + 12 * s, y + 5 * s, 17 * s, 19 * s, face_fill or "#dcd7cb", sw=3.0)
    out += line(f"M{f(x - 2 * s)},{f(y - 9 * s)} L{f(x + 14 * s)},{f(y - 6 * s)} L{f(x + 26 * s)},{f(y - 10 * s)}", INK, 3.0)
    out += eye(x + 13 * s, y - 2 * s, s * 0.82)
    out += line(f"M{f(x + 5 * s)},{f(y + 15 * s)} Q{f(x + 14 * s)},{f(y + 12 * s)} {f(x + 24 * s)},{f(y + 16 * s)}", INK, 2.4)
    out += shape(f"M{f(x + 8 * s)},{f(y + 14 * s)} l3,6 l3,-6 Z M{f(x + 18 * s)},{f(y + 14 * s)} l3,6 l3,-6 Z", HI, 1.8)
    out += ellipse(x - 26 * s, y, 7 * s, 10 * s, HI, sw=3.2)
    return out


# ---------- 翅膀、鳍 ----------

def _wing_layer(length, height, bumps, fill):
    tip = (-length, -height)
    d = f"M0,-6 C{f(length * 0.05)},{f(-height * 0.55)} {f(-length * 0.45)},{f(-height * 1.05)} {f(tip[0])},{f(tip[1])}"
    p0, ctrl, p1 = tip, (-length * 0.72, -height * 0.05), (0, 10)
    pts = []
    for i in range(bumps + 1):
        t = i / bumps
        pts.append(((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * ctrl[0] + t * t * p1[0],
                    (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * ctrl[1] + t * t * p1[1]))
    for a, b in zip(pts, pts[1:]):
        mx, my = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
        dx, dy = b[0] - a[0], b[1] - a[1]
        d += f" Q{f(mx + dy * 0.45)},{f(my - dx * 0.45)} {f(b[0])},{f(b[1])}"
    return shape(d + " Z", fill, 4.0), pts


def wing(x, y, s, c, feathers=6, angle=0, fill_a=None, fill_b=None):
    fa, fb = fill_a or c.dark, fill_b or c.base
    outer, pts = _wing_layer(152, 122, max(feathers, 5), fa)
    inner, _ = _wing_layer(94, 82, 4, fb)
    feather_lines = "".join(line(f"M{f(px * 0.30)},{f(py * 0.30)} L{f(px * 0.94)},{f(py * 0.94)}", INK, 2.0) for px, py in pts[1:-1])
    coverts = scales(-66, -48, 3, 2, 7, INK)
    body = outer + feather_lines + inner + coverts
    return group(body, f"translate({f(x)},{f(y)}) rotate({angle}) scale({s})")


def fin(x, y, s, c, angle=-40):
    out = ""
    pts = [(x, y)]
    for i in range(5):
        a = math.radians(angle - 144 + i * 16)
        ln = (62 + i * 8) * s
        pts.append((x + math.cos(a) * ln, y + math.sin(a) * ln))
        out += line(f"M{f(x)},{f(y)} L{f(x + math.cos(a) * ln)},{f(y + math.sin(a) * ln)}", INK, 2.4)
    d = "M" + " L".join(f"{f(px)},{f(py)}" for px, py in pts) + " Z"
    return shape(d, c.light, 3.8) + out


# ---------- 尾巴 ----------

def tail_tuft(x, y, s, c, length=90, angle=150):
    a = math.radians(angle)
    tx, ty = x + math.cos(a) * length * s, y + math.sin(a) * length * s
    out = tube([(x, y), ((x + tx) / 2, (y + ty) / 2 - 10 * s), (tx, ty)], [5.5 * s, 4 * s, 2.8 * s], c.dark)
    out += flame(tx + 4 * s, ty + 18 * s, 0.34 * s, angle - 90 + 180, INK, sw=2.6)
    return out


def tail_bushy(x, y, s, c, angle=200, length=120, fill=None):
    a = math.radians(angle)
    pts = [(x, y), (x + math.cos(a) * length * 0.4 * s, y + math.sin(a) * length * 0.4 * s - 30 * s), (x + math.cos(a) * length * s, y + math.sin(a) * length * s - 40 * s)]
    return tube(pts, [9 * s, 22 * s, 4 * s], fill or c.base) + tube_marks(pts, [9 * s, 22 * s, 4 * s], "chevron", 4, INK, 2.0)


def tail_snake(pts, s, c, fill=None, marks="scale"):
    widths = [15 * s, 11 * s, 4 * s]
    return tube(pts, widths, fill or c.base) + tube_marks(pts, widths, marks, 3, INK, 2.0)
