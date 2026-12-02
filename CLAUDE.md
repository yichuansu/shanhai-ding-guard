# 山海守鼎：给 Claude 的工作约定

这份文件由此前在云端进行的开发会话整理而成，Claude Code 打开本项目时会自动读取。
玩法、目录结构、各系统规则以 `README.md` 为准；美术规范见 `docs/ART_SPEC.md`、`docs/ART_PIPELINE.md`。

## 项目是什么

- 《山海经》题材的**捕获异兽当塔**的肉鸽塔防：路线图（战斗 / 精英 / 奇遇 / 集市 / 炼鼎 / 祭祀 / 首领），两州（冀州 → 青州），三位守鼎人，鼎劫 1–10 级。
- 引擎 **Godot 4.7.2**，GDScript 静态类型。仓库根目录就是 Godot 工程（原 Unity 版已清除，最后的 Unity 提交是 `f4aa7e7`）。
- 对标顶级肉鸽（杀戮尖塔、Shattered Pixel Dungeon、Brogue 等）；数值按同类热门游戏的手感堆。

## 用户的偏好（必须遵守）

- 用中文交流，提交信息也用中文。
- **直接在 `main` 上提交并推送**，不开 PR（除非用户要求）。每做完一块就提交。
- 美术方向是 **"古籍刻本 × 青铜拓片"**：宣纸、淡墨、青铜纹样、剪纸异兽。**不要用 Unity 时期的 Q 版卡通风格**。
- 用户不会画画：美术靠代码生成（`tools/art/`）或 AI 工具。

## 架构要点

- `sim/battle_sim.gd`：确定性的 10Hz 战斗模拟（RefCounted，不碰场景树），顶部注释列了所有效果 trigger / op。表现层只读字段、用 `queue_*` 提交意图。
- 内容是数据驱动的 `.tres`，由 `tools/seed_graybox_content.gd` 生成：**改数值改生成脚本再重新生成，不要手改 .tres**。
- 随机全部由种子派生（`RngStream.derive_seed`），同种子同结果；每日挑战依赖这一点。
- `run/`：一局的状态与规则（`run_state.gd`、`run_rules.gd`、`learning.gd` 异兽习得）。`meta/`：跨局档案（图鉴、鼎劫、守鼎人解锁、战绩 `run_history.gd`、每日挑战 `daily.gd`）。
- 存档 JSON，新字段一律 `d.get(key, 默认值)` 兼容旧档。
- 界面主题在 `Game._ready` 运行时挂到根窗口（不写进工程设置，避免全新克隆首次导入时报错）。
- 战场路径：数据里是控制点，`PathCurve.smooth`（Chaikin 4 轮）圆成曲线；`tools/art/make_backgrounds.py` 用同一算法画背景。改路线后要重新生成背景。

## 常用命令

```
godot --headless --path . --import                                  # 新增 class_name 后先刷新类缓存
godot --headless --path . -s tests/run_tests.gd                     # 全部测试（目前 118 个，必须全绿）
godot --headless --path . --script res://tools/simulate_runs.gd     # 整局平衡模拟（3 守鼎人 × 20 局）
godot --headless --path . --script res://tools/simulate_runs.gd -- --matrix
python3 tools/art/make_backgrounds.py                               # 重新生成战场背景
```

- 截图验证：写一个临时的 `tools/_shot_tmp.gd`（SceneTree 脚本，autoload 在第一帧之后才可用，所以在 `_process` 的第 2 帧再设置数据、切场景），用 `godot --rendering-driver opengl3 --resolution 1920x1080 --path . -s tools/_shot_tmp.gd` 运行（Linux 无显示器时套 `xvfb-run -a`），**用完删掉**。
- 字体是 Noto Sans SC 子集（`tools/subset_font.py`，含 GB2312 一级字库）；新文案用到生僻字要重新裁剪，`test_font_covers_all_content_text` 会把关。

## 平衡基准（自动玩家，20 局 × 3 守鼎人）

- 当前通关率约 28/60（铸鼎匠 ~10、巫祝 ~8、羿裔 ~10）。改动数值后跑模拟对比，保持在 25–30/60 左右。
- 关键常量：`RunState.DIFFICULTY_PER_LAYER = 0.12`、`DIFFICULTY_PER_ACT = 0.12`；首领血量 相柳 14000、蜚 18000。
- 异兽习得门槛：普通 2 次、精英 1 次（按模拟定，每局平均习得约 1.2 只）。

## 已完成的大块

P1 / P2 玩法、图鉴、青州、守鼎人平衡与解锁、鼎劫、美术流程（30 只剪纸异兽、宣纸战场背景、铜鼎、青铜纹样界面）、圆润路径、异兽习得（含满了弹窗选择改学）、战绩与死因、每日挑战、Android 导出预设（`export_presets.cfg`：arm64、横屏沉浸、调试签名）。

## 下一步（用户最近的意图）

1. **在本地 Mac 上打 Android 包并装到已连接的手机上看效果**：
   - 需要 Godot 4.7.2 导出模板、JDK 17、Android SDK（platform-tools、build-tools），在编辑器设置 → 导出 → Android 填路径。
   - `mkdir -p build/android && godot --headless --export-debug "Android" build/android/shanhai.apk && adb install -r build/android/shanhai.apk`，或编辑器右上角一键部署。
2. 真机上要重点看：战斗阵容栏的数值和习得进度目前**只在鼠标悬停提示里**，触屏看不到，需要改成长按或详情面板；1920×1080 设计分辨率在小屏上的字号；鼎位和捕获的点击判定范围；敌人多时的帧率。
3. 之后可做：打击特效（命中火花、水墨晕染、收服剪纸飞散）、音乐音效、第三州。
