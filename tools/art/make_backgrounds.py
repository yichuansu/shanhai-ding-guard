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


def road(img, path, rng):
    """路：外缘淡墨晕开，路面是压实的土色，加零星的碎点。"""
    edge = ink_layer(img.size)
    ImageDraw.Draw(edge).line(path, fill=110, width=78, joint="curve")
    img = apply_ink(img, edge.filter(ImageFilter.GaussianBlur(9)), (120, 100, 70), 0.75)
    surface = ink_layer(img.size)
    ImageDraw.Draw(surface).line(path, fill=255, width=58, joint="curve")
    surface = surface.filter(ImageFilter.GaussianBlur(2.5))
    img = apply_ink(img, surface, (214, 196, 152))
    dots = ink_layer(img.size)
    d = ImageDraw.Draw(dots)
    sm = np.array(surface)
    for _ in range(9000):
        x, y = rng.uniform(0, img.size[0] - 1), rng.uniform(0, img.size[1] - 1)
        if sm[int(y), int(x)] > 200:
            r = rng.uniform(0.8, 2.2)
            d.ellipse([x - r, y - r, x + r, y + r], fill=rng.randint(40, 90))
    img = apply_ink(img, dots, (120, 100, 70))
    # 路缘的干笔：两侧断续的墨线
    rim = ink_layer(img.size)
    ImageDraw.Draw(rim).line(path, fill=255, width=62, joint="curve")
    inner = ink_layer(img.size)
    ImageDraw.Draw(inner).line(path, fill=255, width=56, joint="curve")
    rim_arr = np.clip(np.array(rim, np.int16) - np.array(inner, np.int16), 0, 255).astype(np.uint8)
    noise = (np.random.default_rng(3).random(rim_arr.shape) > 0.35).astype(np.uint8)
    rim_img = Image.fromarray(rim_arr * noise).filter(ImageFilter.GaussianBlur(0.8))
    return apply_ink(img, rim_img, INK, 0.55)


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


def water_bodies(img, m, near, rng):
    """海、湖、河：淡青晕染 + 墨线水纹；干涸的河床只画浅土色和龟裂。返回 (图, 水面掩膜)。"""
    size = img.size
    water = ink_layer(size)
    dw = ImageDraw.Draw(water)
    for poly in m["seas"] + m["lakes"]:
        dw.polygon(poly, fill=255)
    river = ink_layer(size)
    for r in m["rivers"]:
        ImageDraw.Draw(river).line(r, fill=255, width=int(m["river_width"]), joint="curve")
    if m["dry"]:
        bed = river.filter(ImageFilter.GaussianBlur(14))
        img = apply_ink(img, bed, (228, 220, 200), 0.85)
        cracks = ink_layer(size)
        dc = ImageDraw.Draw(cracks)
        rv = np.array(river)
        for _ in range(900):
            x, y = rng.uniform(0, size[0] - 1), rng.uniform(0, size[1] - 1)
            if rv[int(y), int(x)] > 0:
                a = rng.uniform(0, math.tau)
                dc.line([(x, y), (x + math.cos(a) * 18, y + math.sin(a) * 18)], fill=170, width=2)
            if rv[int(y), int(x)] > 0 and rng.random() < 0.25:
                dc.ellipse([x - 4, y - 3, x + 4, y + 3], fill=200)
        img = apply_ink(img, cracks, (110, 104, 92), 0.75)
        # 河岸干笔
        bank = ink_layer(size)
        for r in m["rivers"]:
            ImageDraw.Draw(bank).line(r, fill=255, width=int(m["river_width"]) + 8, joint="curve")
        edge = np.clip(np.array(bank, np.int16) - rv, 0, 255).astype(np.uint8)
        noise = (np.random.default_rng(5).random(edge.shape) > 0.45).astype(np.uint8)
        img = apply_ink(img, Image.fromarray(edge * noise).filter(ImageFilter.GaussianBlur(0.8)), INK, 0.5)
        return img, river
    water = Image.fromarray(np.maximum(np.array(water), np.array(river)))
    img = apply_ink(img, water.filter(ImageFilter.GaussianBlur(10)), WATER, 0.42)
    # 水边一道淡墨岸线
    bank = water.filter(ImageFilter.MaxFilter(9))
    edge = np.clip(np.array(bank, np.int16) - np.array(water, np.int16), 0, 255).astype(np.uint8)
    img = apply_ink(img, Image.fromarray(edge).filter(ImageFilter.GaussianBlur(1.5)), INK, 0.35)
    img = apply_ink(img, waves(size, near, rng, water), WATER_LINE, 0.55)
    return img, water


def bridges(img, path, water):
    """河从路下穿过的地方：路面换成木板，两侧加栏杆。"""
    wv = np.array(water)
    planks, rails = ink_layer(img.size), ink_layer(img.size)
    dp, dr = ImageDraw.Draw(planks), ImageDraw.Draw(rails)
    found = False
    for i in range(1, len(path) - 1):
        (x0, y0), (x1, y1) = path[i - 1], path[i + 1]
        x, y = path[i]
        if not (0 <= x < img.size[0] and 0 <= y < img.size[1]) or wv[int(y), int(x)] < 128:
            continue
        found = True
        dx, dy = x1 - x0, y1 - y0
        ln = math.hypot(dx, dy) or 1
        nx, ny = -dy / ln * 34, dx / ln * 34
        dp.line([(x - nx, y - ny), (x + nx, y + ny)], fill=255, width=7)
        for side in (1, -1):
            dr.line([(x + nx * side * 1.05 - dx / ln * 7, y + ny * side * 1.05 - dy / ln * 7),
                     (x + nx * side * 1.05 + dx / ln * 7, y + ny * side * 1.05 + dy / ln * 7)], fill=255, width=5)
    if not found:
        return img
    img = apply_ink(img, planks.filter(ImageFilter.GaussianBlur(0.6)), (150, 112, 70), 0.85)
    return apply_ink(img, rails.filter(ImageFilter.GaussianBlur(0.6)), INK, 0.8)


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
    img, water = water_bodies(img, m, near, rng)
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
    img = road(img, entry, rng)
    if not m["dry"]:
        img = bridges(img, path, water)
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
