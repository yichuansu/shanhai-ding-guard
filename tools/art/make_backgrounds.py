#!/usr/bin/env python3
"""按战场地图数据生成宣纸、淡墨风格的战场背景，以及通用的宣纸底图。

    pip install pillow numpy
    python3 tools/art/make_backgrounds.py

输出：
  art/backgrounds/maps/<地图>.jpg  (宽+600)×(高+360)：中间是地图的设计画面（一般 2200×1080），四周 300/180 出血
  art/backgrounds/paper.jpg        1920×1080 宣纸底，给路线图、图鉴等界面用
路径、鼎位、河湖海、林、山直接读 content/maps/*.tres，保证背景和实际路线严丝合缝。
河从路下穿过的地方画木桥；淡墨远山只画在远离路径、鼎位和水面的地方，不干扰玩法信息。
地图左右镜像时游戏里直接翻转这张图，所以画面里不放文字。
"""
import math
import pathlib
import random
import re
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import palette  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
BLEED_X, BLEED_Y = 300, 180
OX, OY = BLEED_X, BLEED_Y
PAPER = palette.hex_to_rgb(palette.PAPER["paper"])
INK = palette.hex_to_rgb(palette.INK["ink"])

# 冀州是田野（画田垄），青州靠海（不画田垄）
REGION_STYLE = {
    "jizhou": {"field": (200, 172, 110), "fields": True},
    "qingzhou": {"field": (150, 170, 140), "fields": False},
}
WATER = palette.hex_to_rgb(palette.ELEMENTS["shui"][2])
WATER_LINE = palette.hex_to_rgb(palette.ELEMENTS["shui"][1])


SMOOTH_PASSES = 4  # 与 sim/path_curve.gd 的 SMOOTH_PASSES 一致


def smooth(pts, passes=SMOOTH_PASSES):
    """Chaikin 切角，与 PathCurve.smooth() 同一算法：背景上的路就是敌人走的路。"""
    cur = list(pts)
    for _ in range(passes):
        if len(cur) < 3:
            return cur
        nxt = [cur[0]]
        for i in range(len(cur) - 1):
            (ax, ay), (bx, by) = cur[i], cur[i + 1]
            if i > 0:
                nxt.append((ax + (bx - ax) * 0.25, ay + (by - ay) * 0.25))
            if i < len(cur) - 2:
                nxt.append((ax + (bx - ax) * 0.75, ay + (by - ay) * 0.75))
        nxt.append(cur[-1])
        cur = nxt
    return cur


def _nums(text):
    return [float(v) for v in text.split(",")] if text.strip() else []


def smooth_closed(pts, passes=4):
    """闭合多边形的 Chaikin 切角：湖岸圆润，不是生硬的多边形。"""
    cur = list(pts)
    for _ in range(passes):
        nxt = []
        for i in range(len(cur)):
            (ax, ay), (bx, by) = cur[i], cur[(i + 1) % len(cur)]
            nxt += [(ax + (bx - ax) * 0.25, ay + (by - ay) * 0.25), (ax + (bx - ax) * 0.75, ay + (by - ay) * 0.75)]
        cur = nxt
    return cur


def _extend(pts, dist):
    """把折线两头沿端点方向各延长 dist：河流和来路一直画出画面边缘，不在半路断掉。"""
    if len(pts) < 2:
        return pts

    def out(a, b):
        dx, dy = a[0] - b[0], a[1] - b[1]
        ln = math.hypot(dx, dy) or 1
        return (a[0] + dx / ln * dist, a[1] + dy / ln * dist)

    return [out(pts[0], pts[1])] + list(pts) + [out(pts[-1], pts[-2])]


def _extend_at_edges(pts, dist, size):
    """河只在靠近地图边缘的那一头往外延长；流进湖里的那头不动。"""
    def near_edge(p):
        x, y = p[0] - OX, p[1] - OY
        return min(x, y, size[0] - x, size[1] - y) < 120

    ext = _extend(pts, dist)
    return ([ext[0]] if near_edge(pts[0]) else []) + list(pts) + ([ext[-1]] if near_edge(pts[-1]) else [])


