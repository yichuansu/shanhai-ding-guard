#!/usr/bin/env python3
"""按战场数据生成宣纸、淡墨风格的战场背景，以及通用的宣纸底图。

    pip install pillow numpy
    python3 tools/art/make_backgrounds.py

输出：
  art/backgrounds/<州>.jpg   2520×1440（中间 1920×1080 是设计画面，四周是出血，宽屏 / 4:3 也盖得住）
  art/backgrounds/paper.jpg  1920×1080 宣纸底，给路线图、图鉴等界面用
路径和鼎位坐标直接读 content/battles/*.tres，保证背景和实际路线严丝合缝。
淡墨山水只画在远离路径和鼎位的地方，不干扰玩法信息。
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
W, H = 2520, 1440
OX, OY = (W - 1920) // 2, (H - 1080) // 2
PAPER = palette.hex_to_rgb(palette.PAPER["paper"])
INK = palette.hex_to_rgb(palette.INK["ink"])

REGION_STYLE = {
    "jizhou": {"field": (200, 172, 110), "accent": palette.hex_to_rgb(palette.ELEMENTS["tu"][2]), "water": False},
    "qingzhou": {"field": (150, 170, 140), "accent": palette.hex_to_rgb(palette.ELEMENTS["mu"][2]), "water": True},
}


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


def read_battle(path):
    text = path.read_text(encoding="utf-8")

    def vecs(name):
        m = re.search(rf"^{name} = PackedVector2Array\(([^)]*)\)", text, re.M)
        nums = [float(v) for v in m.group(1).split(",")] if m and m.group(1).strip() else []
        return [(nums[i] + OX, nums[i + 1] + OY) for i in range(0, len(nums), 2)]

    region = re.search(r'^region = &"(\w+)"', text, re.M)
    return (region.group(1) if region else "jizhou"), smooth(vecs("path_points")), vecs("slots")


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


def mountains(size, avoid, rng, count):
    """远山：随机游走的山脊，墨色由深到淡晕开。只放在 avoid 掩膜之外。"""
    layer = ink_layer(size)
    ridges = ink_layer(size)
    d, dr = ImageDraw.Draw(layer), ImageDraw.Draw(ridges)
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
        pts = []
        steps = 9
        for i in range(steps + 1):
            t = i / steps
            peak = math.sin(t * math.pi) ** 1.4
            pts.append((cx - width / 2 + width * t, cy - height * peak * rng.uniform(0.65, 1.0)))
        poly = pts + [(cx + width / 2, cy + 30), (cx - width / 2, cy + 30)]
        d.polygon(poly, fill=int(rng.uniform(40, 80)))
        dr.line(pts, fill=150, width=4, joint="curve")
        # 皴法：山体里几道斜擦
        for _ in range(5):
            sx = rng.uniform(cx - width * 0.3, cx + width * 0.3)
            sy = rng.uniform(cy - height * 0.6, cy)
            dr.line([(sx, sy), (sx + rng.uniform(-30, 30), sy + rng.uniform(20, 50))], fill=90, width=3)
        placed += 1
    wash = layer.filter(ImageFilter.GaussianBlur(18))
    return wash, ridges.filter(ImageFilter.GaussianBlur(1.2))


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


def build_region(region, path, slots, seed):
    style = REGION_STYLE.get(region, REGION_STYLE["jizhou"])
    rng = random.Random(seed)
    img = paper(W, H, seed)
    avoid = ink_layer((W, H))
    da = ImageDraw.Draw(avoid)
    da.line(path, fill=255, width=210, joint="curve")
    for (x, y) in slots:
        da.ellipse([x - 100, y - 90, x + 100, y + 130], fill=255)
    near = ink_layer((W, H))
    ImageDraw.Draw(near).line(path, fill=255, width=150, joint="curve")
    if style["water"]:
        sea = ink_layer((W, H))
        ImageDraw.Draw(sea).polygon([(0, 0), (W, 0), (W, H * 0.22), (W * 0.7, H * 0.18), (W * 0.35, H * 0.24), (0, H * 0.3)], fill=255)
        ImageDraw.Draw(sea).polygon([(0, H * 0.82), (W * 0.3, H * 0.86), (W * 0.6, H * 0.84), (W, H * 0.9), (W, H), (0, H)], fill=255)
        sea_tint = sea.filter(ImageFilter.GaussianBlur(40))
        img = apply_ink(img, sea_tint, palette.hex_to_rgb(palette.ELEMENTS["shui"][2]), 0.35)
        img = apply_ink(img, waves((W, H), near, rng, sea), palette.hex_to_rgb(palette.ELEMENTS["shui"][1]), 0.8)
    else:
        # 田垄：田野里淡淡的平行线
        rows = ink_layer((W, H))
        dr = ImageDraw.Draw(rows)
        for k in range(6):
            fx, fy = rng.uniform(200, W - 400), rng.uniform(200, H - 300)
            for j in range(8):
                dr.line([(fx, fy + j * 14), (fx + 240, fy + j * 14 - 30)], fill=70, width=3)
        rows_arr = np.array(rows) * (np.array(avoid) == 0)
        img = apply_ink(img, Image.fromarray(rows_arr.astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5)), style["field"], 0.8)
    wash, ridges = mountains((W, H), avoid, rng, 14 if not style["water"] else 9)
    img = apply_ink(img, wash, (70, 76, 72), 0.9)
    img = apply_ink(img, ridges, INK, 0.6)
    img = apply_ink(img, tufts((W, H), near, rng, 520), (70, 80, 60), 0.7)
    img = road(img, path, rng)
    img = platforms(img, slots, rng)
    return vignette(img)


def main():
    out = ROOT / "art" / "backgrounds"
    out.mkdir(parents=True, exist_ok=True)
    done = set()
    for tres in sorted((ROOT / "content" / "battles").glob("*.tres")):
        region, path, slots = read_battle(tres)
        if region in done or len(path) < 2:
            continue
        done.add(region)
        img = build_region(region, path, slots, seed=sum(map(ord, region)))
        img.save(out / f"{region}.jpg", quality=88)
        print(f"{region}：{tres.name} 的路线 → {out / (region + '.jpg')}")
    paper(1920, 1080, 7).save(out / "paper.jpg", quality=90)
    print(f"宣纸底 → {out / 'paper.jpg'}")


if __name__ == "__main__":
    main()
