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
- 战场地图：`content/maps/*.tres`（`BattleMapDef`，由生成脚本里的 `MAPS` 表生成），每张对应《山海经》里的一座山（篇目、山名、摘句、河湖海林山），按 2200×1080 设计，比 16:9 宽，铺满宽屏手机。路线形状各不相同（8 字交叉、盘山、泪滴环、绕泽、沿岸），路线自己交叉处背景画成架在上面的木桥；河是蛇曲、宽窄起伏，路面淡土色、边缘毛糙地融进地里。
- 涉水：路线过河处是浅滩（不架桥），`BattleMapDef.fords` 是沿路距离区间，由设计工具用画背景时同一套河宽（`make_backgrounds.river_width_fn` / `ford_spans`）算出，和画面一致。敌人涉水按五行：水属加速、火属大减速、土属无碍、木属稍慢但回血、其余稍慢（`BattleSim.FORD_SPEED` / `FORD_REGEN`）。战斗（`BattleDef`）只管波次，开打时 `RunRules.battle_for_node` 按种子从本州地图里抽一张、可能左右镜像（相邻几层不撞图）；Game 和 `simulate_runs` 共用它。冀州 4 张 + 首领众帝之台，青州 4 张 + 首领太山。
- 战场路径：数据里是控制点，`PathCurve.smooth`（Chaikin 4 轮）圆成曲线；`tools/art/make_backgrounds.py` 用同一算法按地图逐张画背景（`art/backgrounds/maps/<id>.jpg`，四周 300/180 出血，镜像时游戏里翻转）。改路线后要重新生成背景（可只传地图 id）。
- 加 / 改地图的难度基准：冀州路长约 5000–5800、7 个鼎位，青州约 3500–4500、8 个鼎位；鼎位离路 90–200、互相至少 200（`tests/test_maps.gd` 把关）。`simulate_runs` 末尾按地图打印场数、平均掉鼎、输的场数，难度集中在首领图。
- **StringName 不能直接 `sort()`**：它按内部地址排，不同设备、不同启动结果不一样，会破坏同种子同结果。排序一律 `sort_custom` 按 `String` 比。

## 常用命令

```
godot --headless --path . --import                                  # 新增 class_name 后先刷新类缓存
godot --headless --path . -s tests/run_tests.gd                     # 全部测试（目前 118 个，必须全绿）
godot --headless --path . --script res://tools/simulate_runs.gd     # 整局平衡模拟（3 守鼎人 × 20 局）
godot --headless --path . --script res://tools/simulate_runs.gd -- --matrix
python3 tools/art/make_backgrounds.py [地图id…]                     # 重新生成战场背景（不带参数全部重画）
```

- 截图验证：写一个临时的 `tools/_shot_tmp.gd`（SceneTree 脚本，autoload 在第一帧之后才可用，所以在 `_process` 的第 2 帧再设置数据、切场景），用 `godot --rendering-driver opengl3 --resolution 1920x1080 --path . -s tools/_shot_tmp.gd` 运行（Linux 无显示器时套 `xvfb-run -a`），**用完删掉**。
- 字体是 Noto Sans SC 子集（`tools/subset_font.py`，含 GB2312 一级字库）；新文案用到生僻字要重新裁剪，`test_font_covers_all_content_text` 会把关。

## 平衡基准（自动玩家，20 局 × 3 守鼎人）

- 当前通关率约 25/60（铸鼎匠 4、巫祝 7、羿裔 14；修掉排序不确定后结果每次一样）。改动数值后跑模拟对比，保持在 25–30/60 左右。
- 关键常量：`RunState.DIFFICULTY_PER_LAYER = 0.12`、`DIFFICULTY_PER_ACT = 0.12`；首领血量 相柳 14000、蜚 18000。
- 异兽习得门槛：普通 2 次、精英 1 次（按模拟定，每局平均习得约 1.2 只）。

## 已完成的大块