def read_map(path):
    """读 BattleMapDef 的 .tres，坐标加上出血偏移。"""
    text = path.read_text(encoding="utf-8")

    def pts(raw):
        n = _nums(raw)
        return [(n[i] + OX, n[i + 1] + OY) for i in range(0, len(n), 2)]

    def vecs(name):
        m = re.search(rf'^{name} = PackedVector2Array\(([^)]*)\)', text, re.M)
        return pts(m.group(1)) if m else []

    def arrays(name):
        m = re.search(rf'^{name} = Array\[PackedVector2Array\]\(\[(.*)\]\)$', text, re.M)
        return [pts(g) for g in re.findall(r'PackedVector2Array\(([^)]*)\)', m.group(1))] if m else []

    def packed(name, kind, k):
        m = re.search(rf'^{name} = Packed{kind}Array\(([^)]*)\)', text, re.M)
        n = _nums(m.group(1)) if m else []
        return [tuple(n[i:i + k]) for i in range(0, len(n), k)]

    def scalar(name, default):
        m = re.search(rf'^{name} = (.+)$', text, re.M)
        return m.group(1).strip() if m else default

    size = re.search(r'^size = Vector2\(([^)]*)\)', text, re.M)
    w, h = (_nums(size.group(1)) if size else [2200, 1080])
    region = re.search(r'^region = &"(\w+)"', text, re.M)
    return {
        "id": path.stem, "region": region.group(1) if region else "jizhou", "size": (int(w), int(h)),
        "path": smooth(vecs("path_points")), "slots": vecs("slots"),
        "rivers": [smooth(_extend_at_edges(r, 700, (int(w), int(h))), 3) for r in arrays("rivers")], "lakes": [smooth_closed(l) for l in arrays("lakes")], "seas": arrays("seas"),
        "river_width": float(scalar("river_width", "60")), "dry": scalar("dry", "false") == "true",
        "woods": [(x + OX, y + OY, r) for x, y, r in packed("woods", "Vector3", 3)],
        "peaks": [(x + OX, y + OY, pw, ph) for x, y, pw, ph in packed("peaks", "Vector4", 4)],
    }


