"""剪纸风格矢量部件库。所有异兽用同一套部件组合，保证线宽、配色、刻纹手法一致。

坐标：512×512 画布，异兽朝右，脚底大约在 y=490。函数都返回 SVG 片段字符串。
颜色：每只异兽拿到自己五行的三档色（dark / base / light），外加墨色和高光。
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
LINE = 6.5


class Colors:
    def __init__(self, element, accent=None):
        d, b, l = palette.ELEMENTS[element]
        self.dark, self.base, self.light = "#" + d, "#" + b, "#" + l
        if accent:
            ad, ab, al = palette.ELEMENTS[accent]
            self.adark, self.abase, self.alight = "#" + ad, "#" + ab, "#" + al
        else:
            self.adark, self.abase, self.alight = self.dark, self.base, self.light


def f(v):
    return f"{v:.1f}"


def shape(d, fill, sw=LINE, extra=""):
    return f'<path d="{d}" fill="{fill}" stroke="{INK}" stroke-width="{sw}" stroke-linejoin="round" stroke-linecap="round" {extra}/>'


def line(d, color=HI, sw=3.5):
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
    """沿折线生成平滑、粗细渐变的封闭轮廓。widths 是沿途的半宽（会插值）。"""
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


def tube_marks(points, widths, kind="chevron", every=3, color=HI, sw=3.2, skip_ends=2):
    """沿管状体刻纹：chevron 人字纹、band 横纹（虎纹）、scale 鱼鳞。"""
    _, c, w = tube_outline(points, widths)
    out = []
    for i in range(skip_ends * 2, len(c) - skip_ends * 2, every):
        x, y = c[i]
        a, b = c[i - 1], c[i + 1]
        ang = math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))
        r = w[i] * 0.55
        if kind == "chevron":
            d = f"M{-r * 0.6:.1f},{-r:.1f} L{r * 0.4:.1f},0 L{-r * 0.6:.1f},{r:.1f}"
            out.append(f'<path d="{d}" transform="translate({f(x)},{f(y)}) rotate({ang:.1f})" fill="none" stroke="{color}" stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round"/>')
        elif kind == "band":
            rr = w[i] * 0.95
            d = f"M0,{-rr:.1f} Q{rr * 0.35:.1f},0 0,{rr:.1f}"
            out.append(f'<path d="{d}" transform="translate({f(x)},{f(y)}) rotate({ang:.1f})" fill="none" stroke="{color}" stroke-width="{sw * 2.2:.1f}" stroke-linecap="round"/>')
        elif kind == "scale":
            d = f"M{-r:.1f},{-r * 0.2:.1f} a{r:.1f},{r * 0.8:.1f} 0 0,0 {r * 2:.1f},0"
            out.append(f'<path d="{d}" transform="translate({f(x)},{f(y)}) rotate({ang + 90:.1f})" fill="none" stroke="{color}" stroke-width="{sw}" stroke-linecap="round"/>')
    return "".join(out)


# ---------- 纹样 ----------

def chevrons(x, y, n, size=9, gap=15, vertical=True, color=HI):
    out = []
    for i in range(n):
        cx, cy = (x, y + i * gap) if vertical else (x + i * gap, y)
        out.append(line(f"M{f(cx - size)},{f(cy - size * 0.6)} L{f(cx)},{f(cy + size * 0.3)} L{f(cx + size)},{f(cy - size * 0.6)}", color))
    return "".join(out)


def scales(x0, y0, cols, rows, r=8, color=HI):
    out = []
    for row in range(rows):
        for col in range(cols):
            x = x0 + col * r * 2.2 + (row % 2) * r * 1.1
            y = y0 + row * r * 1.4
            out.append(line(f"M{f(x)},{f(y)} a{r},{r * 0.85:.1f} 0 0,0 {r * 2},0", color, 3))
    return "".join(out)


def spiral(x, y, r, color=HI, sw=3.2):
    return line(f"M{f(x + r)},{f(y)} a{r},{r} 0 1,0 {-r},{r} a{r * 0.55:.1f},{r * 0.55:.1f} 0 1,0 {r * 0.2:.1f},{-r * 0.9:.1f}", color, sw)


def stripes(x0, y0, x1, y1, n, length, color=INK, sw=7):
    """虎纹：沿一条线段排布的弯刀状深色斑纹。"""
    out = []
    for i in range(n):
        t = (i + 0.5) / n
        x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
        out.append(line(f"M{f(x - 4)},{f(y - length / 2)} Q{f(x + 8)},{f(y)} {f(x - 2)},{f(y + length / 2)}", color, sw))
    return "".join(out)


# ---------- 火焰、烟 ----------

FLAME = ("M0,0 C-22,-12 -30,-40 -18,-66 C-12,-80 -22,-92 -34,-100 C-6,-98 8,-80 4,-60 "
         "C10,-70 16,-78 14,-92 C32,-74 34,-46 24,-26 C20,-14 12,-4 0,0 Z")


def flame(x, y, s, rot, fill, inner=None, sw=5):
    out = f'<path d="{FLAME}" transform="translate({x},{y}) rotate({rot}) scale({s})" fill="{fill}" stroke="{INK}" stroke-width="{sw / s:.2f}" stroke-linejoin="round"/>'
    if inner:
        out += f'<path d="M0,-8 C-10,-20 -10,-40 -2,-56 C4,-40 10,-26 0,-8 Z" transform="translate({x},{y}) rotate({rot}) scale({s})" fill="{inner}"/>'
    return out


# ---------- 眼、脸 ----------

def eye(x, y, size=1.0, look=1):
    w, h = 10 * size, 5 * size
    return (shape(f"M{f(x - w)},{f(y)} C{f(x - w * 0.5)},{f(y - h * 1.3)} {f(x + w * 0.5)},{f(y - h * 1.3)} {f(x + w)},{f(y)} "
                  f"C{f(x + w * 0.5)},{f(y + h * 1.1)} {f(x - w * 0.5)},{f(y + h * 1.1)} {f(x - w)},{f(y)} Z", HI, 2.6 * size)
            + f'<circle cx="{f(x + 2 * size * look)}" cy="{f(y)}" r="{f(2.8 * size)}" fill="{INK}"/>')


def human_face(x, y, r, c, beard=False):
    """人面：圆脸、两道眉、一双杏眼、小嘴。剪纸里常见的正侧面人脸。"""
    out = ellipse(x, y, r * 0.86, r, c.light, sw=5)
    out += line(f"M{f(x - r * 0.55)},{f(y - r * 0.32)} q{f(r * 0.22)},{f(-r * 0.14)} {f(r * 0.42)},0", INK, 3)
    out += line(f"M{f(x + r * 0.12)},{f(y - r * 0.32)} q{f(r * 0.22)},{f(-r * 0.14)} {f(r * 0.42)},0", INK, 3)
    out += eye(x - r * 0.34, y - r * 0.08, r / 26) + eye(x + r * 0.34, y - r * 0.08, r / 26)
    out += line(f"M{f(x - r * 0.18)},{f(y + r * 0.45)} q{f(r * 0.18)},{f(r * 0.12)} {f(r * 0.36)},0", INK, 3)
    out += line(f"M{f(x - r * 0.62)},{f(y + r * 0.2)} q0,{f(r * 0.3)} {f(r * 0.2)},{f(r * 0.4)}", c.base, 3)
    if beard:
        out += line(f"M{f(x - r * 0.3)},{f(y + r * 0.8)} q{f(r * 0.3)},{f(r * 0.5)} {f(r * 0.6)},0", INK, 3)
    return out


# ---------- 四足兽 ----------

def leg(x, y, length, w, fill, bend=10, foot="hoof"):
    """一条腿：从 (x, y) 往下 length。foot: hoof 蹄 / paw 爪 / claw 利爪。"""
    pts = [(x, y), (x + bend, y + length * 0.5), (x - bend * 0.3, y + length)]
    out = tube(pts, [w, w * 0.75, w * 0.6], fill)
    fx, fy = x - bend * 0.3, y + length
    if foot == "hoof":
        out += shape(f"M{f(fx - w * 0.8)},{f(fy - 2)} L{f(fx + w * 1.1)},{f(fy - 2)} L{f(fx + w * 1.3)},{f(fy + w * 0.9)} L{f(fx - w * 0.9)},{f(fy + w * 0.9)} Z", INK, 3)
    elif foot == "paw":
        out += ellipse(fx + w * 0.3, fy + w * 0.3, w * 1.2, w * 0.7, fill, sw=5)
    elif foot == "claw":
        for k in (-1, 0, 1):
            out += line(f"M{f(fx)},{f(fy)} l{f(w * 0.9 + k * w * 0.2)},{f(w * 0.9 - abs(k) * 2)}", INK, 5)
    return out


def quad_body(cx, cy, rx, ry, fill, hump=0.0):
    """四足兽的躯干：前胸略高的长圆，hump 让背部隆起。"""
    d = (f"M{f(cx - rx)},{f(cy)} C{f(cx - rx)},{f(cy - ry * (1 + hump))} {f(cx - rx * 0.2)},{f(cy - ry * (1.1 + hump))} {f(cx + rx * 0.4)},{f(cy - ry)} "
         f"C{f(cx + rx * 1.05)},{f(cy - ry * 0.9)} {f(cx + rx * 1.05)},{f(cy + ry * 0.7)} {f(cx + rx * 0.6)},{f(cy + ry * 0.9)} "
         f"C{f(cx + rx * 0.1)},{f(cy + ry * 1.1)} {f(cx - rx * 0.5)},{f(cy + ry * 1.05)} {f(cx - rx * 0.85)},{f(cy + ry * 0.75)} "
         f"C{f(cx - rx * 1.02)},{f(cy + ry * 0.5)} {f(cx - rx * 1.02)},{f(cy + ry * 0.2)} {f(cx - rx)},{f(cy)} Z")
    return shape(d, fill)


def quadruped(c, cx=250, cy=330, rx=120, ry=62, leg_len=110, leg_w=13, foot="hoof", hump=0.0, body_fill=None):
    """返回 (后层腿, 躯干, 前层腿)，方便在中间插尾巴、翅膀。"""
    bf = body_fill or c.base
    back = leg(cx - rx * 0.55, cy + ry * 0.4, leg_len, leg_w, c.dark, 8, foot) + leg(cx + rx * 0.45, cy + ry * 0.4, leg_len, leg_w, c.dark, -8, foot)
    front = leg(cx - rx * 0.75, cy + ry * 0.5, leg_len * 0.95, leg_w, bf, 12, foot) + leg(cx + rx * 0.65, cy + ry * 0.5, leg_len * 0.95, leg_w, bf, -4, foot)
    return back, quad_body(cx, cy, rx, ry, bf, hump), front


# ---------- 头 ----------

def head_boar(x, y, s, c, tusk=True, face=None):
    out = shape(f"M{f(x - 40 * s)},{f(y + 10 * s)} C{f(x - 42 * s)},{f(y - 34 * s)} {f(x + 4 * s)},{f(y - 44 * s)} {f(x + 34 * s)},{f(y - 20 * s)} "
                f"L{f(x + 62 * s)},{f(y - 8 * s)} L{f(x + 64 * s)},{f(y + 22 * s)} C{f(x + 30 * s)},{f(y + 40 * s)} {f(x - 20 * s)},{f(y + 40 * s)} {f(x - 40 * s)},{f(y + 10 * s)} Z", c.base)
    out += shape(f"M{f(x - 22 * s)},{f(y - 30 * s)} L{f(x - 10 * s)},{f(y - 62 * s)} L{f(x + 4 * s)},{f(y - 30 * s)} Z", c.dark, 5)
    out += ellipse(x + 63 * s, y + 7 * s, 8 * s, 16 * s, c.light, sw=5)
    out += f'<circle cx="{f(x + 62 * s)}" cy="{f(y + 2 * s)}" r="{f(2.5 * s)}" fill="{INK}"/><circle cx="{f(x + 62 * s)}" cy="{f(y + 13 * s)}" r="{f(2.5 * s)}" fill="{INK}"/>'
    if tusk:
        out += shape(f"M{f(x + 44 * s)},{f(y + 22 * s)} C{f(x + 52 * s)},{f(y + 30 * s)} {f(x + 50 * s)},{f(y + 4 * s)} {f(x + 36 * s)},{f(y - 4 * s)} C{f(x + 44 * s)},{f(y + 8 * s)} {f(x + 42 * s)},{f(y + 16 * s)} {f(x + 44 * s)},{f(y + 22 * s)} Z", HI, 4)
    out += eye(x + 18 * s, y - 12 * s, s * 0.9) if face is None else ""
    return out


def head_ox(x, y, s, c, horns=True, one_eye=False, fill=None):
    hf = fill or c.base
    out = ""
    if horns:
        out += shape(f"M{f(x - 6 * s)},{f(y - 26 * s)} C{f(x - 30 * s)},{f(y - 50 * s)} {f(x - 10 * s)},{f(y - 78 * s)} {f(x + 8 * s)},{f(y - 84 * s)} C{f(x - 2 * s)},{f(y - 64 * s)} {f(x + 4 * s)},{f(y - 46 * s)} {f(x + 14 * s)},{f(y - 30 * s)} Z", HI, 4.5)
    out += shape(f"M{f(x - 34 * s)},{f(y - 4 * s)} C{f(x - 34 * s)},{f(y - 36 * s)} {f(x + 10 * s)},{f(y - 40 * s)} {f(x + 32 * s)},{f(y - 22 * s)} "
                 f"C{f(x + 50 * s)},{f(y - 8 * s)} {f(x + 60 * s)},{f(y + 14 * s)} {f(x + 52 * s)},{f(y + 30 * s)} C{f(x + 30 * s)},{f(y + 44 * s)} {f(x - 20 * s)},{f(y + 34 * s)} {f(x - 34 * s)},{f(y - 4 * s)} Z", hf)
    out += ellipse(x + 46 * s, y + 20 * s, 14 * s, 12 * s, c.light, sw=4.5)
    out += f'<circle cx="{f(x + 46 * s)}" cy="{f(y + 18 * s)}" r="{f(2.6 * s)}" fill="{INK}"/>'
    out += shape(f"M{f(x - 26 * s)},{f(y - 20 * s)} L{f(x - 46 * s)},{f(y - 24 * s)} L{f(x - 24 * s)},{f(y - 6 * s)} Z", c.dark, 4.5)
    out += eye(x + 14 * s, y - 10 * s, s * (1.5 if one_eye else 0.9))
    return out


def head_deer(x, y, s, c, antlers=4, fill=None):
    hf = fill or c.base
    out = ""
    for k in range(antlers // 2):
        bx = x - 4 * s + k * 12 * s
        tip = -70 - k * 10
        out += line(f"M{f(bx)},{f(y - 24 * s)} C{f(bx - 10 * s)},{f(y - 50 * s)} {f(bx - 30 * s)},{f(y + tip * s * 0.7)} {f(bx - 34 * s)},{f(y + tip * s)}", INK, 9 * s)
        out += line(f"M{f(bx)},{f(y - 24 * s)} C{f(bx - 10 * s)},{f(y - 50 * s)} {f(bx - 30 * s)},{f(y + tip * s * 0.7)} {f(bx - 34 * s)},{f(y + tip * s)}", HI, 4 * s)
        out += line(f"M{f(bx - 16 * s)},{f(y - 52 * s)} l{f(14 * s)},{f(-18 * s)}", INK, 7 * s) + line(f"M{f(bx - 16 * s)},{f(y - 52 * s)} l{f(14 * s)},{f(-18 * s)}", HI, 3 * s)
    out += shape(f"M{f(x - 26 * s)},{f(y)} C{f(x - 24 * s)},{f(y - 30 * s)} {f(x + 6 * s)},{f(y - 32 * s)} {f(x + 22 * s)},{f(y - 16 * s)} L{f(x + 58 * s)},{f(y + 4 * s)} "
                 f"C{f(x + 62 * s)},{f(y + 12 * s)} {f(x + 56 * s)},{f(y + 20 * s)} {f(x + 46 * s)},{f(y + 20 * s)} C{f(x + 20 * s)},{f(y + 22 * s)} {f(x - 18 * s)},{f(y + 22 * s)} {f(x - 26 * s)},{f(y)} Z", hf)
    out += shape(f"M{f(x - 14 * s)},{f(y - 20 * s)} L{f(x - 40 * s)},{f(y - 36 * s)} L{f(x - 10 * s)},{f(y - 6 * s)} Z", c.dark, 4)
    out += eye(x + 8 * s, y - 8 * s, s * 0.85)
    out += f'<circle cx="{f(x + 54 * s)}" cy="{f(y + 8 * s)}" r="{f(3 * s)}" fill="{INK}"/>'
    return out


def head_horse(x, y, s, c, horns=0, unicorn=False, goat_eye=False, fill=None):
    hf = fill or c.base
    out = ""
    if unicorn:
        out += shape(f"M{f(x + 4 * s)},{f(y - 26 * s)} L{f(x + 34 * s)},{f(y - 86 * s)} L{f(x + 18 * s)},{f(y - 24 * s)} Z", HI, 4.5)
    for k in range(horns):
        bx = x - 8 * s + k * 9 * s
        out += shape(f"M{f(bx)},{f(y - 24 * s)} C{f(bx - 14 * s)},{f(y - 44 * s)} {f(bx - 6 * s)},{f(y - 62 * s)} {f(bx + 4 * s)},{f(y - 66 * s)} C{f(bx)},{f(y - 50 * s)} {f(bx + 4 * s)},{f(y - 38 * s)} {f(bx + 8 * s)},{f(y - 26 * s)} Z", HI if k % 2 else c.light, 4)
    out += shape(f"M{f(x - 22 * s)},{f(y + 6 * s)} C{f(x - 24 * s)},{f(y - 30 * s)} {f(x + 8 * s)},{f(y - 34 * s)} {f(x + 24 * s)},{f(y - 20 * s)} L{f(x + 66 * s)},{f(y + 14 * s)} "
                 f"C{f(x + 74 * s)},{f(y + 24 * s)} {f(x + 66 * s)},{f(y + 38 * s)} {f(x + 50 * s)},{f(y + 36 * s)} C{f(x + 20 * s)},{f(y + 32 * s)} {f(x - 18 * s)},{f(y + 28 * s)} {f(x - 22 * s)},{f(y + 6 * s)} Z", hf)
    out += shape(f"M{f(x - 10 * s)},{f(y - 22 * s)} L{f(x - 22 * s)},{f(y - 48 * s)} L{f(x + 4 * s)},{f(y - 26 * s)} Z", c.dark, 4)
    if goat_eye:
        out += ellipse(x + 10 * s, y - 8 * s, 9 * s, 6 * s, c.light, sw=3) + line(f"M{f(x + 4 * s)},{f(y - 8 * s)} l{f(12 * s)},0", INK, 3)
    else:
        out += eye(x + 10 * s, y - 8 * s, s * 0.85)
    out += f'<circle cx="{f(x + 60 * s)}" cy="{f(y + 20 * s)}" r="{f(3 * s)}" fill="{INK}"/>'
    return out


def head_fox(x, y, s, c, fill=None):
    hf = fill or c.base
    out = shape(f"M{f(x - 6 * s)},{f(y - 20 * s)} L{f(x - 8 * s)},{f(y - 62 * s)} L{f(x + 16 * s)},{f(y - 26 * s)} Z", c.dark, 4.5)
    out += shape(f"M{f(x + 10 * s)},{f(y - 24 * s)} L{f(x + 16 * s)},{f(y - 64 * s)} L{f(x + 32 * s)},{f(y - 22 * s)} Z", hf, 4.5)
    out += shape(f"M{f(x - 26 * s)},{f(y + 4 * s)} C{f(x - 24 * s)},{f(y - 26 * s)} {f(x + 10 * s)},{f(y - 32 * s)} {f(x + 30 * s)},{f(y - 16 * s)} L{f(x + 70 * s)},{f(y + 6 * s)} "
                 f"L{f(x + 40 * s)},{f(y + 24 * s)} C{f(x + 10 * s)},{f(y + 30 * s)} {f(x - 20 * s)},{f(y + 26 * s)} {f(x - 26 * s)},{f(y + 4 * s)} Z", hf)
    out += shape(f"M{f(x + 24 * s)},{f(y + 12 * s)} L{f(x + 70 * s)},{f(y + 6 * s)} L{f(x + 40 * s)},{f(y + 24 * s)} Z", HI, 3.5)
    out += f'<circle cx="{f(x + 69 * s)}" cy="{f(y + 5 * s)}" r="{f(4 * s)}" fill="{INK}"/>'
    out += eye(x + 16 * s, y - 8 * s, s * 0.85)
    return out


def head_bird(x, y, s, c, beak="long", crest=False, fill=None):
    hf = fill or c.base
    out = ""
    if crest:
        out += flame(x - 6 * s, y - 14 * s, 0.4 * s, -78, c.light, sw=4) + flame(x, y - 18 * s, 0.36 * s, -55, hf, sw=4)
    out += ellipse(x, y, 24 * s, 20 * s, hf, sw=6)
    if beak == "long":
        out += shape(f"M{f(x + 18 * s)},{f(y - 8 * s)} L{f(x + 100 * s)},{f(y + 6 * s)} L{f(x + 20 * s)},{f(y + 10 * s)} Z", HI, 5)
    elif beak == "short":
        out += shape(f"M{f(x + 18 * s)},{f(y - 8 * s)} L{f(x + 52 * s)},{f(y + 2 * s)} L{f(x + 20 * s)},{f(y + 10 * s)} Z", HI, 5)
    elif beak == "duck":
        out += shape(f"M{f(x + 16 * s)},{f(y - 4 * s)} C{f(x + 40 * s)},{f(y - 8 * s)} {f(x + 56 * s)},{f(y)} {f(x + 54 * s)},{f(y + 8 * s)} C{f(x + 40 * s)},{f(y + 12 * s)} {f(x + 26 * s)},{f(y + 12 * s)} {f(x + 16 * s)},{f(y + 8 * s)} Z", c.alight, 5)
    out += eye(x + 6 * s, y - 3 * s, s * 0.8)
    return out


def head_snake(x, y, s, c, fill=None):
    hf = fill or c.base
    out = shape(f"M{f(x - 20 * s)},{f(y)} C{f(x - 20 * s)},{f(y - 22 * s)} {f(x + 20 * s)},{f(y - 26 * s)} {f(x + 46 * s)},{f(y - 6 * s)} "
                f"C{f(x + 52 * s)},{f(y + 4 * s)} {f(x + 44 * s)},{f(y + 16 * s)} {f(x + 26 * s)},{f(y + 16 * s)} C{f(x + 6 * s)},{f(y + 18 * s)} {f(x - 20 * s)},{f(y + 16 * s)} {f(x - 20 * s)},{f(y)} Z", hf)
    out += line(f"M{f(x + 44 * s)},{f(y + 6 * s)} l{f(14 * s)},{f(2 * s)} l{f(6 * s)},{f(-6 * s)} M{f(x + 58 * s)},{f(y + 8 * s)} l{f(6 * s)},{f(6 * s)}", c.adark if c.adark != c.dark else "#b9402c", 3)
    out += eye(x + 18 * s, y - 6 * s, s * 0.8)
    return out


def head_ape(x, y, s, c, face_fill=None):
    out = ellipse(x, y, 30 * s, 32 * s, HI, sw=6)
    out += ellipse(x + 12 * s, y + 6 * s, 18 * s, 20 * s, face_fill or c.light, sw=4)
    out += line(f"M{f(x)},{f(y - 8 * s)} q{f(10 * s)},{f(-6 * s)} {f(24 * s)},0", INK, 3.5)
    out += eye(x + 12 * s, y - 2 * s, s * 0.8)
    out += line(f"M{f(x + 6 * s)},{f(y + 16 * s)} q{f(10 * s)},{f(5 * s)} {f(20 * s)},0", INK, 3)
    out += ellipse(x - 26 * s, y, 8 * s, 10 * s, HI, sw=4)
    return out


# ---------- 翅膀、鳍 ----------

def _wing_layer(length, height, bumps, fill):
    """局部坐标的叶形羽翼：翅根在原点，向左上方伸展；后缘是一排扇贝状羽尖。"""
    tip = (-length, -height)
    d = f"M0,-6 C{f(length * 0.05)},{f(-height * 0.55)} {f(-length * 0.45)},{f(-height * 1.05)} {f(tip[0])},{f(tip[1])}"
    # 后缘：从翅尖沿二次曲线回到翅根下方，每段鼓出一个扇贝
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
    return shape(d + " Z", fill, 5.5), pts


def wing(x, y, s, c, feathers=6, angle=0, fill_a=None, fill_b=None):
    """展开的羽翼：翅根在 (x, y)，向后上方张开。angle 整体旋转（度），s 缩放。"""
    fa, fb = fill_a or c.dark, fill_b or c.base
    outer, pts = _wing_layer(150, 120, max(feathers, 4), fa)
    inner, _ = _wing_layer(92, 82, 4, fb)
    feather_lines = "".join(line(f"M{f(px * 0.35)},{f(py * 0.35)} L{f(px * 0.92)},{f(py * 0.92)}", SOFT, 2.5) for px, py in pts[1:-1])
    coverts = scales(-62, -46, 3, 2, 7)
    body = outer + feather_lines + inner + coverts
    return group(body, f"translate({f(x)},{f(y)}) rotate({angle}) scale({s})")


def fin(x, y, s, c, angle=-40):
    out = ""
    for i in range(4):
        a = math.radians(angle - 140 + i * 18)
        ln = (60 + i * 8) * s
        out += line(f"M{f(x)},{f(y)} L{f(x + math.cos(a) * ln)},{f(y + math.sin(a) * ln)}", INK, 4)
    pts = [(x, y)] + [(x + math.cos(math.radians(angle - 140 + i * 18)) * (60 + i * 8) * s, y + math.sin(math.radians(angle - 140 + i * 18)) * (60 + i * 8) * s) for i in range(4)]
    d = "M" + " L".join(f"{f(px)},{f(py)}" for px, py in pts) + " Z"
    return shape(d, c.light, 5) + out


# ---------- 尾巴 ----------

def tail_tuft(x, y, s, c, length=90, angle=150):
    a = math.radians(angle)
    tx, ty = x + math.cos(a) * length * s, y + math.sin(a) * length * s
    out = tube([(x, y), ((x + tx) / 2, (y + ty) / 2 - 10 * s), (tx, ty)], [6 * s, 4 * s, 3 * s], c.dark)
    out += flame(tx + 4 * s, ty + 18 * s, 0.32 * s, angle - 90 + 180, INK, sw=3)
    return out


def tail_bushy(x, y, s, c, angle=200, length=120, fill=None):
    a = math.radians(angle)
    pts = [(x, y), (x + math.cos(a) * length * 0.4 * s, y + math.sin(a) * length * 0.4 * s - 30 * s), (x + math.cos(a) * length * s, y + math.sin(a) * length * s - 40 * s)]
    return tube(pts, [10 * s, 24 * s, 4 * s], fill or c.base) + tube_marks(pts, [10 * s, 24 * s, 4 * s], "chevron", 4)


def tail_snake(pts, s, c, fill=None, marks="scale"):
    widths = [16 * s, 12 * s, 4 * s]
    return tube(pts, widths, fill or c.base) + tube_marks(pts, widths, marks, 3)
