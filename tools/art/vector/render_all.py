#!/usr/bin/env python3
"""把 beasts.py 的剪纸配方全部渲染成 art_src/beasts/<id>/raw.png，并拼一张总览图。

    pip install cairosvg pillow
    python3 tools/art/vector/render_all.py            # 全部
    python3 tools/art/vector/render_all.py fei bo     # 只渲染这几只
之后运行 python3 tools/art/prepare_beast.py --all --outline 3 --hatch 40 --weight 5 处理成游戏用的 body.png。
"""
import pathlib
import sys

import cairosvg
from PIL import Image, ImageDraw, ImageFont

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from beasts import ACCENTS, BEASTS  # noqa: E402

ROOT = HERE.parents[2]


def render(beast_id):
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">{BEASTS[beast_id]()}</svg>'
    out = ROOT / "art_src" / "beasts" / beast_id
    out.mkdir(parents=True, exist_ok=True)
    cairosvg.svg2png(bytestring=svg.encode(), write_to=str(out / "raw.png"), output_width=512, output_height=512)
    accent = out / "accent.txt"
    if beast_id in ACCENTS:
        accent.write_text(ACCENTS[beast_id] + "\n", encoding="utf-8")
    elif accent.exists():
        accent.unlink()
    return out / "raw.png"


def contact_sheet(ids, path, cell=256):
    cols = 6
    rows = (len(ids) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cell, rows * (cell + 24)), (239, 233, 220))
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default()
    for i, bid in enumerate(ids):
        im = Image.open(ROOT / "art_src" / "beasts" / bid / "raw.png").convert("RGBA").resize((cell, cell), Image.LANCZOS)
        x, y = (i % cols) * cell, (i // cols) * (cell + 24)
        sheet.paste(im, (x, y), im)
        draw.text((x + 8, y + cell + 4), bid, fill=(28, 36, 33), font=font)
    sheet.save(path)


def main():
    ids = sys.argv[1:] or list(BEASTS)
    for bid in ids:
        render(bid)
    sheet = ROOT / "art_src" / "beasts" / "contact_sheet.png"
    all_ids = [b for b in ["bifang"] + list(BEASTS) if (ROOT / "art_src" / "beasts" / b / "raw.png").exists()]
    contact_sheet(all_ids, sheet)
    print(f"渲染 {len(ids)} 只 → art_src/beasts/*/raw.png，总览 {sheet}")


if __name__ == "__main__":
    main()
