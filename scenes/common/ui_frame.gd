class_name UiFrame
extends RefCounted
## 设计画幅与触屏缩放。
## 设计分辨率 1920×1080，拉伸模式 expand。触屏设备上整体界面放大 TOUCH_SCALE 倍
## （根窗口 content_scale_factor），相当于按 1280×720 级别的虚拟画布排版：
## 文字、按钮、卡片一起变大，点击区域也跟着变大。桌面加 `-- --touch-ui` 可以模拟。
## 界面内容放在居中、最宽 1920 的画幅里，比这更宽的屏两侧由宣纸底 / 战场背景铺满。

const DESIGN_WIDTH := 1920.0
const DESIGN_HEIGHT := 1080.0
const TOUCH_SCALE := 1.5

static var touch_ui: bool = DisplayServer.is_touchscreen_available() or OS.get_cmdline_user_args().has("--touch-ui")


static func apply_scale(window: Window) -> void:
	if touch_ui:
		window.content_scale_factor = TOUCH_SCALE


## 让全屏内容层只占居中的画幅（最宽 DESIGN_WIDTH），左右再各留 margin_x、上下留 margin_y。
static func center(c: Control, margin_x: float, margin_y: float) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	var fit := func() -> void:
		var extra := maxf(c.get_viewport_rect().size.x - DESIGN_WIDTH, 0.0) / 2.0
		c.offset_left = extra + margin_x
		c.offset_right = -extra - margin_x
		c.offset_top = margin_y
		c.offset_bottom = -margin_y
	c.tree_entered.connect(func() -> void:
		fit.call()
		if not c.get_viewport().size_changed.is_connected(fit):
			c.get_viewport().size_changed.connect(fit), CONNECT_ONE_SHOT)
