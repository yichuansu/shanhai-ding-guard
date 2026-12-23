#!/usr/bin/env python3
"""把尚未替换 AI 刻本原画的异兽配方用 resvg_py 渲染成带古籍刻本肌理的原图并处理为成品。

    uv run --with resvg-py --with pillow --with numpy python tools/art/vector/render_all.py

规则：
  - 若 art_src/beasts/<id>/raw.jpg 存在（大师级 AI 古籍刻本原画），自动跳过，绝不覆盖；
  - 对其余异兽渲染 SVG，并施加柔和的古籍矿物纸纹肌理与克制底韵立体微暗，再走 prepare_beast.py 输出 body.png；
  - 全部 30 只完成后自动汇总 art_src/beasts/contact_sheet.png 供整体审美检视。
"""
import io
import pathlib
import sys

import numpy as np
import resvg_py
from PIL import Image, ImageDraw, ImageFont

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent))
from beasts import ACCENTS, BEASTS  # noqa: E402
import prepare_beast  # noqa: E402

ROOT = HERE.parents[2]


def apply_woodblock_texture(img, seed):
    """给矢量平涂叠加细腻的古籍矿物水彩纸纹与微微下沉的立体暗韵，拉齐与手绘刻本原画的质感。"""
    arr = np.array(img.convert("RGBA"), dtype=np.float32)
    h, w, _ = arr.shape
    alpha = arr[:, :, 3]
    mask = alpha > 40
    if not np.any(mask):
        return img

    rng = np.random.default_rng(seed)
    # 细腻矿物颜料纸纹（低频云斑 + 高频微粒）
    small = rng.normal(0.0, 1.0, (h // 24 + 2, w // 24 + 2)).astype(np.float32)
    blotch = np.array(Image.fromarray(np.clip((small * 40 + 128), 0, 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), np.float32) / 255.0 - 0.5
    fine = rng.normal(0.0, 4.5, (h, w)).astype(np.float32)

    # 墨线区域（低亮度）不冲淡，只给彩色矿物区域加温和纸纹与上明下暗立体微韵
    luma = 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]
    color_mask = mask & (luma > 55.0)

    ys = np.linspace(-0.5, 0.5, h, dtype=np.float32)[:, None]
    grad = -ys * 16.0  # 轻微上亮下沉

    delta = (blotch * 18.0 + fine + grad)
    for ch in range(3):
        arr[:, :, ch] = np.where(color_mask, np.clip(arr[:, :, ch] + delta, 0, 255), arr[:, :, ch])

    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def render_one(beast_id):
    out_dir = ROOT / "art_src" / "beasts" / beast_id
    out_dir.mkdir(parents=True, exist_ok=True)
    if (out_dir / "raw.jpg").exists():
        print(f"跳过 {beast_id}（已有 AI 刻本原画 raw.jpg）")
        return False

    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">{BEASTS[beast_id]()}</svg>'
    png_bytes = resvg_py.svg_to_bytes(svg_string=svg, width=512, height=512)
    img = Image.open(io.BytesIO(png_bytes)).convert("RGBA")
    img = apply_woodblock_texture(img, seed=sum(map(ord, beast_id)))
    raw_path = out_dir / "raw.png"
    img.save(raw_path)

    accent = out_dir / "accent.txt"
    if beast_id in ACCENTS:
        accent.write_text(ACCENTS[beast_id] + "\n", encoding="utf-8")
    elif accent.exists():
        accent.unlink()

    prepare_beast.process(raw_path, beast_id, prepare_beast.element_of(beast_id), ACCENTS.get(beast_id),
                          tolerance=38, outline=1, mode="illustration", punch_holes=False, weight=0)
    return True


def build_labeled_contact_sheet():
    bodies = sorted((ROOT / "art" / "beasts").glob("*/body.png"))
    cols = 6
    rows = (len(bodies) + cols - 1) // cols
    cell = 240
    sheet = Image.new("RGB", (cols * cell, rows * (cell + 26)), (239, 233, 220))
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default()
    for i, p in enumerate(bodies):
        bid = p.parent.name
        im = Image.open(p).convert("RGBA").resize((cell - 16, cell - 16), Image.LANCZOS)
        x, y = (i % cols) * cell, (i // cols) * (cell + 26)
        sheet.paste(im, (x + 8, y + 8), im)
        draw.text((x + 10, y + cell + 4), bid, fill=(28, 36, 33), font=font)
    out = ROOT / "art_src" / "beasts" / "contact_sheet.png"
    sheet.save(out)
    print(f"30 只成品总览图 → {out}")


def main():
    ids = sys.argv[1:] or list(BEASTS)
    count = 0
    for bid in ids:
        if render_one(bid):
            count += 1
    build_labeled_contact_sheet()
    print(f"已重绘并处理 {count} 只矢量刻本异兽")


if __name__ == "__main__":
    main()
