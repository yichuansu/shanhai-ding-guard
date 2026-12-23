#!/usr/bin/env python3
"""把 AI 生成（或手绘）的古籍刻本异兽/道具原画处理成游戏可用的 PNG 成品。

    python3 tools/art/prepare_beast.py art_src/beasts/dangkang/raw.png dangkang
    python3 tools/art/prepare_beast.py --all
    python3 tools/art/prepare_beast.py --prop ding art_src/props/ding_raw.png

设计原则（古籍刻本 × 矿物淡彩）：
  1. 智能去背景：从边界洪水填充剔除纯白/纸底背景，同时对边缘做抗锯齿去白边（defringe），
     避免放进宣纸或暗色卡片时出现毛刺白边；可选 --punch-holes 镂空内部白洞（如铜鼎双耳、腿间缝隙）。
  2. 裁边对齐：自动裁切透明边，等比缩放到 512×512 画布，脚底稳稳贴近底边并水平居中。
  3. 刻本保真模式（illustration，默认）：完整保留木刻线条韵味与细密排线，仅做温和的色温/饱和度
     与水属明度校准，不再粗暴 8 色硬量化或叠机械 45° 黑条。
  4. 可选细墨线外轮廓（--outline，默认 1 像素柔和墨边）确保 110px 战斗缩略尺寸下剪影锐利清晰。
"""
import argparse
import pathlib
import re
import sys
from collections import deque

import numpy as np
from PIL import Image, ImageChops, ImageEnhance, ImageFilter

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import palette  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
CANVAS = 512
MARGIN = 0.05
BATTLE_HEIGHT = 120


def _sample_bg_color(arr):
    """取图片四边外圈像素的中位数作为背景色，比只取四角更抗偶发噪点。"""
    h, w, _ = arr.shape
    border = np.concatenate([
        arr[0, :, :3],
        arr[h - 1, :, :3],
        arr[:, 0, :3],
        arr[:, w - 1, :3],
    ], axis=0)
    return np.median(border, axis=0)


