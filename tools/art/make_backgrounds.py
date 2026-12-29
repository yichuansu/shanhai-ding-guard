#!/usr/bin/env python3
"""按战场地图数据生成古籍舆图 × 淡墨山水风格的战场背景，以及通用的宣纸底图。

    pip install pillow numpy
    python3 tools/art/make_backgrounds.py

输出：
  art/backgrounds/maps/<地图>.jpg  (宽+600)×(高+360)：中间是地图的设计画面（一般 2200×1080），四周 300/180 出血
  art/backgrounds/paper.jpg        1920×1080 宣纸底，给路线图、图鉴等界面用

设计原则：
  - 严格读取 content/maps/*.tres，保证路径、鼎位、河流浅滩、木桥、山林与模拟层严丝合缝。
  - 冀州（中原暖赭古原、淡墨披麻皴土山、规整浅墨田垄）与青州（东海青绿山岚、石青叠嶂、古籍海浪纹）
    形成鲜明地域氛围差，同时整体克制低饱和，绝不抢夺五行异兽的视觉焦点。
  - 鼎位改绘为双层青石祭台 + 云雷暗纹 + 柔和落影；涉水浅滩绘出水中踏脚卵石与水纹，让玩法机制一目了然。
  - 地图左右镜像时游戏里直接翻转这张图，所以画面里不放文字。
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

# 冀州暖赭古原，青州东海青绿山岚
REGION_STYLE = {
    "jizhou": {
        "paper_tint": (241, 234, 219),
        "mountain_wash": (102, 97, 86),
        "mountain_ridge": (42, 46, 42),
        "tree_leaf": (76, 94, 72),
        "field": (196, 168, 112),
        "fields": True,
        "road_core": (212, 191, 145),
        "road_shoulder": (206, 189, 148),
    },
    "qingzhou": {
        "paper_tint": (235, 235, 224),
        "mountain_wash": (76, 102, 98),
        "mountain_ridge": (34, 48, 46),
        "tree_leaf": (52, 88, 76),
        "field": (150, 170, 140),
        "fields": False,
        "road_core": (208, 192, 152),
        "road_shoulder": (198, 186, 152),
    },
}
WATER = palette.hex_to_rgb(palette.ELEMENTS["shui"][2])
WATER_LINE = palette.hex_to_rgb(palette.ELEMENTS["shui"][1])
WATER_LIGHT = (172, 195, 198)
WATER_DEEP = (106, 138, 148)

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
        "rivers": [smooth(_extend_at_edges(r, 700, (int(w), int(h))), 3) for r in arrays("rivers")],
        "lakes": [smooth_closed(l) for l in arrays("lakes")], "seas": arrays("seas"),
        "river_width": float(scalar("river_width", "60")), "dry": scalar("dry", "false") == "true",
        "woods": [(x + OX, y + OY, r) for x, y, r in packed("woods", "Vector3", 3)],
        "peaks": [(x + OX, y + OY, pw, ph) for x, y, pw, ph in packed("peaks", "Vector4", 4)],
    }


def noise_field(size, scale, seed):
    """0–1 的低频噪声场（scale 是起伏的大致像素尺度）。"""
    rng = np.random.default_rng(seed)
    w, h = size
    small = rng.random((max(h // scale, 2) + 2, max(w // scale, 2) + 2)).astype(np.float32)
    big = Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    return np.array(big, np.float32) / 255.0


def paper(width, height, seed, tint=None):
    """温润古宣纸底：双频泛黄云纹、细腻纸粒、竹帘横纹与极淡纸纤维。"""
    rng = np.random.default_rng(seed)
    base_rgb = np.array(tint if tint else PAPER, np.float32)
    base = np.ones((height, width, 3), np.float32) * base_rgb

    # 大尺度纸色古旧起伏
    low1 = noise_field((width, height), 140, seed + 1) - 0.5
    low2 = noise_field((width, height), 38, seed + 2) - 0.5
    base += low1[..., None] * np.array([14.0, 12.0, 9.0], np.float32)
    base += low2[..., None] * 6.5

    # 极淡的宣纸手工帘纹（水平细密微起伏，增加纸本触感）
    y_idx = np.arange(height, dtype=np.float32)
    laid = (np.sin(y_idx * (math.tau / 7.0)) * 1.1)[:, None, None]
    base += laid

    # 细纸颗粒
    base += rng.normal(0, 1.9, (height, width, 1)).astype(np.float32)
    img = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8))

    # 宣纸短纤维
    fibers = Image.new("L", (width, height), 0)
    d = ImageDraw.Draw(fibers)
    r = random.Random(seed)
    for _ in range(width * height // 2400):
        x, y = r.uniform(0, width), r.uniform(0, height)
        a, ln = r.uniform(0, math.pi), r.uniform(7, 24)
        d.line([(x, y), (x + math.cos(a) * ln, y + math.sin(a) * ln)], fill=r.randint(16, 38), width=1)
    shade = Image.new("RGB", (width, height), (154, 138, 112))
    img = Image.composite(shade, img, fibers.filter(ImageFilter.GaussianBlur(0.7)))
    return img


def ink_layer(size):
    return Image.new("L", size, 0)


def apply_ink(img, mask, color, strength=1.0):
    color_img = Image.new("RGB", img.size, color)
    if strength != 1.0:
        mask = mask.point(lambda v: int(v * strength))
    return Image.composite(color_img, img, mask)


def _ridge_curve(cx, cy, width, height, rng, steps=28):
    """生成自然连绵的中国山水峰峦轮廓线（多谐波叠加而非生硬折线）。"""
    skew = rng.uniform(-0.18, 0.18)
    p2 = rng.uniform(0.0, math.tau)
    p3 = rng.uniform(0.0, math.tau)
    a2 = rng.uniform(0.08, 0.18)
    a3 = rng.uniform(0.04, 0.10)
    pts = []
    for i in range(steps + 1):
        t = i / steps
        # 偏心主峰包络
        u = math.sin(t * math.pi)
        skew_mod = 1.0 + skew * math.sin(t * math.tau)
        h_val = (u ** 1.35) * skew_mod * (1.0 + a2 * math.sin(t * 5.0 + p2) + a3 * math.sin(t * 9.0 + p3))
        h_val = max(0.0, h_val)
        pts.append((cx - width / 2.0 + width * t, cy - height * h_val))
    return pts


def draw_mountain(d_wash, d_ridge, d_moss, rng, cx, cy, width, height, is_hero=False):
    """中国古籍刻本山水峰峦：主峰+侧翼叠嶂+披麻皴长曲线+山顶墨苔点+山脚留白雾岚。"""
    # 后层远岫（较淡，拉开纵深）
    sub_off_x = rng.choice((-1, 1)) * width * rng.uniform(0.18, 0.30)
    sub_pts = _ridge_curve(cx + sub_off_x, cy + height * 0.08, width * 0.72, height * 0.72, rng, 22)
    sub_poly = sub_pts + [(sub_pts[-1][0], cy + 20), (sub_pts[0][0], cy + 20)]
    d_wash.polygon(sub_poly, fill=int(rng.uniform(28, 46)))
    d_ridge.line(sub_pts, fill=105, width=2, joint="curve")

    # 主峰
    pts = _ridge_curve(cx, cy, width, height, rng, 30)
    # 主峰淡墨山体（顶部较深、向山脚渐淡留白，由外层垂直衰减实现云岚感）
    poly = pts + [(cx + width / 2.0, cy + 16), (cx - width / 2.0, cy + 16)]
    d_wash.polygon(poly, fill=int(rng.uniform(52, 82) if is_hero else rng.uniform(38, 66)))

    # 刻本山脊墨线：先画主脊，再于向阴侧画分叉脊线
    d_ridge.line(pts, fill=185 if is_hero else 148, width=3, joint="curve")

    # 主脊垂落分脉（仿刻本山水主脉线）
    peak_i = min(range(len(pts)), key=lambda i: pts[i][1])
    px, py = pts[peak_i]
    spine = [(px, py)]
    cur_x, cur_y = px, py
    lean = rng.choice((-1, 1))
    for k in range(1, 6):
        cur_x += lean * width * rng.uniform(0.025, 0.05)
        cur_y += height * rng.uniform(0.12, 0.17)
        spine.append((cur_x, cur_y))
    d_ridge.line(spine, fill=135, width=2, joint="curve")

    # 披麻皴（沿山势顺滑斜落的柔和细墨笔触，右侧向阴密集，左侧向阳留白）
    cun_count = max(8, int(width / 26))
    for _ in range(cun_count):
        idx = rng.randint(4, len(pts) - 5)
        rx, ry = pts[idx]
        t_pos = idx / (len(pts) - 1)
        # 顺着山坡左右自然外倾
        slope_dir = -1.0 if t_pos < 0.45 else 1.0
        start_y = ry + rng.uniform(8, max(12, (cy - ry) * 0.42))
        seg_len = rng.uniform(22, min(68, max(26, (cy - start_y) * 0.85)))
        cx0, cy0 = rx + rng.uniform(-10, 10), start_y
        cx1 = cx0 + slope_dir * seg_len * rng.uniform(0.28, 0.55)
        cy1 = cy0 + seg_len * 0.55
        cx2 = cx1 + slope_dir * seg_len * rng.uniform(0.32, 0.6)
        cy2 = cy0 + seg_len
        alpha_v = int(rng.uniform(75, 130) * (1.2 if t_pos > 0.45 else 0.72))
        d_ridge.line([(cx0, cy0), (cx1, cy1), (cx2, cy2)], fill=min(175, alpha_v), width=2, joint="curve")

    # 传统山水“点苔”：沿山脊与分脉点缀数颗苍润小墨点
    for _ in range(rng.randint(5, 11)):
        idx = rng.randint(3, len(pts) - 4)
        mx = pts[idx][0] + rng.uniform(-12, 12)
        my = pts[idx][1] + rng.uniform(-3, 18)
        rx = rng.uniform(3.0, 5.5)
        ry = rng.uniform(1.8, 3.2)
        d_moss.ellipse([mx - rx, my - ry, mx + rx, my + ry], fill=rng.randint(135, 195))


def mountains(size, avoid, rng, count, peaks=()):
    """远山：先画地图指定的山峰，再于避让区域外错落点缀远岫，山脚自然晕入云岚留白。"""
    wash = ink_layer(size)
    ridges = ink_layer(size)
    moss = ink_layer(size)
    dw, dr, dm = ImageDraw.Draw(wash), ImageDraw.Draw(ridges), ImageDraw.Draw(moss)
    for (x, y, w, h) in peaks:
        draw_mountain(dw, dr, dm, rng, x, y, w, h, is_hero=True)
    av = np.array(avoid)
    placed = []
    tries = 0
    while len(placed) < count and tries < count * 50:
        tries += 1
        cx, cy = rng.uniform(60, size[0] - 60), rng.uniform(80, size[1] - 40)
        width, height = rng.uniform(240, 480), rng.uniform(95, 200)
        x0, x1 = int(max(cx - width / 2, 0)), int(min(cx + width / 2, size[0] - 1))
        y0, y1 = int(max(cy - height, 0)), int(min(cy + 16, size[1] - 1))
        if x1 <= x0 or y1 <= y0 or av[y0:y1, x0:x1].mean() > 2:
            continue
        if any(math.dist((cx, cy), q) < 220 for q in placed):
            continue
        draw_mountain(dw, dr, dm, rng, cx, cy, width, height, is_hero=False)
        placed.append((cx, cy))

    # 山体柔和墨晕，并用低频云岚噪声在山脚局部留白
    wash_blur = np.array(wash.filter(ImageFilter.GaussianBlur(14)), np.float32)
    mist = 0.45 + 0.55 * noise_field(size, 150, 77)
    wash_img = Image.fromarray(np.clip(wash_blur * mist, 0, 255).astype(np.uint8))
    return wash_img, ridges.filter(ImageFilter.GaussianBlur(0.7)), moss.filter(ImageFilter.GaussianBlur(0.6))


def trees(size, woods, avoid, rng):
    """古籍刻本松柏林：苍劲曲折墨干 + 分层横展松针扇簇，绝非模糊圆点棉签。"""
    trunk_layer, leaf_wash, leaf_ink = ink_layer(size), ink_layer(size), ink_layer(size)
    dt, dw, di = ImageDraw.Draw(trunk_layer), ImageDraw.Draw(leaf_wash), ImageDraw.Draw(leaf_ink)
    av = np.array(avoid)
    for (wx, wy, r) in woods:
        placed = []
        target = max(6, int(r * r / 1200))
        for _ in range(target * 4):
            if len(placed) >= target:
                break
            a, dist = rng.uniform(0, math.tau), r * math.sqrt(rng.random())
            x, y = wx + math.cos(a) * dist, wy + math.sin(a) * dist * 0.68
            if not (20 <= x < size[0] - 20 and 40 <= y < size[1] - 20) or av[int(y), int(x)] > 0:
                continue
            if any(math.dist((x, y), q) < 26 for q in placed):
                continue
            placed.append((x, y))
            h = rng.uniform(52, 86)
            lean = rng.uniform(-10, 10)
            mid_x = x + lean * 0.4 + rng.uniform(-6, 6)
            mid_y = y - h * 0.52
            top_x = x + lean
            top_y = y - h
            # 苍劲双折树干与分枝
            dt.line([(x, y), (mid_x, mid_y), (top_x, top_y)], fill=220, width=4, joint="curve")
            b1_dir = -1 if rng.random() < 0.5 else 1
            b1 = (mid_x + b1_dir * h * 0.28, mid_y - h * 0.14)
            b2 = (top_x - b1_dir * h * 0.24, top_y + h * 0.18)
            dt.line([(mid_x, mid_y), b1], fill=190, width=3)
            dt.line([(top_x, top_y + h * 0.24), b2], fill=190, width=2)

            # 古画松盖：3–4 团扁平横展的松针簇（底色淡染 + 刻本扇形针线）
            crowns = [
                (top_x, top_y, rng.uniform(22, 32), rng.uniform(10, 14)),
                (b1[0], b1[1], rng.uniform(18, 26), rng.uniform(9, 13)),
                (b2[0], b2[1], rng.uniform(16, 24), rng.uniform(8, 12)),
            ]
            for (cx, cy, rx, ry) in crowns:
                dw.ellipse([cx - rx, cy - ry, cx + rx, cy + ry * 0.7], fill=rng.randint(135, 195))
                # 放射状细松针与松盖顶弧
                di.arc([cx - rx, cy - ry, cx + rx, cy + ry], 195, 345, fill=185, width=2)
                for n in range(7):
                    ang = math.radians(200 + n * 23 + rng.uniform(-5, 5))
                    di.line([(cx, cy + ry * 0.2), (cx + math.cos(ang) * rx * 0.95, cy + math.sin(ang) * ry * 1.05)], fill=175, width=1)
    return (
        trunk_layer.filter(ImageFilter.GaussianBlur(0.5)),
        leaf_wash.filter(ImageFilter.GaussianBlur(1.4)),
        leaf_ink.filter(ImageFilter.GaussianBlur(0.4)),
    )


def tufts(size, avoid, rng, count, seed=19):
    """疏密有致的野草与点苔：由噪声场门控成片聚落，保留大片宣纸呼吸感，不再满屏撒蚂蚁。"""
    layer = ink_layer(size)
    d = ImageDraw.Draw(layer)
    av = np.array(avoid)
    cluster = noise_field(size, 180, seed + 51)
    for _ in range(count):
        x, y = rng.uniform(0, size[0] - 1), rng.uniform(0, size[1] - 1)
        ix, iy = int(x), int(y)
        if av[iy, ix] > 0 or cluster[iy, ix] < 0.54:
            continue
        blades = rng.randint(3, 6)
        base_v = rng.randint(85, 135)
        for k in range(blades):
            dx = (k - blades / 2.0) * 4.2
            h = rng.uniform(9, 20)
            bend = dx * 1.4 + rng.uniform(-3, 3)
            d.line([(x + dx, y), (x + bend, y - h)], fill=base_v, width=2)
    return layer.filter(ImageFilter.GaussianBlur(0.5))


def waves(size, avoid, rng, region_mask):
    """古籍刻本海浪纹：错落轻柔的同心鳞浪弧，疏密自然。"""
    layer = ink_layer(size)
    d = ImageDraw.Draw(layer)
    av, rm = np.array(avoid), np.array(region_mask)
    gate = noise_field(size, 160, 83)
    for y in range(0, size[1], 44):
        offset = (y // 44) % 2 * 42
        for x in range(-80 + offset, size[0], 84):
            ix, iy = max(min(x, size[0] - 1), 0), min(y, size[1] - 1)
            if rm[iy, ix] == 0 or av[iy, ix] > 0 or gate[iy, ix] < 0.25:
                continue
            strength = int(75 + 55 * gate[iy, ix])
            for r in (34, 23, 12):
                d.arc([x - r, y - r, x + r, y + r], 190, 350, fill=strength, width=2)
    return layer.filter(ImageFilter.GaussianBlur(0.6))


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
    """边缘的干笔：沿边一圈，浓淡由两层不同尺度的噪声连续调制（大处时有时无、细处飞白）。"""
    edge = np.clip(np.array(mask.filter(ImageFilter.MaxFilter(width)), np.int16) - np.array(mask, np.int16), 0, 255).astype(np.float32)
    big = np.clip((noise_field(mask.size, scale, seed) - 0.40) * 2.6, 0, 1)
    small = 0.45 + 0.55 * noise_field(mask.size, fine, seed + 1)
    return Image.fromarray((edge * big * small).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))


def ragged(mask, seed, scale=14, amount=0.38, soft=1.6):
    """把带子的边弄毛：模糊后加噪声再取阈值，边缘像干笔擦出来的。"""
    arr = np.array(mask.filter(ImageFilter.GaussianBlur(4)), np.float32) / 255.0
    n = noise_field(mask.size, scale, seed)
    arr = np.clip((arr + (n - 0.5) * amount - 0.5) * 6 + 0.5, 0, 1)
    return Image.fromarray((arr * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(soft))


def road(img, path, rng, seed=0, water=None, style=None):
    """古道：暖赭淡土色、宽窄起伏、边缘干笔飞白、断续车辙与碎石；过河浅滩处显露踏脚卵石。"""
    size = img.size
    style = style or REGION_STYLE["jizhou"]
    ph1, ph2 = rng.uniform(0, 6.3), rng.uniform(0, 6.3)
    width = lambda s_, t: 64 + 9 * math.sin(s_ / 210 + ph1) + 5 * math.sin(s_ / 67 + ph2)
    core_raw = ragged(band(size, path, width), seed + 1)
    core = core_raw
    wet_mask = None
    if water is not None:
        w_arr = np.array(water.filter(ImageFilter.GaussianBlur(6)), np.float32) / 255.0
        wet_mask = w_arr
        wet = 1.0 - 0.78 * w_arr
        core = Image.fromarray((np.array(core_raw, np.float32) * wet).astype(np.uint8))

    # 路肩柔和过渡
    shoulder = band(size, path, lambda s_, t: width(s_, t) + 38).filter(ImageFilter.GaussianBlur(16))
    if wet_mask is not None:
        shoulder = Image.fromarray((np.array(shoulder, np.float32) * (1.0 - 0.8 * wet_mask)).astype(np.uint8))
    img = apply_ink(img, shoulder, style["road_shoulder"], 0.34)

    tone = 0.62 + 0.34 * noise_field(size, 64, seed + 2)
    alpha = Image.fromarray((np.array(core, np.float32) * tone).astype(np.uint8))
    img = apply_ink(img, alpha, style["road_core"])

    # 路面细砂砾与青石板碎点
    dots = ink_layer(size)
    d = ImageDraw.Draw(dots)
    cm = np.array(core)
    for _ in range(5200):
        x, y = rng.uniform(0, size[0] - 1), rng.uniform(0, size[1] - 1)
        if cm[int(y), int(x)] > 170:
            r = rng.uniform(0.8, 2.1)
            d.ellipse([x - r, y - r * 0.75, x + r, y + r * 0.75], fill=rng.randint(35, 80))
    img = apply_ink(img, dots, (124, 104, 74))

    # 浅滩踏脚卵石与水波：让玩家一眼看清涉水路段
    if water is not None:
        ford_stones = ink_layer(size)
        ford_rim = ink_layer(size)
        ds, drs = ImageDraw.Draw(ford_stones), ImageDraw.Draw(ford_rim)
        raw_arr = np.array(core_raw)
        w_bin = np.array(water) > 120
        ford_zone = (raw_arr > 150) & w_bin
        ys, xs = np.nonzero(ford_zone)
        if len(xs) > 0:
            placed_s = []
            for _ in range(min(220, len(xs) // 45 + 18)):
                k = rng.randrange(len(xs))
                sx, sy = float(xs[k]), float(ys[k])
                if any(math.dist((sx, sy), q) < 16 for q in placed_s):
                    continue
                placed_s.append((sx, sy))
                rx, ry = rng.uniform(5.0, 9.5), rng.uniform(3.2, 6.0)
                ds.ellipse([sx - rx, sy - ry, sx + rx, sy + ry], fill=215)
                drs.arc([sx - rx - 1, sy - ry - 1, sx + rx + 1, sy + ry + 1], 10, 175, fill=190, width=2)
            img = apply_ink(img, ford_stones.filter(ImageFilter.GaussianBlur(0.5)), (204, 194, 168), 0.78)
            img = apply_ink(img, ford_rim.filter(ImageFilter.GaussianBlur(0.5)), (72, 92, 96), 0.65)

    # 车辙：两道断续的细土纹
    ruts = ink_layer(size)
    dr = ImageDraw.Draw(ruts)
    sm = resample(path, 6)
    gate = noise_field(size, 44, seed + 3)
    for side in (-12, 12):
        seg = []
        for i in range(1, len(sm) - 1):
            (x0, y0, _a), (x1, y1, _b) = sm[i - 1], sm[i + 1]
            ln = math.hypot(x1 - x0, y1 - y0) or 1
            x, y = sm[i][0] - (y1 - y0) / ln * side, sm[i][1] + (x1 - x0) / ln * side
            if 0 <= x < size[0] and 0 <= y < size[1] and gate[int(y), int(x)] > 0.46 and cm[int(y), int(x)] > 140:
                seg.append((x, y))
            else:
                if len(seg) > 2:
                    dr.line(seg, fill=105, width=2)
                seg = []
        if len(seg) > 2:
            dr.line(seg, fill=105, width=2)
    img = apply_ink(img, ruts.filter(ImageFilter.GaussianBlur(1.1)), (146, 122, 86), 0.58)

    # 路边干笔飞白
    return apply_ink(img, brush_edge(core, seed + 4, width=3, scale=85), INK, 0.30)


def roads_multi(img, paths, rng, seed=0, style=None):
    """多路合流 / 四方围鼎古道：先合并所有支路蒙版再统一铺路肩、干笔飞白与砂砾，交汇处浑然一体无接缝。"""
    size = img.size
    style = style or REGION_STYLE["jizhou"]
    core_arr = np.zeros((size[1], size[0]), dtype=np.uint8)
    shoulder_arr = np.zeros((size[1], size[0]), dtype=np.uint8)
    for idx, p in enumerate(paths):
        ph1, ph2 = rng.uniform(0, 6.3), rng.uniform(0, 6.3)
        width = lambda s_, t, p1=ph1, p2=ph2: 64 + 8 * math.sin(s_ / 210 + p1) + 4 * math.sin(s_ / 67 + p2)
        b_core = np.array(band(size, p, width))
        b_sh = np.array(band(size, p, lambda s_, t, w=width: w(s_, t) + 38))
        core_arr = np.maximum(core_arr, b_core)
        shoulder_arr = np.maximum(shoulder_arr, b_sh)

    core = ragged(Image.fromarray(core_arr), seed + 1)
    shoulder = Image.fromarray(shoulder_arr).filter(ImageFilter.GaussianBlur(16))
    img = apply_ink(img, shoulder, style["road_shoulder"], 0.34)

    tone = 0.62 + 0.34 * noise_field(size, 64, seed + 2)
    alpha = Image.fromarray((np.array(core, np.float32) * tone).astype(np.uint8))
    img = apply_ink(img, alpha, style["road_core"])

    # 路面细砂砾与青石板碎点
    dots = ink_layer(size)
    d = ImageDraw.Draw(dots)
    cm = np.array(core)
    for _ in range(7200):
        x, y = rng.uniform(0, size[0] - 1), rng.uniform(0, size[1] - 1)
        if cm[int(y), int(x)] > 170:
            r = rng.uniform(0.8, 2.1)
            d.ellipse([x - r, y - r * 0.75, x + r, y + r * 0.75], fill=rng.randint(35, 80))
    img = apply_ink(img, dots, (124, 104, 74))

    # 各支路断续车辙
    ruts = ink_layer(size)
    dr = ImageDraw.Draw(ruts)
    gate = noise_field(size, 44, seed + 3)
    for p in paths:
        sm = resample(p, 6)
        for side in (-12, 12):
            seg = []
            for i in range(1, len(sm) - 1):
                (x0, y0, _a), (x1, y1, _b) = sm[i - 1], sm[i + 1]
                ln = math.hypot(x1 - x0, y1 - y0) or 1
                x, y = sm[i][0] - (y1 - y0) / ln * side, sm[i][1] + (x1 - x0) / ln * side
                if 0 <= x < size[0] and 0 <= y < size[1] and gate[int(y), int(x)] > 0.46 and cm[int(y), int(x)] > 140:
                    seg.append((x, y))
                else:
                    if len(seg) > 2:
                        dr.line(seg, fill=105, width=2)
                    seg = []
            if len(seg) > 2:
                dr.line(seg, fill=105, width=2)
    img = apply_ink(img, ruts.filter(ImageFilter.GaussianBlur(1.1)), (146, 122, 86), 0.56)

    # 路边干笔飞白
    return apply_ink(img, brush_edge(core, seed + 4, width=3, scale=85), INK, 0.30), core


def edge_tufts(size, path, rng, count, water=None, avoid_mask=None):
    """路边的草：三五成丛贴着路肩生长，让古道自然融进山野。"""
    layer = ink_layer(size)
    d = ImageDraw.Draw(layer)
    sm = resample(path, 10)
    for _ in range(count):
        i = rng.randrange(1, len(sm) - 1)
        (x0, y0, _a), (x1, y1, _b) = sm[i - 1], sm[i + 1]
        ln = math.hypot(x1 - x0, y1 - y0) or 1
        off = rng.choice((-1, 1)) * rng.uniform(34, 50)
        x, y = sm[i][0] - (y1 - y0) / ln * off, sm[i][1] + (x1 - x0) / ln * off
        if not (0 <= x < size[0] and 0 <= y < size[1]):
            continue
        if water is not None and water.getpixel((int(x), int(y))) > 20:
            continue
        if avoid_mask is not None and avoid_mask.getpixel((int(x), int(y))) > 40:
            continue
        for k in range(rng.randint(3, 5)):
            dx = (k - 2) * 4
            d.line([(x + dx, y), (x + dx * 1.5 + rng.uniform(-3, 3), y - rng.uniform(8, 17))], fill=125, width=2)
    return layer.filter(ImageFilter.GaussianBlur(0.5))


def platforms(img, slots, rng):
    """古朴青石祭台鼎位：双层透视石台 + 柔和落影 + 暗刻青铜内环与四方榫纹，彻底告别灰圆饼。"""
    # 先在独立蒙版上画柔和地面落影
    shadow = ink_layer(img.size)
    ds = ImageDraw.Draw(shadow)
    for (x, y) in slots:
        cy = y + 24
        ds.ellipse([x - 58, cy - 22, x + 58, cy + 40], fill=130)
    img = apply_ink(img, shadow.filter(ImageFilter.GaussianBlur(10)), (96, 86, 68), 0.42)

    d = ImageDraw.Draw(img)
    stone_rim = (128, 120, 104)
    stone_top = (196, 187, 166)
    stone_inner = (182, 173, 152)
    bronze_engrave = (132, 104, 62)
    stone_hi = (228, 221, 203)

    for (x, y) in slots:
        cy = y + 22
        # 下层石阶厚边
        d.ellipse([x - 54, cy - 24, x + 54, cy + 36], fill=stone_rim, outline=INK, width=3)
        # 上层青石台面
        d.ellipse([x - 50, cy - 30, x + 50, cy + 25], fill=stone_top, outline=INK, width=3)
        # 顶面西北向微亮石边
        d.arc([x - 45, cy - 26, x + 45, cy + 20], 195, 330, fill=stone_hi, width=3)
        # 内嵌浅凹祭坛圆面
        d.ellipse([x - 36, cy - 20, x + 36, cy + 16], fill=stone_inner, outline=bronze_engrave, width=2)
        # 中心暗刻青铜细环与四方古刻榫印
        d.ellipse([x - 18, cy - 10, x + 18, cy + 7], outline=(*bronze_engrave,), width=2)
        # 四向青铜刻度线
        d.line([(x, cy - 20), (x, cy - 12)], fill=bronze_engrave, width=2)
        d.line([(x, cy + 9), (x, cy + 16)], fill=bronze_engrave, width=2)
        d.line([(x - 35, cy - 2), (x - 22, cy - 2)], fill=bronze_engrave, width=2)
        d.line([(x + 22, cy - 2), (x + 35, cy - 2)], fill=bronze_engrave, width=2)
        # 极细微的自然石纹
        a0 = rng.uniform(0, math.tau)
        d.line([
            (x + math.cos(a0) * 38, cy - 2 + math.sin(a0) * 16),
            (x + math.cos(a0) * 28, cy - 2 + math.sin(a0) * 11),
        ], fill=(122, 114, 98), width=1)
    return img


def vignette(img, region="jizhou"):
    w, h = img.size
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).ellipse([-w * 0.14, -h * 0.18, w * 1.14, h * 1.18], fill=255)
    m = m.filter(ImageFilter.GaussianBlur(170))
    edge_col = (196, 184, 158) if region == "jizhou" else (186, 192, 178)
    dark = Image.new("RGB", (w, h), edge_col)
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
    merged = []
    for a_, b_ in spans:
        if merged and a_ - merged[-1][1] < 20:
            merged[-1] = (merged[-1][0], b_)
        else:
            merged.append((a_, b_))
    return [(round(a_), round(b_)) for a_, b_ in merged if b_ - a_ >= 15]


def reeds(size, water, avoid, rng):
    """水边芦苇：岸边一丛丛细长的墨线与苇穗，微微斜着。"""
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
        if any(math.dist((x, y), q) < 170 for q in placed):
            continue
        placed.append((x, y))
        lean = rng.uniform(-0.35, 0.35)
        for _j in range(rng.randint(4, 8)):
            bx = x + rng.uniform(-16, 16)
            h = rng.uniform(22, 44)
            d.line([(bx, y), (bx + lean * h, y - h)], fill=170, width=2)
            if rng.random() < 0.45:
                d.ellipse([bx + lean * h - 2.5, y - h - 7, bx + lean * h + 2.5, y - h + 1], fill=175)
    return layer.filter(ImageFilter.GaussianBlur(0.5))


def water_bodies(img, m, near, rng, seed=0):
    """海、湖、河：淡墨青色晕染（中深岸浅）+ 毛糙淡墨岸线 + 顺流刻本细水线；干涸河床画灰白龟裂。"""
    size = img.size
    river = ink_layer(size)
    for k, r in enumerate(m["rivers"]):
        river = Image.fromarray(np.maximum(np.array(river), np.array(river_band(size, r, m["river_width"], seed + k))))
    if m["dry"]:
        bed = river.filter(ImageFilter.GaussianBlur(5))
        img = apply_ink(img, bed, (194, 191, 180), 0.9)
        cracks = ink_layer(size)
        dc = ImageDraw.Draw(cracks)
        rv = np.array(river)
        ys, xs = np.nonzero(rv > 0)
        for _ in range(min(len(xs) // 125, 2400)):
            k = rng.randrange(len(xs))
            x, y = float(xs[k]), float(ys[k])
            a = rng.uniform(0, math.tau)
            pts = [(x, y)]
            for _s in range(3):
                a += rng.uniform(-0.9, 0.9)
                x, y = x + math.cos(a) * 9, y + math.sin(a) * 9
                pts.append((x, y))
            dc.line(pts, fill=205, width=2)
        cracks = Image.fromarray((np.array(cracks) * (rv > 0)).astype(np.uint8))
        img = apply_ink(img, cracks, (98, 93, 84), 0.65)
        bank = ink_layer(size)
        for k, r in enumerate(m["rivers"]):
            bank = Image.fromarray(np.maximum(np.array(bank), np.array(river_band(size, r, m["river_width"], seed + k, extra=8))))
        edge = np.clip(np.array(bank, np.int16) - rv, 0, 255).astype(np.uint8)
        noise = (np.random.default_rng(5).random(edge.shape) > 0.45).astype(np.uint8)
        img = apply_ink(img, Image.fromarray(edge * noise).filter(ImageFilter.GaussianBlur(0.8)), INK, 0.48)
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

    # 墨青水晕：近岸浅、中泓深
    img = apply_ink(img, water.filter(ImageFilter.GaussianBlur(6)), WATER_LIGHT, 0.58)
    depth = np.array(water.filter(ImageFilter.MinFilter(15)).filter(ImageFilter.GaussianBlur(14)), np.float32)
    depth *= 0.55 + 0.45 * noise_field(size, 90, seed + 31)
    img = apply_ink(img, Image.fromarray(depth.astype(np.uint8)), WATER_DEEP, 0.42)
    # 岸线干笔
    img = apply_ink(img, brush_edge(water, seed + 32, width=5, scale=70), INK, 0.48)

    # 河里顺流细墨线
    lines = ink_layer(size)
    dl = ImageDraw.Draw(lines)
    rv = np.array(river)
    for r in m["rivers"]:
        sm = resample(r, 8)
        if len(sm) < 4:
            continue
        for _ in range(int(sm[-1][2] / 95)):
            i0 = rng.randrange(1, len(sm) - 2)
            n = rng.randint(12, 36)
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
    img = apply_ink(img, lines.filter(ImageFilter.GaussianBlur(0.6)), (66, 94, 100), 0.48)

    # 湖面短波纹
    ripples = ink_layer(size)
    dp = ImageDraw.Draw(ripples)
    lv = np.array(lakes)
    ys, xs = np.nonzero(lv > 220)
    for _ in range(min(len(xs) // 2200, 120)):
        k = rng.randrange(len(xs))
        x, y = float(xs[k]), float(ys[k])
        w_ = rng.uniform(26, 62)
        dp.arc([x - w_, y - 6, x + w_, y + 6], 200, 340, fill=255, width=2)
    img = apply_ink(img, ripples.filter(ImageFilter.GaussianBlur(0.6)), (66, 94, 100), 0.42)

    # 海水鳞浪纹
    img = apply_ink(img, waves(size, near, rng, sea), WATER_LINE, 0.36)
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
    """交叉处后走的那段画成木桥：先压一道阴影，再铺木桥面、横木板、两侧栏杆望柱。"""
    idx, arc = crossings(path)
    for j in idx:
        sub = [p for k, p in enumerate(path) if abs(arc[k] - arc[j]) <= 120]
        if len(sub) < 2:
            continue
        shadow = ink_layer(img.size)
        ImageDraw.Draw(shadow).line([(x + 6, y + 10) for x, y in sub], fill=255, width=78, joint="curve")
        img = apply_ink(img, shadow.filter(ImageFilter.GaussianBlur(12)), (108, 96, 78), 0.38)
        deck = ink_layer(img.size)
        ImageDraw.Draw(deck).line(sub, fill=255, width=64, joint="curve")
        img = apply_ink(img, deck.filter(ImageFilter.GaussianBlur(1.4)), (192, 164, 120), 0.92)
        planks, rails = ink_layer(img.size), ink_layer(img.size)
        dp, dr = ImageDraw.Draw(planks), ImageDraw.Draw(rails)
        for k in range(1, len(sub) - 1, 2):
            (x0, y0), (x1, y1) = sub[k - 1], sub[k + 1]
            x, y = sub[k]
            ln = math.hypot(x1 - x0, y1 - y0) or 1
            nx, ny = -(y1 - y0) / ln * 32, (x1 - x0) / ln * 32
            dp.line([(x - nx, y - ny), (x + nx, y + ny)], fill=210, width=2)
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
        img = apply_ink(img, planks, (118, 92, 62), 0.58)
        img = apply_ink(img, rails.filter(ImageFilter.GaussianBlur(0.8)), INK, 0.65)
    return img


def build_map(m, seed):
    style = REGION_STYLE.get(m["region"], REGION_STYLE["jizhou"])
    rng = random.Random(seed)
    W, H = m["size"][0] + 2 * BLEED_X, m["size"][1] + 2 * BLEED_Y
    path, slots = m["path"], m["slots"]
    img = paper(W, H, seed, tint=style["paper_tint"])

    avoid = ink_layer((W, H))
    da = ImageDraw.Draw(avoid)
    da.line(path, fill=255, width=215, joint="curve")
    for (x, y) in slots:
        da.ellipse([x - 105, y - 95, x + 105, y + 135], fill=255)
    near = ink_layer((W, H))
    ImageDraw.Draw(near).line(path, fill=255, width=150, joint="curve")

    img, water = water_bodies(img, m, near, rng, seed)
    if not m["dry"]:
        img = apply_ink(img, reeds((W, H), water, near, rng), (68, 84, 62), 0.78)

    # 山体避开路径、鼎位和水面
    avoid = Image.fromarray(np.maximum(np.array(avoid), np.array(water.filter(ImageFilter.MaxFilter(31)))))

    if style["fields"]:
        rows = ink_layer((W, H))
        dr = ImageDraw.Draw(rows)
        for _k in range(7):
            fx, fy = rng.uniform(220, W - 440), rng.uniform(200, H - 320)
            for j in range(7):
                dr.line([(fx, fy + j * 15), (fx + 230, fy + j * 15 - 26)], fill=62, width=3)
        rows_arr = np.array(rows) * (np.array(avoid) == 0)
        img = apply_ink(img, Image.fromarray(rows_arr.astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5)), style["field"], 0.72)

    wash, ridges, moss = mountains((W, H), avoid, rng, 15, m["peaks"])
    img = apply_ink(img, wash, style["mountain_wash"], 0.85)
    img = apply_ink(img, ridges, style["mountain_ridge"], 0.62)
    img = apply_ink(img, moss, style["mountain_ridge"], 0.55)

    trunks, leaf_wash, leaf_ink = trees((W, H), m["woods"], avoid, rng)
    img = apply_ink(img, leaf_wash, style["tree_leaf"], 0.76)
    img = apply_ink(img, leaf_ink, INK, 0.55)
    img = apply_ink(img, trunks, INK, 0.75)

    grass_avoid = Image.fromarray(np.maximum(np.array(near), np.array(water)))
    img = apply_ink(img, tufts((W, H), grass_avoid, rng, int(W * H / 11000), seed=seed), (74, 82, 64), 0.62)

    entry = _extend(path[:2], 900)[:2] + path[1:]
    img = road(img, entry, rng, seed, None if m["dry"] else water, style=style)
    img = apply_ink(img, edge_tufts((W, H), path, rng, int(len(path) * 0.9), water), (70, 80, 62), 0.58)
    img = overpasses(img, path)
    img = platforms(img, slots, rng)
    return vignette(img, region=m["region"])


# 与 run/run_rules.gd::_apply_routes 严格保持同一套设计坐标（2200×1080）
def _multi_route_specs():
    merge_trunk = [(960, 540), (1290, 540), (1460, 210), (1940, 210), (2040, 740), (1710, 920), (1390, 760)]
    merge_raw = [
        [(110, 260), (420, 260), (650, 90), (780, 540)] + merge_trunk,
        [(110, 820), (420, 820), (650, 990), (780, 540)] + merge_trunk,
    ]
    merge_slots = [
        (1050, 405), (1580, 640), (610, 325), (610, 755),
        (1080, 715), (1670, 370), (1830, 565), (315, 435),
    ]
    siege_raw = [
        [(95, 500), (390, 500), (360, 170), (810, 200), (740, 555), (1100, 555)],
        [(2105, 610), (1810, 610), (1840, 940), (1390, 910), (1460, 555), (1100, 555)],
        [(1210, 100), (1610, 100), (1650, 375), (1100, 320), (1100, 555)],
        [(990, 1010), (590, 1010), (550, 735), (1100, 790), (1100, 555)],
    ]
    siege_slots = [
        (940, 430), (1260, 680), (1250, 440), (950, 670),
        (580, 375), (1620, 735), (1410, 210), (790, 900),
    ]

    def shift(pts):
        return [(x + OX, y + OY) for x, y in pts]

    def shift_peaks(items):
        return [(x + OX, y + OY, w, h) for x, y, w, h in items]

    def shift_woods(items):
        return [(x + OX, y + OY, r) for x, y, r in items]

    return [
        {
            "id": "merge_jizhou", "region": "jizhou", "size": (2200, 1080),
            "paths": [smooth(shift(r)) for r in merge_raw],
            "extend_entries": [True, True],
            "slots": shift(merge_slots),
            "peaks": shift_peaks([
                (210, 665, 320, 125),
                (1140, 210, 420, 175),
                (2210, 240, 360, 165),
                (2180, 1040, 380, 160),
                (940, 1070, 380, 150),
            ]),
            "woods": shift_woods([
                (140, 585, 105), (1050, 200, 140), (1320, 990, 140), (2130, 440, 120), (470, 560, 100),
            ]),
        },
        {
            "id": "merge_qingzhou", "region": "qingzhou", "size": (2200, 1080),
            "paths": [smooth(shift(r)) for r in merge_raw],
            "extend_entries": [True, True],
            "slots": shift(merge_slots),
            "peaks": shift_peaks([
                (220, 665, 330, 130),
                (1160, 205, 440, 185),
                (2200, 240, 370, 175),
                (2180, 1045, 390, 165),
                (960, 1075, 390, 155),
            ]),
            "woods": shift_woods([
                (145, 585, 110), (1080, 205, 145), (1310, 985, 145), (2135, 450, 125), (480, 555, 105),
            ]),
        },
        {
            "id": "siege_jizhou", "region": "jizhou", "size": (2200, 1080),
            "paths": [smooth(shift(r)) for r in siege_raw],
            "extend_entries": [True, True, False, False],
            "slots": shift(siege_slots),
            "peaks": shift_peaks([
                (130, 250, 360, 155),
                (2060, 250, 380, 165),
                (140, 980, 400, 165),
                (2080, 990, 390, 165),
                (860, 165, 360, 145),
                (1360, 1050, 360, 145),
            ]),
            "woods": shift_woods([
                (210, 820, 140), (1990, 310, 140), (830, 175, 125), (1390, 960, 125), (150, 300, 120), (2050, 830, 125),
            ]),
        },
        {
            "id": "siege_qingzhou", "region": "qingzhou", "size": (2200, 1080),
            "paths": [smooth(shift(r)) for r in siege_raw],
            "extend_entries": [True, True, False, False],
            "slots": shift(siege_slots),
            "peaks": shift_peaks([
                (140, 255, 370, 165),
                (2050, 245, 390, 170),
                (150, 985, 410, 170),
                (2070, 990, 400, 170),
                (850, 170, 370, 150),
                (1370, 1050, 370, 150),
            ]),
            "woods": shift_woods([
                (215, 825, 145), (1985, 315, 145), (840, 180, 130), (1380, 955, 130), (155, 305, 125), (2045, 835, 130),
            ]),
        },
    ]


def build_multi_map(spec, seed):
    style = REGION_STYLE.get(spec["region"], REGION_STYLE["jizhou"])
    rng = random.Random(seed)
    W, H = spec["size"][0] + 2 * BLEED_X, spec["size"][1] + 2 * BLEED_Y
    paths, slots = spec["paths"], spec["slots"]
    extend_flags = spec.get("extend_entries", [True] * len(paths))
    img = paper(W, H, seed, tint=style["paper_tint"])

    # 山体与林木自动避开全部支路、8 座鼎位以及终点铜鼎区域
    avoid = ink_layer((W, H))
    da = ImageDraw.Draw(avoid)
    near = ink_layer((W, H))
    dn = ImageDraw.Draw(near)
    entries = []
    for idx, p in enumerate(paths):
        entry = (_extend(p[:2], 900)[:2] + p[1:]) if extend_flags[idx] else list(p)
        entries.append(entry)
        da.line(entry, fill=255, width=210, joint="curve")
        dn.line(entry, fill=255, width=145, joint="curve")
    for (x, y) in slots:
        da.ellipse([x - 108, y - 98, x + 108, y + 138], fill=255)
        dn.ellipse([x - 74, y - 62, x + 74, y + 82], fill=255)
    ding = paths[0][-1]
    da.ellipse([ding[0] - 125, ding[1] - 115, ding[0] + 125, ding[1] + 135], fill=255)
    dn.ellipse([ding[0] - 95, ding[1] - 85, ding[0] + 95, ding[1] + 105], fill=255)

    if style["fields"]:
        rows = ink_layer((W, H))
        dr = ImageDraw.Draw(rows)
        for _k in range(7):
            fx, fy = rng.uniform(220, W - 440), rng.uniform(200, H - 320)
            for j in range(7):
                dr.line([(fx, fy + j * 15), (fx + 230, fy + j * 15 - 26)], fill=62, width=3)
        rows_arr = np.array(rows) * (np.array(avoid) == 0)
        img = apply_ink(img, Image.fromarray(rows_arr.astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5)), style["field"], 0.72)

    wash, ridges, moss = mountains((W, H), avoid, rng, 14, spec["peaks"])
    img = apply_ink(img, wash, style["mountain_wash"], 0.85)
    img = apply_ink(img, ridges, style["mountain_ridge"], 0.62)
    img = apply_ink(img, moss, style["mountain_ridge"], 0.55)

    trunks, leaf_wash, leaf_ink = trees((W, H), spec["woods"], avoid, rng)
    img = apply_ink(img, leaf_wash, style["tree_leaf"], 0.76)
    img = apply_ink(img, leaf_ink, INK, 0.55)
    img = apply_ink(img, trunks, INK, 0.75)

    img = apply_ink(img, tufts((W, H), near, rng, int(W * H / 11500), seed=seed), (74, 82, 64), 0.62)

    img, road_core = roads_multi(img, entries, rng, seed, style=style)
    # 沿各条古道边缘补草簇，避开其他路面与青石祭台
    tuft_block = Image.fromarray(np.maximum(np.array(road_core), np.array(near.filter(ImageFilter.MinFilter(15)))))
    for p in paths:
        img = apply_ink(img, edge_tufts((W, H), p, rng, int(len(p) * 0.55), avoid_mask=road_core), (70, 80, 62), 0.56)
    img = platforms(img, slots, rng)
    return vignette(img, region=spec["region"])


def main():
    out = ROOT / "art" / "backgrounds" / "maps"
    out.mkdir(parents=True, exist_ok=True)
    only = set(sys.argv[1:])
    for tres in sorted((ROOT / "content" / "maps").glob("*.tres")):
        m = read_map(tres)
        if (only and m["id"] not in only) or len(m["path"]) < 2:
            continue
        img = build_map(m, seed=sum(map(ord, m["id"])))
        img.save(out / f"{m['id']}.jpg", quality=88)
        print(f"{m['id']} ({m['region']}) → {out / (m['id'] + '.jpg')}")
    for spec in _multi_route_specs():
        if only and spec["id"] not in only:
            continue
        img = build_multi_map(spec, seed=sum(map(ord, spec["id"])) * 3 + 17)
        img.save(out / f"{spec['id']}.jpg", quality=88)
        print(f"{spec['id']} ({spec['region']}) → {out / (spec['id'] + '.jpg')}")
    if not only:
        paper(1920, 1080, 7).save(ROOT / "art" / "backgrounds" / "paper.jpg", quality=90)
        print("宣纸底 → art/backgrounds/paper.jpg")


if __name__ == "__main__":
    main()
