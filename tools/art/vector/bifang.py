#!/usr/bin/env python3
"""毕方剪纸风格样张（代码绘制的矢量图）。

依据原文"其状如鹤，一足，赤文青质而白喙，名曰毕方，见则其邑有讹火"：
鹤形、单腿、白喙、火焰尾羽；按配色规则主色用火的赤红（原文"青质"会让它看起来像木属或水属）。

    pip install cairosvg pillow
    python3 tools/art/vector/bifang.py      # 输出 art_src/beasts/bifang/raw.png
    python3 tools/art/prepare_beast.py art_src/beasts/bifang/raw.png bifang --outline 3 --hatch 40 --weight 5

这是过渡用的样张，不是最终的刻本风格美术。
"""
import pathlib
import math
import cairosvg
from PIL import Image

OUT = pathlib.Path(__file__).resolve().parents[3] / "art_src" / "beasts" / "bifang"
OUT.mkdir(parents=True, exist_ok=True)

INK="#1c2421"; SOFT="#3b4540"; HI="#f5f1e8"
RD="#7d2a1d"; R="#b9402c"; RL="#e08a72"
parts=[]; A=parts.append

# 双舌卷尖火焰（局部坐标：底部中心在原点，向上约 100）
FLAME = ("M0,0 C-22,-12 -30,-40 -18,-66 C-12,-80 -22,-92 -34,-100 C-6,-98 8,-80 4,-60 "
         "C10,-70 16,-78 14,-92 C32,-74 34,-46 24,-26 C20,-14 12,-4 0,0 Z")
def flame(x, y, s, rot, fill, sw=5):
    A(f'<path d="{FLAME}" transform="translate({x},{y}) rotate({rot}) scale({s})" fill="{fill}" '
      f'stroke="{INK}" stroke-width="{sw/s:.2f}" stroke-linejoin="round"/>')
def flame_inner(x, y, s, rot):
    A(f'<path d="M0,-8 C-10,-20 -10,-40 -2,-56 C4,-40 10,-26 0,-8 Z" transform="translate({x},{y}) rotate({rot}) scale({s})" fill="{RL}"/>')

# 尾焰
flame(150, 300, 1.55, -62, RD); flame_inner(150, 300, 1.55, -62)
flame(160, 292, 1.25, -38, R); flame_inner(160, 292, 1.25, -38)
flame(140, 312, 1.0, -84, R)
# 散落讹火
flame(74, 232, 0.42, -18, RL, 4); flame(118, 190, 0.32, 8, R, 4); flame(52, 300, 0.3, -30, RL, 4)

# 单腿
leg = "M262,336 L278,404 L256,472"
A(f'<path d="{leg}" fill="none" stroke="{INK}" stroke-width="15" stroke-linejoin="round" stroke-linecap="round"/>')
A(f'<path d="{leg}" fill="none" stroke="{RD}" stroke-width="6" stroke-linejoin="round" stroke-linecap="round"/>')
A(f'<circle cx="278" cy="404" r="7" fill="{RD}" stroke="{INK}" stroke-width="4"/>')
for toe in ["M256,472 L214,494", "M256,472 L262,500", "M256,472 L302,490", "M256,472 L240,460"]:
    A(f'<path d="{toe}" stroke="{INK}" stroke-width="9" stroke-linecap="round"/>')

# 身体
A(f'<path d="M150,292 C178,250 250,236 304,246 C344,254 358,286 344,312 C328,340 280,350 234,346 C194,342 164,326 150,292 Z" '
  f'fill="{R}" stroke="{INK}" stroke-width="7" stroke-linejoin="round"/>')
# 胸前赤文：人字纹
for i in range(3):
    y = 270 + i * 16
    A(f'<path d="M322,{y} l9,8 l9,-8" fill="none" stroke="{HI}" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round"/>')

