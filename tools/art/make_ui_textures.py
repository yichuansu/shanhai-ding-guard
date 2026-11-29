#!/usr/bin/env python3
"""生成青铜纹样的界面九宫格贴图 → assets/ui/*.png，由 tools/make_ui_theme.gd 组装成主题。

    pip install pillow
    python3 tools/art/make_ui_textures.py

按钮：铜绿底的青铜铭牌，墨色外框、浅铜色内线、四角回纹。
面板：宣纸底、铜色双线边框、四角卷云。
先按 2 倍画再缩小，边缘更顺。
"""
import pathlib
import sys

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
SCALE = 2


def meander(d, x, y, s, color, flip_x=False, flip_y=False):
    """一个回纹角花：方折回旋的短线。"""
    fx, fy = (-1 if flip_x else 1), (-1 if flip_y else 1)
    pts = [(0, 0), (6, 0), (6, 6), (2, 6), (2, 3), (4, 3)]
    d.line([(x + px * s * fx, y + py * s * fy) for px, py in pts], fill=color, width=max(2, s // 1), joint="curve")


def button(fill, rim, inner, motif, name, w=96, h=64):
    W, H = w * SCALE, h * SCALE
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    r = 10 * SCALE
    d.rounded_rectangle([0, 0, W - 1, H - 1], r, fill=rim)
    d.rounded_rectangle([3 * SCALE, 3 * SCALE, W - 1 - 3 * SCALE, H - 1 - 3 * SCALE], r - 3 * SCALE, fill=fill)
    # 上半部微亮：铸铜的光泽
    d.rounded_rectangle([5 * SCALE, 5 * SCALE, W - 1 - 5 * SCALE, H // 2], r - 5 * SCALE,
                        fill=tuple(min(255, c + 14) for c in fill))
    d.rounded_rectangle([7 * SCALE, 7 * SCALE, W - 1 - 7 * SCALE, H - 1 - 7 * SCALE], r - 6 * SCALE, outline=inner, width=SCALE)
    # 角花必须落在九宫格不拉伸的边角里（主题里边角是 24 像素）
    m = int(1.6 * SCALE)
    for (x, y, flx, fly) in ((10, 10, False, False), (w - 10, 10, True, False), (10, h - 10, False, True), (w - 10, h - 10, True, True)):
        meander(d, x * SCALE, y * SCALE, m, motif, flx, fly)
    img = img.resize((w, h), Image.LANCZOS)
    img.save(OUT / f"{name}.png")


def panel(name, w=128, h=128):
    W, H = w * SCALE, h * SCALE
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    r = 12 * SCALE
    d.rounded_rectangle([0, 0, W - 1, H - 1], r, fill=BRONZE_DARK)
    d.rounded_rectangle([4 * SCALE, 4 * SCALE, W - 1 - 4 * SCALE, H - 1 - 4 * SCALE], r - 3 * SCALE, fill=BRONZE)
    d.rounded_rectangle([8 * SCALE, 8 * SCALE, W - 1 - 8 * SCALE, H - 1 - 8 * SCALE], r - 6 * SCALE, fill=(*PAPER, 248))
    d.rounded_rectangle([13 * SCALE, 13 * SCALE, W - 1 - 13 * SCALE, H - 1 - 13 * SCALE], r - 8 * SCALE, outline=BRONZE_LIGHT, width=SCALE)
    # 四角卷云
    for (cx, cy, sx, sy) in ((22, 22, 1, 1), (w - 22, 22, -1, 1), (22, h - 22, 1, -1), (w - 22, h - 22, -1, -1)):
        x, y = cx * SCALE, cy * SCALE
        rr = 6 * SCALE
        d.arc([x - rr, y - rr, x + rr, y + rr], 0, 300, fill=BRONZE, width=2 * SCALE)
        d.line([(x, y), (x + sx * 10 * SCALE, y)], fill=BRONZE, width=2 * SCALE)
        d.line([(x, y), (x, y + sy * 10 * SCALE)], fill=BRONZE, width=2 * SCALE)
    img.resize((w, h), Image.LANCZOS).save(OUT / f"{name}.png")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    patina = palette.hex_to_rgb(palette.BRONZE["patina"])
    dark_patina = tuple(int(c * 0.72) for c in patina)
    button(dark_patina, INK, BRONZE_LIGHT, BRONZE_LIGHT, "button_normal")
    button(patina, INK, (240, 220, 160), (240, 220, 160), "button_hover")
    button(tuple(int(c * 0.5) for c in patina), INK, BRONZE, BRONZE, "button_pressed")
    button((179, 173, 161), (120, 114, 104), (205, 199, 186), (150, 144, 134), "button_disabled")
    button(BRONZE_DARK, INK, BRONZE_LIGHT, BRONZE_LIGHT, "button_toggled")
    panel("panel")
    print("界面贴图 →", OUT)


if __name__ == "__main__":
    main()
