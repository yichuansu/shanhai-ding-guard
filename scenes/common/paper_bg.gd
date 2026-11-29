class_name PaperBg
extends RefCounted
## 界面的宣纸底：有 art/backgrounds/paper.jpg 就铺纸纹，没有就是纯纸色。

const PAPER := Color("efe9dc")


static func make() -> Control:
	var tex := BeastArt.paper_texture()
	if tex == null:
		var rect := ColorRect.new()
		rect.color = PAPER
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return rect
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t