# 翅膀：一片片尖羽（后长前短），从翅根向后下方展开
for i in range(6):
    t = i / 5
    root_x, root_y = 292 - t * 70, 264 + t * 8
    tip_x, tip_y = 112 - t * 10 + (1 - t) * 60, 300 + t * 26
    w = 15 + 6 * (1 - t)
    ang = math.atan2(tip_y - root_y, tip_x - root_x); nx, ny = -math.sin(ang) * w, math.cos(ang) * w
    col = RD if i % 2 == 0 else R
    d = (f"M{root_x - nx:.1f},{root_y - ny:.1f} Q{(root_x + tip_x) / 2 - nx * 1.6:.1f},{(root_y + tip_y) / 2 - ny * 1.6:.1f} {tip_x:.1f},{tip_y:.1f} "
         f"Q{(root_x + tip_x) / 2 + nx * 1.2:.1f},{(root_y + tip_y) / 2 + ny * 1.2:.1f} {root_x + nx:.1f},{root_y + ny:.1f} Z")
    A(f'<path d="{d}" fill="{col}" stroke="{INK}" stroke-width="5" stroke-linejoin="round"/>')
    A(f'<path d="M{root_x:.1f},{root_y:.1f} L{(root_x * 0.35 + tip_x * 0.65):.1f},{(root_y * 0.35 + tip_y * 0.65):.1f}" stroke="{SOFT}" stroke-width="2"/>')
# 覆羽：鱼鳞纹（三排半圆）
A(f'<path d="M308,252 C272,236 222,238 188,256 C200,276 250,282 304,276 Z" fill="{R}" stroke="{INK}" stroke-width="6" stroke-linejoin="round"/>')
for row, (y, x0, x1) in enumerate([(258, 206, 296), (270, 214, 300)]):
    x = x0 + (row * 8)
    while x < x1:
        A(f'<path d="M{x},{y} a8,7 0 0,0 16,0" fill="none" stroke="{HI}" stroke-width="3" stroke-linecap="round"/>')
        x += 18

# 颈
A(f'<path d="M296,252 C322,222 300,184 320,150 C332,128 352,114 368,114 C364,128 352,136 346,150 C330,186 352,222 330,264 Z" '
  f'fill="{R}" stroke="{INK}" stroke-width="7" stroke-linejoin="round"/>')
for y in (168, 190, 212, 234):
    A(f'<path d="M{322 + (y > 200) * 4},{y} l8,6 l8,-6" fill="none" stroke="{HI}" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round"/>')

# 头冠：三支火焰翎
flame(350, 100, 0.42, -78, RL, 4); flame(356, 94, 0.38, -58, R, 4); flame(364, 92, 0.3, -36, RL, 4)
# 头
A(f'<path d="M340,110 C342,94 358,88 372,90 C388,92 396,102 394,114 C390,128 376,132 362,130 C348,128 340,122 340,110 Z" '
  f'fill="{R}" stroke="{INK}" stroke-width="6.5" stroke-linejoin="round"/>')
A(f'<path d="M352,105 C360,96 378,96 386,106 C378,116 360,116 352,105 Z" fill="{RL}" stroke="{INK}" stroke-width="3"/>')
A(f'<path d="M362,106 C366,101 376,101 380,106 C376,111 366,111 362,106 Z" fill="{HI}" stroke="{INK}" stroke-width="2.5"/>')
A(f'<circle cx="372" cy="106" r="2.8" fill="{INK}"/>')
# 白喙
A(f'<path d="M390,100 L484,118 L392,122 C386,114 386,106 390,100 Z" fill="{HI}" stroke="{INK}" stroke-width="5.5" stroke-linejoin="round"/>')
A(f'<path d="M394,111 L470,117" stroke="{SOFT}" stroke-width="2"/>')

svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512"><g transform="translate(52,24) scale(0.9)">{"".join(parts)}</g></svg>'
cairosvg.svg2png(bytestring=svg.encode(), write_to=str(OUT / "raw.png"), output_width=512, output_height=512)
print("毕方样张 →", OUT / "raw.png")
