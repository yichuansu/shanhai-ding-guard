#!/usr/bin/env python3
"""生成古籍雕版 × 青铜金石风格的界面九宫格贴图 → assets/ui/*.png，由 tools/make_ui_theme.gd 组装主题。

    python3 tools/art/make_ui_textures.py

设计语言（反塑料质感、反圆滚滚网页按钮）：
  - 按钮：方正微倒角青铜铜绿铭牌，表面叠加细腻金石拓片微颗粒（无上下硬折半高光！），
    深墨外缘、鎏金内嵌细线、四角回纹严格落在 24px 不拉伸角区内。
  - 主按钮（朱砂印章版）：button_primary_*，用于"开始""继续"等唯一主行动按钮，建立清晰主次层级。
  - 禁用按钮：温润浅古纸石色底 + 清晰深石边框，配合高对比深灰文字，彻底解决未解锁卡片看不清的问题。
  - 面板：古籍宣纸底 + 淡纸纹肌理 + 商周青铜双线边框 + 四角典雅云雷拐角。
"""
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import palette  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "ui"
INK = palette.hex_to_rgb(palette.INK["ink"])
BRONZE = palette.hex_to_rgb(palette.BRONZE["bronze"])
BRONZE_LIGHT = palette.hex_to_rgb(palette.BRONZE["bronze_light"])
BRONZE_DARK = palette.hex_to_rgb(palette.BRONZE["bronze_dark"])
PAPER = palette.hex_to_rgb(palette.PAPER["paper"])
CINNABAR = palette.hex_to_rgb(palette.ELEMENTS["huo"][1])
CINNABAR_DARK = palette.hex_to_rgb(palette.ELEMENTS["huo"][0])
SCALE = 2


def add_stone_grain(img, strength=7.0, seed=11):
    """在非透明区域叠加极细腻的金石拓片/宣纸肌理，消除死板塑料平色。"""
    arr = np.array(img, dtype=np.float32)
    rng = np.random.default_rng(seed)
    noise = rng.normal(0.0, strength, arr.shape[:2]).astype(np.float32)
    mask = arr[:, :, 3] > 200
    for ch in range(3):
        arr[:, :, ch] = np.where(mask, np.clip(arr[:, :, ch] + noise, 0, 255), arr[:, :, ch])
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def meander(d, x, y, s, color, flip_x=False, flip_y=False):
    """商周青铜回纹角花（方折干净，不糊不歪）。"""
    fx, fy = (-1 if flip_x else 1), (-1 if flip_y else 1)
    pts = [(0, 0), (7, 0), (7, 7), (2, 7), (2, 3), (4.5, 3)]
    w = max(2, int(round(s * 0.9)))
    coords = [(x + px * s * fx, y + py * s * fy) for px, py in pts]
    d.line(coords, fill=color, width=w)


def button(fill, rim, inner, motif, name, w=96, h=64, grain=6.0, bevel=10, seed=11):
    W, H = w * SCALE, h * SCALE
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    r = 6 * SCALE

    # 外墨/青铜重框
    d.rounded_rectangle([0, 0, W - 1, H - 1], r, fill=rim)
    # 主体底色
    d.rounded_rectangle([2 * SCALE, 2 * SCALE, W - 1 - 2 * SCALE, H - 1 - 2 * SCALE], max(2, r - 2 * SCALE), fill=fill)

    # 极克制的上沿细微受光边与下沿压暗边（雕刻立边，而非切半塑料高光）
    top_hi = tuple(min(255, c + bevel) for c in fill)
    bot_lo = tuple(max(0, c - bevel) for c in fill)
    d.line([(6 * SCALE, 3 * SCALE), (W - 6 * SCALE, 3 * SCALE)], fill=top_hi, width=SCALE)
    d.line([(6 * SCALE, H - 4 * SCALE), (W - 6 * SCALE, H - 4 * SCALE)], fill=bot_lo, width=SCALE)

    # 内嵌细线框
    d.rounded_rectangle([6 * SCALE, 6 * SCALE, W - 1 - 6 * SCALE, H - 1 - 6 * SCALE], max(1, r - 4 * SCALE), outline=inner, width=SCALE)

    # 四角回纹（落在 24px 九宫格角区以内）
    m = 1.45 * SCALE
    for (x, y, flx, fly) in ((9, 9, False, False), (w - 9, 9, True, False), (9, h - 9, False, True), (w - 9, h - 9, True, True)):
        meander(d, x * SCALE, y * SCALE, m, motif, flx, fly)

    img = add_stone_grain(img, strength=grain, seed=seed)
    img = img.resize((w, h), Image.LANCZOS)
    img.save(OUT / f"{name}.png")


