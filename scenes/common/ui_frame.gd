class_name UiFrame
extends RefCounted
## 设计画幅与触屏字号。
## 设计分辨率 1920×1080，拉伸模式 expand：比 16:9 更宽的屏（手机 20:9 等）视口会变宽，
## 界面内容居中放在 1920 宽的画幅里，两侧由宣纸底 / 战场背景铺满。
## 触屏上小字（< 30）放大 1.2 倍；桌面加 `-- --touch-ui` 可以模拟。

const DESIGN_WIDTH := 1920.0
const TOUCH_FONT_SCALE := 1.2
const TOUCH_FONT_LIMIT := 30

static var touch_ui: bool = DisplayServer.is_touchscreen_available() or OS.get_cmdline_user_args().has("--touch-ui")


## 让全屏内容层只占居中的设计画幅，左右再各留 margin_x、上下留 margin_y。
static func center(c: Control, margin_x: float, margin_y: float) -> void:
	c.anchor_left = 0.5
	c.anchor_right = 0.5
	c.anchor_top = 0.0
	c.anchor_bottom = 1.0
	c.offset_left = -DESIGN_WIDTH / 2.0 + margin_x
	c.offset_right = DESIGN_WIDTH / 2.0 - margin_x
	c.offset_top = margin_y
	c.offset_bottom = -margin_y


static func font(size: int) -> int:
	if touch_ui and size < TOUCH_FONT_LIMIT:
		return roundi(size * TOUCH_FONT_SCALE)
	return size
