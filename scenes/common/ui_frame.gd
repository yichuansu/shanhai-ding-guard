class_name UiFrame
extends RefCounted
## 设计画幅与触屏缩放。
## 设计分辨率 1920×1080，拉伸模式 expand。触屏设备上整体界面放大 TOUCH_SCALE 倍
## （根窗口 content_scale_factor），相当于按 1280×720 级别的虚拟画布排版：
## 文字、按钮、卡片一起变大，点击区域也跟着变大。桌面加 `-- --touch-ui` 可以模拟。
## 界面内容放在居中、最宽 1920 的画幅里，比这更宽的屏两侧由宣纸底 / 战场背景铺满。
## 画布高度在手机上总是 720，宽度随屏幕比例变（16:9 约 1280，20:9 约 1600），iPad 4:3 约 1280×960。

const DESIGN_WIDTH := 1920.0
const DESIGN_HEIGHT := 1080.0
const TOUCH_SCALE := 1.5
## 安全区以内再留的空隙
const SAFE_GAP := 8.0

static var touch_ui: bool = DisplayServer.is_touchscreen_available() or OS.get_cmdline_user_args().has("--touch-ui")


static func apply_scale(window: Window) -> void:
	if touch_ui:
		window.content_scale_factor = TOUCH_SCALE


## 安全区边距（界面画布单位，左 / 上 / 右 / 下）：避开手机圆角、刘海 / 灵动岛、底部横条。
## 只在移动设备上读系统安全区（桌面上那是"屏幕去掉菜单栏和程序坞"，和窗口无关）；
## 桌面可以用 `-- --safe-area=左,上,右,下`（物理像素）模拟，例如 iPhone 15 Plus 横屏 `177,0,177,63`。
static func safe_insets(vp: Viewport) -> Vector4:
	var px := Vector4.ZERO
	var win := Vector2(DisplayServer.window_get_size())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--safe-area="):
			var parts := arg.trim_prefix("--safe-area=").split(",")
			if parts.size() == 4:
				px = Vector4(float(parts[0]), float(parts[1]), float(parts[2]), float(parts[3]))
	if px == Vector4.ZERO and OS.has_feature("mobile"):
		var safe := Rect2(DisplayServer.get_display_safe_area())
		var screen := Vector2(DisplayServer.screen_get_size())
		if safe.size.x > 0 and safe.size.y > 0:
			px = Vector4(safe.position.x, safe.position.y, screen.x - safe.end.x, screen.y - safe.end.y)
			win = screen
	if px == Vector4.ZERO or win.y <= 0:
		return Vector4.ZERO
	# 物理像素 → 界面画布单位
	var k := vp.get_visible_rect().size.y / win.y
	return Vector4(maxf(px.x, 0), maxf(px.y, 0), maxf(px.z, 0), maxf(px.w, 0)) * k


## 让全屏内容层只占居中的画幅（最宽 DESIGN_WIDTH），左右再各留 margin_x、上下留 margin_y；
## 同时避开安全区（安全区比边距宽时，用安全区再加一点空隙）。
static func center(c: Control, margin_x: float, margin_y: float) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	var fit := func() -> void:
		var vp := c.get_viewport()
		var extra := maxf(c.get_viewport_rect().size.x - DESIGN_WIDTH, 0.0) / 2.0
		var safe := safe_insets(vp)
		c.offset_left = maxf(extra + margin_x, safe.x + SAFE_GAP)
		c.offset_right = -maxf(extra + margin_x, safe.z + SAFE_GAP)
		c.offset_top = maxf(margin_y, safe.y + (SAFE_GAP if safe.y > 0 else 0.0))
		c.offset_bottom = -maxf(margin_y, safe.w + (SAFE_GAP if safe.w > 0 else 0.0))
	c.tree_entered.connect(func() -> void:
		fit.call()
		if not c.get_viewport().size_changed.is_connected(fit):
			c.get_viewport().size_changed.connect(fit), CONNECT_ONE_SHOT)


## 触屏上能拖着滚动的列表：手指按在列表里的按钮上也能拖（按钮把事件往上传给滚动容器），
## 拖动超过死区就算滚动、不触发按钮。之后动态加进来的按钮也自动处理。
static func touch_scroll(scroll: ScrollContainer) -> void:
	scroll.scroll_deadzone = 12
	_pass_through(scroll)
	scroll.child_entered_tree.connect(_on_scroll_child.bind(scroll))
	scroll.scroll_started.connect(_cancel_presses.bind(scroll))


## 开始拖动滚动：取消列表里按钮的按下状态，松手时不会当成点了按钮
static func _cancel_presses(n: Node) -> void:
	for c in n.get_children():
		if c is BaseButton and not (c as BaseButton).disabled:
			(c as BaseButton).disabled = true
			(c as BaseButton).disabled = false
		_cancel_presses(c)


static func _on_scroll_child(_n: Node, scroll: ScrollContainer) -> void:
	_pass_through.call_deferred(scroll)


static func _pass_through(n: Node) -> void:
	for c in n.get_children():
		if c is Control and (c as Control).mouse_filter == Control.MOUSE_FILTER_STOP and not c is ScrollContainer:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_PASS
		if not c.child_entered_tree.is_connected(_on_child_entered):
			c.child_entered_tree.connect(_on_child_entered)
		_pass_through(c)


static func _on_child_entered(n: Node) -> void:
	if n is Control and (n as Control).mouse_filter == Control.MOUSE_FILTER_STOP and not n is ScrollContainer:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_PASS
	if not n.child_entered_tree.is_connected(_on_child_entered):
		n.child_entered_tree.connect(_on_child_entered)