def panel(name, w=128, h=128):
    W, H = w * SCALE, h * SCALE
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    r = 7 * SCALE

    # 古籍雕版双框：深青铜外框 + 暖铜中线 + 温润宣纸底 + 细腻古铜内框
    d.rounded_rectangle([0, 0, W - 1, H - 1], r, fill=BRONZE_DARK)
    d.rounded_rectangle([3 * SCALE, 3 * SCALE, W - 1 - 3 * SCALE, H - 1 - 3 * SCALE], max(2, r - 2 * SCALE), fill=BRONZE)
    d.rounded_rectangle([6 * SCALE, 6 * SCALE, W - 1 - 6 * SCALE, H - 1 - 6 * SCALE], max(2, r - 4 * SCALE), fill=(*PAPER, 252))
    d.rounded_rectangle([11 * SCALE, 11 * SCALE, W - 1 - 11 * SCALE, H - 1 - 11 * SCALE], max(1, r - 5 * SCALE), outline=BRONZE_LIGHT, width=SCALE)
    d.rounded_rectangle([14 * SCALE, 14 * SCALE, W - 1 - 14 * SCALE, H - 1 - 14 * SCALE], max(1, r - 6 * SCALE), outline=(*BRONZE, 110), width=1)

    # 四角青铜云雷拐角（严格落在 34px 九宫格角区内）
    m = 1.7 * SCALE
    for (x, y, flx, fly) in ((16, 16, False, False), (w - 16, 16, True, False), (16, h - 16, False, True), (w - 16, h - 16, True, True)):
        meander(d, x * SCALE, y * SCALE, m, BRONZE, flx, fly)

    img = add_stone_grain(img, strength=4.2, seed=29)
    img.resize((w, h), Image.LANCZOS).save(OUT / f"{name}.png")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    patina = palette.hex_to_rgb(palette.BRONZE["patina"])
    dark_patina = (33, 76, 67)
    hover_patina = (44, 102, 90)
    press_patina = (24, 56, 49)
    toggled_bronze = (94, 71, 41)

    # 常规青铜铜绿铭牌按钮
    button(dark_patina, INK, BRONZE_LIGHT, BRONZE_LIGHT, "button_normal", seed=11)
    button(hover_patina, INK, (240, 218, 162), (240, 218, 162), "button_hover", bevel=14, seed=12)
    button(press_patina, INK, BRONZE, BRONZE, "button_pressed", bevel=-8, seed=13)
    # 禁用按钮：古石浅底，与深石灰文字保持高对比可读
    button((216, 209, 195), (138, 130, 116), (176, 168, 152), (146, 138, 122), "button_disabled", grain=3.5, bevel=4, seed=14)
    # 选中态：古铜暖褐铭牌，高贵典雅
    button(toggled_bronze, INK, (236, 206, 136), (236, 206, 136), "button_toggled", bevel=10, seed=15)

    # 朱砂印章主行动按钮（开始/继续/确认）
    button((146, 48, 34), INK, (234, 198, 132), (234, 198, 132), "button_primary_normal", bevel=12, seed=21)
    button((172, 58, 40), INK, (248, 224, 168), (248, 224, 168), "button_primary_hover", bevel=16, seed=22)
    button((114, 36, 25), INK, BRONZE_LIGHT, BRONZE_LIGHT, "button_primary_pressed", bevel=-8, seed=23)

    panel("panel")
    print("界面贴图已重绘 →", OUT)


if __name__ == "__main__":
    main()