def remove_background(img, tolerance=38, punch_holes=False):
    """去纯色背景并做精细抗锯齿去白边。"""
    img = img.convert("RGBA")
    alpha_ch = img.getchannel("A")
    if alpha_ch.getextrema()[0] < 245:
        return img

    arr = np.array(img, dtype=np.float32)
    h, w, _ = arr.shape
    bg = _sample_bg_color(arr)
    rgb = arr[:, :, :3]
    dist = np.sqrt(np.sum((rgb - bg) ** 2, axis=2))

    # 1. 从四边开始洪水填充识别外部背景
    tol_hard = float(tolerance)
    is_bg_cand = dist <= tol_hard
    visited = np.zeros((h, w), dtype=bool)
    queue = deque()

    for x in range(w):
        if is_bg_cand[0, x]:
            visited[0, x] = True
            queue.append((x, 0))
        if is_bg_cand[h - 1, x]:
            visited[h - 1, x] = True
            queue.append((x, h - 1))
    for y in range(h):
        if is_bg_cand[y, 0] and not visited[y, 0]:
            visited[y, 0] = True
            queue.append((0, y))
        if is_bg_cand[y, w - 1] and not visited[y, w - 1]:
            visited[y, w - 1] = True
            queue.append((w - 1, y))

    while queue:
        x, y = queue.popleft()
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < w and 0 <= ny < h and not visited[ny, nx] and is_bg_cand[ny, nx]:
                visited[ny, nx] = True
                queue.append((nx, ny))

    # 2. 可选镂空：把内部极接近背景色、且面积适中的空洞（如铜鼎双耳、腿间空隙）一并抠掉
    if punch_holes:
        inner_cand = (dist <= tol_hard * 0.65) & (~visited)
        # 简单连通域扫描，只抠去非纯白高光且满足最小面积的内部背景洞
        seen_inner = np.zeros((h, w), dtype=bool)
        min_hole = max(40, int(w * h * 0.0005))
        ys, xs = np.nonzero(inner_cand)
        for sy, sx in zip(ys.tolist(), xs.tolist()):
            if seen_inner[sy, sx]:
                continue
            comp = []
            q = deque([(sx, sy)])
            seen_inner[sy, sx] = True
            while q:
                cx, cy = q.popleft()
                comp.append((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < w and 0 <= ny < h and not seen_inner[ny, nx] and inner_cand[ny, nx]:
                        seen_inner[ny, nx] = True
                        q.append((nx, ny))
            if len(comp) >= min_hole:
                for cx, cy in comp:
                    visited[cy, cx] = True

    # 3. 边缘柔和抗锯齿 + 去白边（defringe）
    # 紧贴背景的一圈浅色过渡像素按距离背景的远近做平滑 alpha，消除锯齿和白晕
    bg_mask = Image.fromarray((visited.astype(np.uint8) * 255))
    near_bg = np.array(bg_mask.filter(ImageFilter.MaxFilter(5))) > 0
    edge_zone = near_bg & (~visited)

    alpha = np.where(visited, 0.0, 255.0)
    # 边缘带内颜色接近背景的像素给平滑过渡 alpha，并将其 RGB 向深墨色微调去白边
    soft_range = max(tol_hard * 2.2, 68.0)
    edge_factor = np.clip((dist - tol_hard * 0.6) / (soft_range - tol_hard * 0.6), 0.0, 1.0)
    # 判断像素是否为浅白边（高亮度低饱和）
    luma = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
    sat = np.max(rgb, axis=2) - np.min(rgb, axis=2)
    is_fringe = edge_zone & (luma > 185) & (sat < 45)
    alpha = np.where(is_fringe, edge_factor * 255.0, alpha)

    # 对去白边半透明边缘压暗白晕，避免贴在宣纸上泛白圈
    ink_rgb = np.array(palette.hex_to_rgb(palette.INK["ink"]), dtype=np.float32)
    fringe_blend = np.where(is_fringe, (1.0 - edge_factor) * 0.65, 0.0)[..., None]
    rgb_clean = rgb * (1.0 - fringe_blend) + ink_rgb * fringe_blend

    out = np.concatenate([np.clip(rgb_clean, 0, 255), np.clip(alpha, 0, 255)[..., None]], axis=2).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def trim_stray_specks(img):
    """清除远离主体的极小孤立噪点（< 主体面积 0.3%），防止原画边角偶发墨点影响裁切居中。"""
    alpha = np.array(img.getchannel("A"))
    solid = alpha > 40
    h, w = solid.shape
    visited = np.zeros((h, w), dtype=bool)
    comps = []
    ys, xs = np.nonzero(solid)
    # 降采样快速筛选，避免大图逐像素过慢
    scale = 1
    if max(h, w) > 640:
        scale = max(h, w) // 512
        small = solid[::scale, ::scale]
    else:
        small = solid
    sh, sw = small.shape
    svis = np.zeros((sh, sw), dtype=bool)
    for y in range(sh):
        for x in range(sw):
            if small[y, x] and not svis[y, x]:
                q = deque([(x, y)])
                svis[y, x] = True
                pts = []
                while q:
                    cx, cy = q.popleft()
                    pts.append((cx, cy))
                    for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                        if 0 <= nx < sw and 0 <= ny < sh and small[ny, nx] and not svis[ny, nx]:
                            svis[ny, nx] = True
                            q.append((nx, ny))
                comps.append(pts)
    if len(comps) <= 1:
        return img
    largest = max(len(c) for c in comps)
    min_keep = max(8, int(largest * 0.004))
    arr = np.array(img)
    changed = False
    for c in comps:
        if len(c) < min_keep:
            changed = True
            for cx, cy in c:
                y0, y1 = cy * scale, min(h, (cy + 1) * scale)
                x0, x1 = cx * scale, min(w, (cx + 1) * scale)
                arr[y0:y1, x0:x1, 3] = 0
    return Image.fromarray(arr, "RGBA") if changed else img


def fit_to_canvas(img):
    """裁掉透明边，等比缩放到 512×512，脚底紧贴底边水平居中。"""
    bbox = img.getchannel("A").point(lambda a: 255 if a > 32 else 0).getbbox()
    if bbox is None:
        raise SystemExit("图里没有找到主体（背景抠完什么都不剩）。试试调小 --tolerance。")
    img = img.crop(bbox)
    inner = int(CANVAS * (1 - 2 * MARGIN))
    scale = min(inner / img.width, inner / img.height)
    nw = max(1, round(img.width * scale))
    nh = max(1, round(img.height * scale))
    img = img.resize((nw, nh), Image.LANCZOS)
    canvas = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    canvas.paste(img, ((CANVAS - nw) // 2, CANVAS - nh - int(CANVAS * 0.015)), img)
    return canvas


def grade_woodblock(img, element=None):
    """温和的古籍刻本调色：保留木刻线条与矿物色彩层次，让整套异兽色温与明暗高度统一。"""
    r, g, b, a = img.split()
    rgb = Image.merge("RGB", (r, g, b))
    # 轻微增强对比度让刻本墨线更干脆，适度控制饱和度保持传统矿物颜料沉稳质感
    rgb = ImageEnhance.Contrast(rgb).enhance(1.08)
    rgb = ImageEnhance.Color(rgb).enhance(0.95)
    arr = np.array(rgb, dtype=np.float32)

    # 水属异兽常偏暗：略微提亮中间调，保证在战斗地图与图鉴中轮廓和鳞纹清晰不糊黑
    if element == "shui":
        luma = 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]
        mid_mask = np.clip((luma - 28.0) / 80.0, 0.0, 1.0) * np.clip((210.0 - luma) / 80.0, 0.0, 1.0)
        arr[:, :, 0] += mid_mask * 8.0
        arr[:, :, 1] += mid_mask * 14.0
        arr[:, :, 2] += mid_mask * 20.0

    # 极轻微暖宣纸色温统一（让高光接近 #f5f1e8 而不是刺眼冷白）
    arr[:, :, 0] = np.clip(arr[:, :, 0] * 0.985 + 3.0, 0, 255)
    arr[:, :, 1] = np.clip(arr[:, :, 1] * 0.975 + 2.0, 0, 255)
    arr[:, :, 2] = np.clip(arr[:, :, 2] * 0.935 + 1.0, 0, 255)

    out = Image.fromarray(arr.astype(np.uint8), "RGB")
    out.putalpha(a)
    return out


def quantize(img, colors):
    rgb = [c for _, c in colors]
    cache = {}
    px = img.load()
    for y in range(img.height):
        for x in range(img.width):
            r, g, b, a = px[x, y]
            if a < 24:
                px[x, y] = (0, 0, 0, 0)
                continue
            key = (r >> 2, g >> 2, b >> 2)
            best = cache.get(key)
            if best is None:
                best = min(rgb, key=lambda c: 2 * (c[0] - r) ** 2 + 4 * (c[1] - g) ** 2 + 3 * (c[2] - b) ** 2)
                cache[key] = best
            px[x, y] = (*best, 255 if a > 160 else a)
    return img


def add_outline(img, width, weight=0):
    """柔和抗锯齿墨线外轮廓：保证缩小到 110px 战斗尺寸时边缘清晰利落。"""
    if width <= 0:
        return img
    alpha = img.getchannel("A")
    solid = alpha.point(lambda a: 255 if a > 96 else 0)
    grown = solid.filter(ImageFilter.MaxFilter(width * 2 + 1))
    if weight > 0:
        shifted = Image.new("L", grown.size, 0)
        shifted.paste(grown, (0, weight))
        grown = ImageChops.lighter(grown, shifted)
    # 轻微高斯模糊再拉陡，得到平滑抗锯齿墨边，无像素锯齿
    grown = grown.filter(ImageFilter.GaussianBlur(0.8)).point(lambda v: min(255, int(v * 1.35)))
    ink = Image.new("RGBA", img.size, (*palette.hex_to_rgb(palette.INK["ink"]), 0))
    ink.putalpha(grown)
    ink.alpha_composite(img)
    return ink


def preview(raw, body, out_path):
    paper = palette.hex_to_rgb(palette.PAPER["paper"])
    small_h = BATTLE_HEIGHT
    small = body.resize((small_h * body.width // body.height, small_h), Image.LANCZOS)
    raw_fit = raw.convert("RGBA")
    raw_fit.thumbnail((CANVAS, CANVAS))
    sheet = Image.new("RGBA", (CANVAS * 2 + 260, CANVAS), (*paper, 255))
    sheet.alpha_composite(raw_fit, (0, (CANVAS - raw_fit.height) // 2))
    sheet.alpha_composite(body, (CANVAS, 0))
    sheet.alpha_composite(small, (CANVAS * 2 + 130 - small.width // 2, CANVAS // 2 - small_h // 2))
    sheet.convert("RGB").save(out_path)


def element_of(beast_id):
    tres = ROOT / "content" / "beasts" / f"{beast_id}.tres"
    if tres.exists():
        m = re.search(r'^element = &"(\w+)"', tres.read_text(encoding="utf-8"), re.M)
        return m.group(1) if m else "tu"
    return None


def process(raw_path, beast_id, element, accent, tolerance, outline, mode="illustration", punch_holes=False, weight=0):
    if element not in palette.ELEMENTS:
        raise SystemExit(f"五行 {element!r} 无效，可选：{', '.join(palette.ELEMENTS)}")
    raw = Image.open(raw_path)
    img = remove_background(raw, tolerance, punch_holes=punch_holes)
    img = trim_stray_specks(img)
    img = fit_to_canvas(img)
    if mode == "flat":
        img = quantize(img, palette.beast_palette(element, accent))
    else:
        img = grade_woodblock(img, element=element)
    img = add_outline(img, outline, weight)
    out_dir = ROOT / "art" / "beasts" / beast_id
    out_dir.mkdir(parents=True, exist_ok=True)
    img.save(out_dir / "body.png")
    src_dir = ROOT / "art_src" / "beasts" / beast_id
    src_dir.mkdir(parents=True, exist_ok=True)
    preview(raw, img, src_dir / "preview.png")
    print(f"{beast_id}：{palette.ELEMENT_NAMES[element]} ({mode}) → {out_dir / 'body.png'}")


def process_prop(raw_path, prop_name, tolerance=38, outline=1, punch_holes=True):
    raw = Image.open(raw_path)
    img = remove_background(raw, tolerance, punch_holes=punch_holes)
    img = trim_stray_specks(img)
    img = fit_to_canvas(img)
    img = grade_woodblock(img, element=None)
    img = add_outline(img, outline, 0)
    out_dir = ROOT / "art" / "props"
    out_dir.mkdir(parents=True, exist_ok=True)
    img.save(out_dir / f"{prop_name}.png")
    print(f"道具 {prop_name} → {out_dir / (prop_name + '.png')}")


def recolor_dingsha_family(raw_path, tolerance=38, outline=1):
    """由一张高品质木刻鼎煞母图（建议暖灰/青铜/赤色均可）派生全部 5 只五行鼎煞，保留全部木刻墨线与明暗层次。"""
    raw = Image.open(raw_path)
    base = remove_background(raw, tolerance, punch_holes=True)
    base = trim_stray_specks(base)
    base = fit_to_canvas(base)

    # 目标五行矿物主色（深、中、浅）——与明清刻本异兽色温 100% 统一
    targets = {
        "mu":   ((28, 72, 52),  (54, 128, 92),  (148, 198, 168)),
        "huo":  ((102, 34, 24), (186, 68, 48),  (228, 148, 124)),
        "tu":   ((104, 74, 28), (186, 140, 56), (232, 200, 134)),
        "jin":  ((110, 120, 126), (196, 204, 208), (242, 238, 228)),
        "shui": ((30, 52, 74),  (62, 96, 126),  (142, 178, 202)),
    }
    arr0 = np.array(base, dtype=np.float32)
    alpha = arr0[:, :, 3]
    rgb = arr0[:, :, :3]
    luma = (0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]) / 255.0
    # 墨线（极暗）与极亮眼白/高光保持原样，中间调平滑映射到对应五行三档矿物色
    ink_keep = np.clip((0.24 - luma) / 0.14, 0.0, 1.0)
    hi_keep = np.clip((luma - 0.84) / 0.12, 0.0, 1.0)
    tint_w = np.clip(1.0 - ink_keep - hi_keep, 0.0, 1.0)

    for el, (c_dark, c_mid, c_hi) in targets.items():
        cd, cm, ch = np.array(c_dark, np.float32), np.array(c_mid, np.float32), np.array(c_hi, np.float32)
        t = np.clip((luma - 0.18) / 0.68, 0.0, 1.0)
        lo = cd * (1.0 - np.clip(t * 2.0, 0.0, 1.0)[..., None]) + cm * np.clip(t * 2.0, 0.0, 1.0)[..., None]
        hi = cm * (1.0 - np.clip((t - 0.5) * 2.0, 0.0, 1.0)[..., None]) + ch * np.clip((t - 0.5) * 2.0, 0.0, 1.0)[..., None]
        mapped = np.where((t < 0.5)[..., None], lo, hi)
        out_rgb = rgb * (1.0 - tint_w[..., None]) + mapped * tint_w[..., None]
        out_arr = np.concatenate([np.clip(out_rgb, 0, 255), alpha[..., None]], axis=2).astype(np.uint8)
        im = Image.fromarray(out_arr, "RGBA")
        im = add_outline(im, outline, 0)
        bid = f"dingsha_{el}"
        out_dir = ROOT / "art" / "beasts" / bid
        out_dir.mkdir(parents=True, exist_ok=True)
        im.save(out_dir / "body.png")
        src_dir = ROOT / "art_src" / "beasts" / bid
        src_dir.mkdir(parents=True, exist_ok=True)
        raw.save(src_dir / "raw.jpg")
        preview(raw, im, src_dir / "preview.png")
        print(f"{bid}：五行衍生木刻 → {out_dir / 'body.png'}")


def build_contact_sheet():
    """把 art/beasts/*/body.png 汇总成总览图 art_src/beasts/contact_sheet.png 方便整体审美审查。"""
    bodies = sorted((ROOT / "art" / "beasts").glob("*/body.png"))
    if not bodies:
        return
    cols = 6
    rows = (len(bodies) + cols - 1) // cols
    cell = 260
    paper = palette.hex_to_rgb(palette.PAPER["paper"])
    sheet = Image.new("RGBA", (cols * cell, rows * cell), (*paper, 255))
    for i, p in enumerate(bodies):
        im = Image.open(p).convert("RGBA").resize((220, 220), Image.LANCZOS)
        r, c = divmod(i, cols)
        sheet.alpha_composite(im, (c * cell + 20, r * cell + 20))
    sheet.convert("RGB").save(ROOT / "art_src" / "beasts" / "contact_sheet.png")
    print("总览图 → art_src/beasts/contact_sheet.png")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("raw", nargs="?")
    ap.add_argument("beast_id", nargs="?")
    ap.add_argument("--prop", help="处理道具而非异兽（如 --prop ding）")
    ap.add_argument("--recolor-dingsha", action="store_true", help="由一张木刻鼎煞母图自动派生全部 5 只五行鼎煞")
    ap.add_argument("--element", help="五行：mu/huo/tu/jin/shui，缺省从内容数据读")
    ap.add_argument("--accent", help="点缀用的第二个五行（仅 flat 模式）")
    ap.add_argument("--mode", choices=["illustration", "flat"], default="illustration", help="illustration 保留刻本线条，flat 压色板")
    ap.add_argument("--tolerance", type=int, default=38, help="抠背景容差（默认 38）")
    ap.add_argument("--outline", type=int, default=1, help="细墨线外轮廓像素（默认 1，0 关闭）")
    ap.add_argument("--weight", type=int, default=0, help="底边墨线额外加重像素")
    ap.add_argument("--punch-holes", action="store_true", help="同时镂空内部纯背景空洞（如双耳、腿缝）")
    ap.add_argument("--all", action="store_true", help="处理 art_src/beasts/*/raw.png 并更新总览图")
    ap.add_argument("--sheet", action="store_true", help="仅重新生成总览图 contact_sheet.png")
    args = ap.parse_args()

    if args.sheet:
        build_contact_sheet()
        return
    if args.recolor_dingsha:
        if not args.raw:
            ap.error("--recolor-dingsha 需要指定鼎煞母图路径")
        recolor_dingsha_family(args.raw, args.tolerance, args.outline)
        build_contact_sheet()
        return
    if args.prop:
        if not args.raw:
            ap.error("--prop 需要指定原图路径")
        process_prop(args.raw, args.prop, args.tolerance, args.outline, punch_holes=True)
        return
    if args.all:
        dirs = sorted(p for p in (ROOT / "art_src" / "beasts").iterdir() if p.is_dir())
        raws = []
        for d in dirs:
            if (d / "raw.jpg").exists():
                raws.append(d / "raw.jpg")
            elif (d / "raw.png").exists():
                raws.append(d / "raw.png")
        if not raws:
            raise SystemExit("art_src/beasts/ 下没有 raw.jpg 或 raw.png")
        for raw in raws:
            bid = raw.parent.name
            accent_file = raw.parent / "accent.txt"
            accent = args.accent or (accent_file.read_text(encoding="utf-8").strip() if accent_file.exists() else None)
            process(raw, bid, args.element or element_of(bid), accent, args.tolerance, args.outline,
                    mode=args.mode, punch_holes=args.punch_holes, weight=args.weight)
        build_contact_sheet()
        return
    if not args.raw or not args.beast_id:
        ap.error("需要 raw 图片路径和 beast_id，或者用 --all / --prop")
    process(args.raw, args.beast_id, args.element or element_of(args.beast_id), args.accent,
            args.tolerance, args.outline, mode=args.mode, punch_holes=args.punch_holes, weight=args.weight)


if __name__ == "__main__":
    main()