def paper(width, height, seed):
    rng = np.random.default_rng(seed)
    base = np.ones((height, width, 3), np.float32) * np.array(PAPER, np.float32)
    # 低频的纸色起伏
    low = rng.normal(0, 1, (height // 40 + 2, width // 40 + 2)).astype(np.float32)
    low = np.array(Image.fromarray(((low - low.min()) / (np.ptp(low) + 1e-6) * 255).astype(np.uint8)).resize((width, height), Image.BICUBIC), np.float32) / 255
    base += (low[..., None] - 0.5) * 14
    # 细颗粒
    base += rng.normal(0, 2.2, (height, width, 1)).astype(np.float32)
    img = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8))
    # 纸纤维：淡淡的短丝
    fibers = Image.new("L", (width, height), 0)
    d = ImageDraw.Draw(fibers)
    r = random.Random(seed)
    for _ in range(width * height // 2500):
        x, y = r.uniform(0, width), r.uniform(0, height)
        a, ln = r.uniform(0, math.pi), r.uniform(6, 22)
        d.line([(x, y), (x + math.cos(a) * ln, y + math.sin(a) * ln)], fill=r.randint(20, 45), width=1)
    shade = Image.new("RGB", (width, height), (150, 135, 110))
    img = Image.composite(shade, img, fibers.filter(ImageFilter.GaussianBlur(0.6)))
    return img


def ink_layer(size):
    return Image.new("L", size, 0)


def apply_ink(img, mask, color, strength=1.0):
    color_img = Image.new("RGB", img.size, color)
    if strength != 1.0:
        mask = mask.point(lambda v: int(v * strength))
    return Image.composite(color_img, img, mask)


def draw_mountain(d, dr, rng, cx, cy, width, height):
    """一座山：随机起伏的山脊、淡墨山体（之后晕开），山体里几道皴擦。"""
    pts = []
    steps = 9
    for i in range(steps + 1):
        t = i / steps
        peak = math.sin(t * math.pi) ** 1.4
        pts.append((cx - width / 2 + width * t, cy - height * peak * rng.uniform(0.65, 1.0)))
    poly = pts + [(cx + width / 2, cy + 30), (cx - width / 2, cy + 30)]
    d.polygon(poly, fill=int(rng.uniform(40, 80)))
    dr.line(pts, fill=150, width=4, joint="curve")
    for _ in range(max(5, int(width / 80))):
        sx = rng.uniform(cx - width * 0.3, cx + width * 0.3)
        sy = rng.uniform(cy - height * 0.6, cy)
        dr.line([(sx, sy), (sx + rng.uniform(-30, 30), sy + rng.uniform(20, 50))], fill=90, width=3)


def mountains(size, avoid, rng, count, peaks=()):
    """远山：指定的山先画，再在 avoid 掩膜之外随机补几座，墨色由深到淡晕开。"""
    layer = ink_layer(size)
    ridges = ink_layer(size)
    d, dr = ImageDraw.Draw(layer), ImageDraw.Draw(ridges)
    for (x, y, w, h) in peaks:
        draw_mountain(d, dr, rng, x, y, w, h)
    av = np.array(avoid)
    placed = 0
    tries = 0
    while placed < count and tries < count * 40:
        tries += 1
        cx, cy = rng.uniform(0, size[0]), rng.uniform(0, size[1])
        width, height = rng.uniform(220, 520), rng.uniform(90, 220)
        x0, x1 = int(max(cx - width / 2, 0)), int(min(cx + width / 2, size[0] - 1))
        y0, y1 = int(max(cy - height, 0)), int(min(cy + 10, size[1] - 1))
        if x1 <= x0 or y1 <= y0 or av[y0:y1, x0:x1].mean() > 2:
            continue
        draw_mountain(d, dr, rng, cx, cy, width, height)
        placed += 1
    wash = layer.filter(ImageFilter.GaussianBlur(18))
    return wash, ridges.filter(ImageFilter.GaussianBlur(1.2))


def trees(size, woods, avoid, rng):
    """树林：一簇簇墨笔小树（树干一竖，树冠是几团点叶），落在路和鼎位上的不画。"""
    trunk_layer, leaf_layer = ink_layer(size), ink_layer(size)
    dt, dl = ImageDraw.Draw(trunk_layer), ImageDraw.Draw(leaf_layer)
    av = np.array(avoid)
    for (wx, wy, r) in woods:
        for _ in range(int(r * r / 900)):
            a, dist = rng.uniform(0, math.tau), r * math.sqrt(rng.random())
            x, y = wx + math.cos(a) * dist, wy + math.sin(a) * dist * 0.7
            if not (0 <= x < size[0] and 0 <= y < size[1]) or av[int(y), int(x)] > 0:
                continue
            h = rng.uniform(46, 80)
            dt.line([(x, y), (x + rng.uniform(-4, 4), y - h)], fill=200, width=4)
            for _k in range(rng.randint(4, 7)):
                lx, ly = x + rng.uniform(-h * 0.35, h * 0.35), y - h + rng.uniform(-h * 0.3, h * 0.35)
                rr = rng.uniform(9, 16)
                dl.ellipse([lx - rr, ly - rr * 0.8, lx + rr, ly + rr * 0.8], fill=int(rng.uniform(120, 200)))
    return trunk_layer.filter(ImageFilter.GaussianBlur(0.8)), leaf_layer.filter(ImageFilter.GaussianBlur(2.2))


def tufts(size, avoid, rng, count, color_value=120):
    """草丛：三五笔短竖的墨线。"""
    layer = ink_layer(size)
    d = ImageDraw.Draw(layer)
    av = np.array(avoid)
    for _ in range(count):
        x, y = rng.uniform(0, size[0]), rng.uniform(0, size[1])
        if av[int(min(y, size[1] - 1)), int(min(x, size[0] - 1))] > 0:
            continue
        for k in range(rng.randint(3, 5)):
            dx = (k - 2) * 5
            d.line([(x + dx, y), (x + dx * 1.8 + rng.uniform(-3, 3), y - rng.uniform(10, 22))], fill=color_value, width=2)
    return layer.filter(ImageFilter.GaussianBlur(0.5))


def waves(size, avoid, rng, region_mask):
    """海水纹：一排排同心半弧，只画在 region_mask 里。"""
    layer = ink_layer(size)
    d = ImageDraw.Draw(layer)
    av, rm = np.array(avoid), np.array(region_mask)
    for y in range(0, size[1], 46):
        offset = (y // 46) % 2 * 40
        for x in range(-80 + offset, size[0], 80):
            if rm[min(y, size[1] - 1), max(min(x, size[0] - 1), 0)] == 0 or av[min(y, size[1] - 1), max(min(x, size[0] - 1), 0)] > 0:
                continue
            for r in (36, 24, 12):
                d.arc([x - r, y - r, x + r, y + r], 180, 360, fill=110, width=3)
    return layer.filter(ImageFilter.GaussianBlur(0.7))


def noise_field(size, scale, seed):
    """0–1 的低频噪声场（scale 是起伏的大致像素尺度）。"""
    rng = np.random.default_rng(seed)
    w, h = size
    small = rng.random((max(h // scale, 2) + 2, max(w // scale, 2) + 2)).astype(np.float32)
    big = Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    return np.array(big, np.float32) / 255.0


def resample(pts, step):
    """按弧长每 step 像素取一点，返回 [(x, y, 弧长)]。"""
    out = [(pts[0][0], pts[0][1], 0.0)]
    acc = 0.0
    for i in range(len(pts) - 1):
        (ax, ay), (bx, by) = pts[i], pts[i + 1]
        d = math.dist((ax, ay), (bx, by))
        k = max(1, int(d / step))
        for j in range(1, k + 1):
            out.append((ax + (bx - ax) * j / k, ay + (by - ay) * j / k, acc + d * j / k))
        acc += d
    return out


def band(size, pts, width_at, step=5):
    """沿折线画一条宽度逐点变化的带子（一串圆），width_at(弧长, 0–1 位置) → 宽度。"""
    m = ink_layer(size)
    d = ImageDraw.Draw(m)
    samples = resample(pts, step)
    total = samples[-1][2] or 1.0
    for x, y, s_ in samples:
        r = width_at(s_, s_ / total) / 2.0
        d.ellipse([x - r, y - r, x + r, y + r], fill=255)
    return m


def brush_edge(mask, seed, width=5, scale=60, fine=9):
    """边缘的干笔：沿边一圈，浓淡由两层不同尺度的噪声连续调制（大处时有时无、细处飞白），不成等距虚线。"""
    edge = np.clip(np.array(mask.filter(ImageFilter.MaxFilter(width)), np.int16) - np.array(mask, np.int16), 0, 255).astype(np.float32)
    big = np.clip((noise_field(mask.size, scale, seed) - 0.42) * 2.6, 0, 1)
    small = 0.45 + 0.55 * noise_field(mask.size, fine, seed + 1)
    return Image.fromarray((edge * big * small).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.9))


def ragged(mask, seed, scale=14, amount=0.38, soft=1.6):
    """把带子的边弄毛：模糊后加噪声再取阈值，边缘像干笔擦出来的。"""
    arr = np.array(mask.filter(ImageFilter.GaussianBlur(4)), np.float32) / 255.0
    n = noise_field(mask.size, scale, seed)
    arr = np.clip((arr + (n - 0.5) * amount - 0.5) * 6 + 0.5, 0, 1)
    return Image.fromarray((arr * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(soft))


def road(img, path, rng, seed=0, water=None):
    """土路：比纸色略深的淡土色，深浅斑驳、宽窄随路变化、边缘毛糙地融进地里；
    路面两道若隐若现的车辙，路边偶尔几笔干笔。不描整圈墨边，靠颜色和质感看出是路。"""
    size = img.size
    ph1, ph2 = rng.uniform(0, 6.3), rng.uniform(0, 6.3)
    width = lambda s_, t: 62 + 9 * math.sin(s_ / 210 + ph1) + 5 * math.sin(s_ / 67 + ph2)
    core = ragged(band(size, path, width), seed + 1)
    if water is not None:
        # 浅滩：路没进水里，只在水下隐约看得见
        wet = 1.0 - 0.8 * np.array(water.filter(ImageFilter.GaussianBlur(6)), np.float32) / 255.0
        core = Image.fromarray((np.array(core, np.float32) * wet).astype(np.uint8))
    # 路肩：更宽、更淡的一圈土色，把路和草地之间过渡开
    shoulder = band(size, path, lambda s_, t: width(s_, t) + 34).filter(ImageFilter.GaussianBlur(14))
    if water is not None:
        shoulder = Image.fromarray((np.array(shoulder, np.float32) * wet).astype(np.uint8))
    img = apply_ink(img, shoulder, (206, 190, 150), 0.32)
    tone = 0.55 + 0.35 * noise_field(size, 70, seed + 2)
    alpha = Image.fromarray((np.array(core, np.float32) * tone).astype(np.uint8))
    img = apply_ink(img, alpha, (214, 194, 148))
    # 路面颗粒
    dots = ink_layer(size)
    d = ImageDraw.Draw(dots)
    cm = np.array(core)
    for _ in range(6000):
        x, y = rng.uniform(0, size[0] - 1), rng.uniform(0, size[1] - 1)
        if cm[int(y), int(x)] > 180:
            r = rng.uniform(0.7, 1.8)
            d.ellipse([x - r, y - r, x + r, y + r], fill=rng.randint(30, 70))
    img = apply_ink(img, dots, (130, 110, 78))
    # 车辙：两道断续的细线
    ruts = ink_layer(size)
    dr = ImageDraw.Draw(ruts)
    sm = resample(path, 6)
    gate = noise_field(size, 40, seed + 3)
    for side in (-11, 11):
        seg = []
        for i in range(1, len(sm) - 1):
            (x0, y0, _a), (x1, y1, _b) = sm[i - 1], sm[i + 1]
            ln = math.hypot(x1 - x0, y1 - y0) or 1
            x, y = sm[i][0] - (y1 - y0) / ln * side, sm[i][1] + (x1 - x0) / ln * side
            if 0 <= x < size[0] and 0 <= y < size[1] and gate[int(y), int(x)] > 0.45:
                seg.append((x, y))
            else:
                if len(seg) > 2:
                    dr.line(seg, fill=110, width=2)
                seg = []
        if len(seg) > 2:
            dr.line(seg, fill=110, width=2)
    img = apply_ink(img, ruts.filter(ImageFilter.GaussianBlur(1.2)), (150, 128, 92), 0.6)
    # 路边干笔：零星几段，不连成线
    return apply_ink(img, brush_edge(core, seed + 4, width=3, scale=90), INK, 0.28)


def edge_tufts(size, path, rng, count, water=None):
    """路边的草：长到路肩上，让路和草地连在一起。"""
    layer = ink_layer(size)
    d = ImageDraw.Draw(layer)
    sm = resample(path, 9)
    for _ in range(count):
        i = rng.randrange(1, len(sm) - 1)
        (x0, y0, _a), (x1, y1, _b) = sm[i - 1], sm[i + 1]
        ln = math.hypot(x1 - x0, y1 - y0) or 1
        off = rng.choice((-1, 1)) * rng.uniform(30, 46)
        x, y = sm[i][0] - (y1 - y0) / ln * off, sm[i][1] + (x1 - x0) / ln * off
        if water is not None and 0 <= x < size[0] and 0 <= y < size[1] and water.getpixel((int(x), int(y))) > 20:
            continue
        for k in range(rng.randint(3, 5)):
            dx = (k - 2) * 4
            d.line([(x + dx, y), (x + dx * 1.6 + rng.uniform(-3, 3), y - rng.uniform(9, 18))], fill=140, width=2)
    return layer.filter(ImageFilter.GaussianBlur(0.5))


def platforms(img, slots, rng):
    """鼎位石台：扁圆青石，墨线勾边，顶面一道高光、两条裂纹。"""
    d = ImageDraw.Draw(img)
    for (x, y) in slots:
        cy = y + 24
        d.ellipse([x - 50, cy - 26, x + 50, cy + 34], fill=(150, 140, 120))
        d.ellipse([x - 48, cy - 30, x + 48, cy + 26], fill=(186, 176, 152), outline=INK, width=4)
        d.arc([x - 34, cy - 22, x + 34, cy + 14], 200, 330, fill=(230, 222, 200), width=4)
        d.line([(x - 10, cy - 4), (x + 4, cy + 8), (x + 2, cy + 18)], fill=(110, 100, 84), width=2)
        d.line([(x + 18, cy - 12), (x + 26, cy)], fill=(110, 100, 84), width=2)
    return img


def vignette(img):
    w, h = img.size
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).ellipse([-w * 0.15, -h * 0.2, w * 1.15, h * 1.2], fill=255)
    m = m.filter(ImageFilter.GaussianBlur(160))
    dark = Image.new("RGB", (w, h), (196, 184, 160))
    return Image.composite(img, dark, m)


def river_width_fn(width, seed, extra=0):
    """河宽：上游窄、下游宽，沿途还忽宽忽窄（两组不同波长的起伏）。画背景和算涉水路段共用。"""
    r = random.Random(seed)
    ph1, ph2 = r.uniform(0, 6.3), r.uniform(0, 6.3)

    def w(s_, t):
        return width * (0.7 + 0.6 * t) * (1 + 0.42 * math.sin(s_ / 300 + ph1) + 0.18 * math.sin(s_ / 97 + ph2)) + extra

    return w


def river_band(size, pts, width, seed, extra=0):
    """河道：宽度见 river_width_fn，边缘毛糙。"""
    return ragged(band(size, pts, river_width_fn(width, seed, extra)), seed + 7, scale=18, amount=0.3)


def ford_spans(path, rivers, width, seed, step=5.0):
    """路线（已圆角）落在河里的路段，按沿路距离返回 [(起, 终)]。和 river_band 用同一套宽度，画面和玩法一致。"""
    river_pts = []
    for k, r in enumerate(rivers):
        w = river_width_fn(width, seed + k)
        sm = resample(r, step)
        total = sm[-1][2] or 1.0
        for x, y, s_ in sm:
            river_pts.append((x, y, w(s_, s_ / total) / 2.0))
    if not river_pts:
        return []
    rp = np.array(river_pts, np.float32)
    spans, start, last = [], None, 0.0
    for x, y, s_ in resample(path, step):
        wet = bool(np.any((rp[:, 0] - x) ** 2 + (rp[:, 1] - y) ** 2 < rp[:, 2] ** 2))
        if wet and start is None:
            start = s_
        if not wet and start is not None:
            spans.append((start, last))
            start = None
        last = s_
    if start is not None:
        spans.append((start, last))
    # 合并相隔很近的、去掉擦边的小段
    merged = []
    for a_, b_ in spans:
        if merged and a_ - merged[-1][1] < 20:
            merged[-1] = (merged[-1][0], b_)
        else:
            merged.append((a_, b_))
    return [(round(a_), round(b_)) for a_, b_ in merged if b_ - a_ >= 15]


def reeds(size, water, avoid, rng):
    """水边芦苇：岸边一丛丛细长的墨线，微微斜着。"""
    layer = ink_layer(size)
    d = ImageDraw.Draw(layer)
    wv = np.array(water)
    ring = np.array(water.filter(ImageFilter.MaxFilter(41))).astype(np.int16) - wv
    av = np.array(avoid)
    ys, xs = np.nonzero((ring > 0) & (av == 0))
    if len(xs) == 0:
        return layer
    placed = []
    for _ in range(min(260, len(xs) // 300 + 30)):
        if len(placed) >= min(36, len(xs) // 1500 + 6):
            break
        k = rng.randrange(len(xs))
        x, y = float(xs[k]), float(ys[k])
        # 一丛一丛，彼此隔开
        if any(math.dist((x, y), q) < 170 for q in placed):
            continue
        placed.append((x, y))
        lean = rng.uniform(-0.35, 0.35)
        for _j in range(rng.randint(4, 8)):
            bx = x + rng.uniform(-16, 16)
            h = rng.uniform(22, 44)
            d.line([(bx, y), (bx + lean * h, y - h)], fill=170, width=2)
            if rng.random() < 0.4:
                d.ellipse([bx + lean * h - 2.5, y - h - 7, bx + lean * h + 2.5, y - h + 1], fill=170)
    return layer.filter(ImageFilter.GaussianBlur(0.5))


WATER_LIGHT = (176, 196, 196)
WATER_DEEP = (112, 140, 146)


def water_bodies(img, m, near, rng, seed=0):
    """海、湖、河：淡墨青色晕染（中间深、近岸浅）+ 毛糙的淡墨岸线；
    河里是几道顺着水流的细墨线，湖里是零星的短波纹，海用淡淡的海水纹。
    干涸的河床只画灰白龟裂。返回 (图, 水面掩膜)。"""
    size = img.size
    river = ink_layer(size)
    for k, r in enumerate(m["rivers"]):
        river = Image.fromarray(np.maximum(np.array(river), np.array(river_band(size, r, m["river_width"], seed + k))))
    if m["dry"]:
        # 干河床：灰白的淤泥龟裂成一块块，和土黄、光滑的路面一眼分得开
        bed = river.filter(ImageFilter.GaussianBlur(5))
        img = apply_ink(img, bed, (196, 194, 184), 0.9)
        cracks = ink_layer(size)
        dc = ImageDraw.Draw(cracks)
        rv = np.array(river)
        ys, xs = np.nonzero(rv > 0)
        for _ in range(min(len(xs) // 120, 2600)):
            k = rng.randrange(len(xs))
            x, y = float(xs[k]), float(ys[k])
            a = rng.uniform(0, math.tau)
            pts = [(x, y)]
            for _s in range(3):
                a += rng.uniform(-0.9, 0.9)
                x, y = x + math.cos(a) * 9, y + math.sin(a) * 9
                pts.append((x, y))
            dc.line(pts, fill=210, width=2)
            if rng.random() < 0.12:
                r = rng.uniform(3, 6)
                dc.ellipse([x - r, y - r * 0.7, x + r, y + r * 0.7], fill=160)
        cracks = Image.fromarray((np.array(cracks) * (rv > 0)).astype(np.uint8))
        img = apply_ink(img, cracks, (96, 92, 84), 0.7)
        # 河岸干笔
        bank = ink_layer(size)
        for k, r in enumerate(m["rivers"]):
            bank = Image.fromarray(np.maximum(np.array(bank), np.array(river_band(size, r, m["river_width"], seed + k, extra=8))))
        edge = np.clip(np.array(bank, np.int16) - rv, 0, 255).astype(np.uint8)
        noise = (np.random.default_rng(5).random(edge.shape) > 0.45).astype(np.uint8)
        img = apply_ink(img, Image.fromarray(edge * noise).filter(ImageFilter.GaussianBlur(0.8)), INK, 0.5)
        return img, river
    lakes = ink_layer(size)
    for k, poly in enumerate(m["lakes"]):
        one = ink_layer(size)
        ImageDraw.Draw(one).polygon(poly, fill=255)
        lakes = Image.fromarray(np.maximum(np.array(lakes), np.array(ragged(one, seed + 20 + k, scale=22, amount=0.25))))
    sea = ink_layer(size)
    for poly in m["seas"]:
        ImageDraw.Draw(sea).polygon(poly, fill=255)
    sea = ragged(sea, seed + 30, scale=26, amount=0.2)
    water = Image.fromarray(np.maximum.reduce([np.array(river), np.array(lakes), np.array(sea)]))
    # 晕染：整片浅、深处再叠一层（越远离岸越深）
    img = apply_ink(img, water.filter(ImageFilter.GaussianBlur(6)), WATER_LIGHT, 0.55)
    depth = np.array(water.filter(ImageFilter.MinFilter(15)).filter(ImageFilter.GaussianBlur(14)), np.float32)
    depth *= 0.55 + 0.45 * noise_field(size, 90, seed + 31)
    img = apply_ink(img, Image.fromarray(depth.astype(np.uint8)), WATER_DEEP, 0.38)
    # 岸线：断续的淡墨
    img = apply_ink(img, brush_edge(water, seed + 32, width=5, scale=70), INK, 0.45)
    # 河里顺流的细墨线
    lines = ink_layer(size)
    dl = ImageDraw.Draw(lines)
    rv = np.array(river)
    for r in m["rivers"]:
        sm = resample(r, 8)
        if len(sm) < 4:
            continue
        for _ in range(int(sm[-1][2] / 110)):
            i0 = rng.randrange(1, len(sm) - 2)
            n = rng.randint(10, 34)
            off = rng.uniform(-0.28, 0.28) * m["river_width"]
            seg = []
            for i in range(i0, min(i0 + n, len(sm) - 1)):
                (x0, y0, _a), (x1, y1, _b) = sm[i - 1], sm[i + 1]
                ln = math.hypot(x1 - x0, y1 - y0) or 1
                x = sm[i][0] - (y1 - y0) / ln * (off + 3 * math.sin(i * 0.5))
                y = sm[i][1] + (x1 - x0) / ln * (off + 3 * math.sin(i * 0.5))
                if 0 <= x < size[0] and 0 <= y < size[1] and rv[int(y), int(x)] > 200:
                    seg.append((x, y))
            if len(seg) > 3:
                dl.line(seg, fill=255, width=2)
    img = apply_ink(img, lines.filter(ImageFilter.GaussianBlur(0.7)), (70, 96, 100), 0.45)
    # 湖面零星短波纹
    ripples = ink_layer(size)
    dp = ImageDraw.Draw(ripples)
    lv = np.array(lakes)
    ys, xs = np.nonzero(lv > 220)
    for _ in range(min(len(xs) // 2500, 120)):
        k = rng.randrange(len(xs))
        x, y = float(xs[k]), float(ys[k])
        w_ = rng.uniform(26, 60)
        dp.arc([x - w_, y - 6, x + w_, y + 6], 200, 340, fill=255, width=2)
    img = apply_ink(img, ripples.filter(ImageFilter.GaussianBlur(0.6)), (70, 96, 100), 0.4)
    # 海：淡淡的海水纹
    img = apply_ink(img, waves(size, near, rng, sea), WATER_LINE, 0.32)
    return img, water


def crossings(path, gap=320.0, near=46.0):
    """路线自己交叉的位置：返回后走的那一段在 path 里的下标（每处交叉一个）。"""
    arc = [0.0]
    for i in range(1, len(path)):
        arc.append(arc[-1] + math.dist(path[i - 1], path[i]))
    out = []
    for j in range(len(path)):
        if out and arc[j] - arc[out[-1]] < 200:
            continue
        for i in range(j):
            if arc[j] - arc[i] > gap and math.dist(path[i], path[j]) < near:
                out.append(j)
                break
    return out, arc


def overpasses(img, path):
    """交叉处后走的那段画成木桥：先压一道阴影，再铺路面、横木板，两侧栏杆。"""
    idx, arc = crossings(path)
    for j in idx:
        sub = [p for k, p in enumerate(path) if abs(arc[k] - arc[j]) <= 120]
        if len(sub) < 2:
            continue
        shadow = ink_layer(img.size)
        ImageDraw.Draw(shadow).line([(x + 6, y + 10) for x, y in sub], fill=255, width=78, joint="curve")
        img = apply_ink(img, shadow.filter(ImageFilter.GaussianBlur(12)), (110, 100, 84), 0.35)
        deck = ink_layer(img.size)
        ImageDraw.Draw(deck).line(sub, fill=255, width=64, joint="curve")
        img = apply_ink(img, deck.filter(ImageFilter.GaussianBlur(1.5)), (196, 170, 128), 0.9)
        planks, rails = ink_layer(img.size), ink_layer(img.size)
        dp, dr = ImageDraw.Draw(planks), ImageDraw.Draw(rails)
        for k in range(1, len(sub) - 1, 2):
            (x0, y0), (x1, y1) = sub[k - 1], sub[k + 1]
            x, y = sub[k]
            ln = math.hypot(x1 - x0, y1 - y0) or 1
            nx, ny = -(y1 - y0) / ln * 32, (x1 - x0) / ln * 32
            dp.line([(x - nx, y - ny), (x + nx, y + ny)], fill=200, width=2)
        for side in (1, -1):
            edge = []
            for k in range(1, len(sub) - 1):
                (x0, y0), (x1, y1) = sub[k - 1], sub[k + 1]
                ln = math.hypot(x1 - x0, y1 - y0) or 1
                edge.append((sub[k][0] - (y1 - y0) / ln * 34 * side, sub[k][1] + (x1 - x0) / ln * 34 * side))
            if len(edge) > 1:
                dr.line(edge, fill=255, width=6, joint="curve")
                for x, y in edge[::4]:
                    dr.ellipse([x - 5, y - 5, x + 5, y + 5], fill=255)
        img = apply_ink(img, planks, (120, 96, 66), 0.55)
        img = apply_ink(img, rails.filter(ImageFilter.GaussianBlur(0.8)), INK, 0.6)
    return img


def build_map(m, seed):
    style = REGION_STYLE.get(m["region"], REGION_STYLE["jizhou"])
    rng = random.Random(seed)
    W, H = m["size"][0] + 2 * BLEED_X, m["size"][1] + 2 * BLEED_Y
    path, slots = m["path"], m["slots"]
    img = paper(W, H, seed)
    avoid = ink_layer((W, H))
    da = ImageDraw.Draw(avoid)
    da.line(path, fill=255, width=210, joint="curve")
    for (x, y) in slots:
        da.ellipse([x - 100, y - 90, x + 100, y + 130], fill=255)
    near = ink_layer((W, H))
    ImageDraw.Draw(near).line(path, fill=255, width=150, joint="curve")
    img, water = water_bodies(img, m, near, rng, seed)
    if not m["dry"]:
        img = apply_ink(img, reeds((W, H), water, near, rng), (70, 84, 62), 0.75)
    # 山不压水面
    avoid = Image.fromarray(np.maximum(np.array(avoid), np.array(water.filter(ImageFilter.MaxFilter(31)))))
    if style["fields"]:
        rows = ink_layer((W, H))
        dr = ImageDraw.Draw(rows)
        for k in range(8):
            fx, fy = rng.uniform(200, W - 400), rng.uniform(200, H - 300)
            for j in range(8):
                dr.line([(fx, fy + j * 14), (fx + 240, fy + j * 14 - 30)], fill=70, width=3)
        rows_arr = np.array(rows) * (np.array(avoid) == 0)
        img = apply_ink(img, Image.fromarray(rows_arr.astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5)), style["field"], 0.8)
    wash, ridges = mountains((W, H), avoid, rng, 16, m["peaks"])
    img = apply_ink(img, wash, (70, 76, 72), 0.9)
    img = apply_ink(img, ridges, INK, 0.6)
    trunks, leaves = trees((W, H), m["woods"], avoid, rng)
    img = apply_ink(img, leaves, (60, 82, 62), 0.75)
    img = apply_ink(img, trunks, INK, 0.7)
    grass_avoid = Image.fromarray(np.maximum(np.array(near), np.array(water)))
    img = apply_ink(img, tufts((W, H), grass_avoid, rng, int(W * H / 6500)), (70, 80, 60), 0.7)
    entry = _extend(path[:2], 900)[:2] + path[1:]
    img = road(img, entry, rng, seed, None if m["dry"] else water)
    img = apply_ink(img, edge_tufts((W, H), path, rng, int(len(path) * 1.2), water), (70, 80, 60), 0.6)
    # 过河处是浅滩，不架桥（敌人涉水，按五行加速或受阻）；只有路线自己交叉处架桥
    img = overpasses(img, path)
    img = platforms(img, slots, rng)
    return vignette(img)


def main():
    out = ROOT / "art" / "backgrounds" / "maps"
    out.mkdir(parents=True, exist_ok=True)
    only = set(sys.argv[1:])
    for tres in sorted((ROOT / "content" / "maps").glob("*.tres")):
        m = read_map(tres)
        if (only and m["id"] not in only) or len(m["path"]) < 2:
            continue
        img = build_map(m, seed=sum(map(ord, m["id"])))
        img.save(out / f"{m['id']}.jpg", quality=86)
        print(f"{m['id']} → {out / (m['id'] + '.jpg')}")
    if not only:
        paper(1920, 1080, 7).save(ROOT / "art" / "backgrounds" / "paper.jpg", quality=90)
        print("宣纸底 → art/backgrounds/paper.jpg")


if __name__ == "__main__":
    main()
