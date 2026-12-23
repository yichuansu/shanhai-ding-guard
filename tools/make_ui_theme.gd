extends SceneTree
## 生成全局界面主题 res://assets/ui_theme.tres：字体、字号、青铜纹样按钮与面板。改主题后重跑：
##   python3 tools/art/make_ui_textures.py     # 先生成贴图
##   godot --headless --path . --script res://tools/make_ui_theme.gd


func _initialize() -> void:
	var theme := Theme.new()
	theme.default_font = load("res://assets/fonts/NotoSansSC-Subset.ttf")
	theme.default_font_size = 24
	theme.set_color("font_color", "Button", Color("f5f1e8"))
	theme.set_color("font_hover_color", "Button", Color("fff8e6"))
	theme.set_color("font_pressed_color", "Button", Color("f6e4b5"))
	theme.set_color("font_hover_pressed_color", "Button", Color("fff2cc"))
	theme.set_color("font_focus_color", "Button", Color("f5f1e8"))
	# 禁用按钮改为清晰可读的深石灰色（原 8a8478 在浅灰底上对比度过低）
	theme.set_color("font_disabled_color", "Button", Color("5c554a"))
	theme.set_color("font_color", "Label", Color("1c2421"))
	var states := {
		"normal": "button_normal",
		"hover": "button_hover",
		"pressed": "button_toggled",
		"hover_pressed": "button_hover",
		"disabled": "button_disabled",
	}
	for state: String in states:
		theme.set_stylebox(state, "Button", _box("res://assets/ui/%s.png" % states[state], 24, Vector4(20, 10, 20, 10)))
	var focus := StyleBoxEmpty.new()
	theme.set_stylebox("focus", "Button", focus)
	theme.set_stylebox("panel", "PanelContainer", _box("res://assets/ui/panel.png", 34, Vector4(30, 28, 30, 28)))

	# 朱砂印章主按钮变体（PrimaryButton）：供开始、继续等核心行动按钮使用
	theme.set_type_variation("PrimaryButton", "Button")
	theme.set_color("font_color", "PrimaryButton", Color("fbf6ea"))
	theme.set_color("font_hover_color", "PrimaryButton", Color("ffffff"))
	theme.set_color("font_pressed_color", "PrimaryButton", Color("f2d79c"))
	theme.set_color("font_focus_color", "PrimaryButton", Color("fbf6ea"))
	theme.set_color("font_disabled_color", "PrimaryButton", Color("5c554a"))
	var p_states := {
		"normal": "button_primary_normal",
		"hover": "button_primary_hover",
		"pressed": "button_primary_pressed",
		"hover_pressed": "button_primary_hover",
		"disabled": "button_disabled",
	}
	for state: String in p_states:
		theme.set_stylebox(state, "PrimaryButton", _box("res://assets/ui/%s.png" % p_states[state], 24, Vector4(20, 10, 20, 10)))
	theme.set_stylebox("focus", "PrimaryButton", focus)

	var err := ResourceSaver.save(theme, "res://assets/ui_theme.tres")
	print("ui_theme.tres 已生成" if err == OK else "保存失败 %d" % err)
	quit()


func _box(path: String, margin: float, content: Vector4) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = load(path)
	box.texture_margin_left = margin
	box.texture_margin_top = margin
	box.texture_margin_right = margin
	box.texture_margin_bottom = margin
	box.content_margin_left = content.x
	box.content_margin_top = content.y
	box.content_margin_right = content.z
	box.content_margin_bottom = content.w
	return box