P1 / P2 玩法、图鉴、青州、守鼎人平衡与解锁、鼎劫、美术流程（30 只剪纸异兽、宣纸战场背景、铜鼎、青铜纹样界面）、圆润路径、异兽习得（含满了弹窗选择改学）、战绩与死因、每日挑战、Android 导出预设（`export_presets.cfg`：arm64、横屏沉浸、调试签名）。

## 本地 Mac 打包与真机（已打通）

- Godot 在 `/Applications/Godot.app/Contents/MacOS/Godot`（没有 `godot` 命令）；导出模板、Java 17 路径、调试 keystore 都已配好。
- 打包安装：`mkdir -p build/android && /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-debug "Android" build/android/shanhai.apk && ~/Library/Android/sdk/platform-tools/adb install -r build/android/shanhai.apk`
- 真机截图：`adb exec-out screencap -p > shot.png`。测试机是 OPPO 2400×1080（20:9）。
- iOS 真机（iPhone 15 Plus "Alvis phone"，UDID `00008120-000615642142201E`）：`export_presets.cfg` 的 "iOS" 预设只导出 Xcode 工程，再用 xcodebuild 签名编译、devicectl 安装：
  - `/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-debug "iOS" build/ios/shanhai.ipa`
  - `cd build/ios && xcodebuild -project shanhai.xcodeproj -scheme shanhai -configuration Debug -destination 'id=<UDID>' -derivedDataPath dd -allowProvisioningUpdates DEVELOPMENT_TEAM=LL4U4P9YZ5 CODE_SIGN_STYLE=Automatic build`
  - `xcrun devicectl device install app --device <UDID> dd/Build/Products/Debug-iphoneos/shanhai.app && xcrun devicectl device process launch --device <UDID> com.shanhai.dingguard`
- 推送用 `yichuansu` 账号：本仓库的 remote 带用户名、凭证走 `gh auth git-credential`（本机同时登录了两个 gh 账号）。
- 宽屏 / 触屏适配见 `scenes/common/ui_frame.gd`：触屏上整个界面放大 1.5 倍（根窗口 `content_scale_factor`，相当于 1280×720 级别画布，20:9 手机上视口约 1600×720），所以界面要按 720 高能放下来排版、元素贴边用锚点而不是写死 1920×1080 坐标；内容放在居中、最宽 1920 的画幅里（新界面根节点用 `UiFrame.center`）；战场镜头按视口缩放（`_fit_camera`）。桌面用 `-- --touch-ui` 模拟，截图验证用 `--resolution 2400x1080`。
- 屏幕尺寸：手机上画布高度总是 720，宽度随比例 1280（16:9）～1600（20:9），iPad 约 1280×960。**安全区**（圆角、灵动岛、底部横条）由 `UiFrame.safe_insets` 统一处理，用 `UiFrame.center` 的界面自动避开；iPhone 横屏左右各约 99、底部约 35 画布单位。桌面用 `-- --safe-area=左,上,右,下`（物理像素）模拟，常用组合：iPhone 15 Plus `--resolution 2796x1290 -- --touch-ui --safe-area=177,0,177,63`、iPhone SE `1334x750`、安卓 20:9 `2400x1080`、iPad `2732x2048 … --safe-area=0,0,0,40`。改界面后这几种都截图看一遍。
- 战斗界面：资源条左上、技能左下、暂停倍速和波次右上一列；小条横排（顶栏）或竖排（侧栏）两种，`_fit_camera` 各算一次取战场更大的。镜头把路线、鼎位、铜鼎铺满安全区，只避开这几块界面实际占的框（从大往小试缩放和平移），开场顶部有这座山的标题卡。

## 下一步

1. 已完成：战斗阵容 / 技能长按看详情，宽屏居中，触屏整体放大 1.5 倍，集市与奖励卡片改成图在上；战斗界面按手机塔防排布（四角小条、点空鼎位就地弹建造菜单、点异兽就地弹升级菜单、镜头只框战场实际范围）。
2. 真机上还要看：鼎位和捕获的点击判定范围、敌人多时的帧率、长按手感。
3. 之后可做：打击特效（命中火花、水墨晕染、收服剪纸飞散）、音乐音效、第三州。
