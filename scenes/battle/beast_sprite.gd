class_name BeastSprite
extends Node2D
## 一只异兽的精灵：单张刻本图 + 皮影戏风格程序动作。
## 原点是脚底中心；图朝右画，朝左时水平翻转。
## 支持形态分化（四足步走 / 飞禽悬浮 / 蛇龙游行）、出怪淡入、部署弹性落座、
## 升级脉冲、攻击前冲、接战互搏、受击闪白抖动、死亡倒下与收服缩卷飞入铜鼎。

signal finished_dying
signal finished_capture

enum MoveStyle { WALK, FLOAT, SLITHER }

const SHADER := preload("res://art/shaders/beast_flash.gdshader")
const TINT_FROZEN := Color(0.56, 0.79, 0.98, 0.45)
const TINT_STUNNED := Color(0.42, 0.11, 0.6, 0.5)
const TINT_UPGRADE := Color(0.96, 0.80, 0.34, 0.65)
const TINT_CAPTURE := Color(0.92, 0.72, 0.22, 0.55)

var facing := 1.0
var moving := false
var height := 110.0
var move_style: int = MoveStyle.WALK

var _sprite := Sprite2D.new()
var _mat := ShaderMaterial.new()
var _time := 0.0
var _attack_t := 1.0
var _attack_dir := Vector2.RIGHT
var _hit_t := 1.0
var _spawn_t := 1.0
var _deploy_t := 1.0
var _upgrade_t := 1.0
var _clash_t := 1.0
var _clash_dir := Vector2.RIGHT
var _dying := false
var _die_t := 0.0
var _capturing := false
var _capture_t := 0.0
var _capture_from := Vector2.ZERO
var _capture_ctrl := Vector2.ZERO
var _capture_to := Vector2.ZERO
var _level_scale := 1.0
var _base_tint := Color(1, 1, 1, 0)


func _init() -> void:
	_mat.shader = SHADER
	_sprite.material = _mat
	_sprite.centered = false
	add_child(_sprite)


func setup(texture: Texture2D, display_height: float, style: int = MoveStyle.WALK) -> void:
	_sprite.texture = texture
	height = display_height
	move_style = style
	_sprite.offset = Vector2(-texture.get_width() / 2.0, -texture.get_height())
	reset()


func reset() -> void:
	_time = randf() * 10.0
	_attack_t = 1.0
	_hit_t = 1.0
	_spawn_t = 1.0
	_deploy_t = 1.0
	_upgrade_t = 1.0
	_clash_t = 1.0
	_dying = false
	_die_t = 0.0
	_capturing = false
	_capture_t = 0.0
	_level_scale = 1.0
	_base_tint = Color(1, 1, 1, 0)
	modulate = Color.WHITE
	visible = true
	_mat.set_shader_parameter("tint", _base_tint)
	_mat.set_shader_parameter("flash", 0.0)


func set_level(level: int) -> void:
	_level_scale = 1.0 + 0.07 * (level - 1)


func set_tint(tint: Color) -> void:
	_base_tint = tint
	if not _capturing and _upgrade_t >= 0.4:
		_mat.set_shader_parameter("tint", tint)


func play_spawn() -> void:
	_spawn_t = 0.0


func play_deploy() -> void:
	_deploy_t = 0.0


func play_upgrade() -> void:
	_upgrade_t = 0.0


func attack(direction: Vector2) -> void:
	_attack_t = 0.0
	if direction.length() > 0.1:
		_attack_dir = direction.normalized()
		facing = 1.0 if direction.x >= 0.0 else -1.0


func play_clash(direction: Vector2) -> void:
	_clash_t = 0.0
	if direction.length() > 0.1:
		_clash_dir = direction.normalized()


func hit() -> void:
	_hit_t = 0.0


func die() -> void:
	_dying = true
	_die_t = 0.0


## 收服动画：异兽本体缩卷为墨金剪纸影，沿抛物线弧线飞入铜鼎口。
func capture_to(target_world_pos: Vector2) -> void:
	_capturing = true
	_capture_t = 0.0
	_capture_from = position
	_capture_to = target_world_pos
	_capture_ctrl = _capture_from.lerp(_capture_to, 0.5) + Vector2(0, -200.0)


func is_busy() -> bool:
	return _dying or _capturing


func _process(delta: float) -> void:
	if _sprite.texture == null:
		return
	_time += delta
	_attack_t = minf(_attack_t + delta, 1.0)
	_hit_t = minf(_hit_t + delta, 1.0)
	_spawn_t = minf(_spawn_t + delta, 1.0)
	_deploy_t = minf(_deploy_t + delta, 1.0)
	_upgrade_t = minf(_upgrade_t + delta, 1.0)
	_clash_t = minf(_clash_t + delta, 1.0)

	var base := height / _sprite.texture.get_height() * _level_scale
	var sx := 1.0
	var sy := 1.0
	var offset := Vector2.ZERO
	var rot := 0.0
	var alpha := 1.0

	# 1. 收服吸入动画（最高优先级，接管位置与缩放）
	if _capturing:
		_capture_t += delta
		var k := clampf(_capture_t / 0.68, 0.0, 1.0)
		var u := 1.0 - k
		# 先在原地略微提气收缩（前 0.22），再加速飞入铜鼎
		if k < 0.22:
			var pk := k / 0.22
			offset.y -= sin(pk * PI * 0.5) * 26.0
			sx = 1.0 - 0.18 * pk
			sy = 1.0 + 0.14 * pk
			rot = facing * pk * 0.22
		else:
			var fk := (k - 0.22) / 0.78
			var ease := fk * fk * (3.0 - 2.0 * fk)
			var eu := 1.0 - ease
			position = _capture_from * (eu * eu) + _capture_ctrl * (2.0 * eu * ease) + _capture_to * (ease * ease)
			var shrink := lerpf(0.88, 0.16, ease)
			sx = shrink
			sy = shrink
			rot = facing * (0.22 + fk * 5.2)
			alpha = 1.0 - maxf((fk - 0.72) / 0.28, 0.0)
		_mat.set_shader_parameter("tint", Color(TINT_CAPTURE.r, TINT_CAPTURE.g, TINT_CAPTURE.b, 0.25 + 0.55 * k))
		_mat.set_shader_parameter("flash", 0.35 * sin(k * PI))
		modulate.a = alpha
		_sprite.position = offset
		_sprite.rotation = rot
		_sprite.scale = Vector2(base * sx * facing, base * sy)
		queue_redraw()
		if k >= 1.0:
			_capturing = false
			visible = false
			finished_capture.emit()
		return

	# 2. 按形态分化的行走 / 悬浮 / 蛇行 / 待机动作
	if moving and not _dying:
		match move_style:
			MoveStyle.FLOAT:
				# 飞禽与云煞：平滑波浪悬浮 + 轻微前倾滑翔
				var wave := sin(_time * 4.8)
				offset.y -= height * 0.09 + wave * height * 0.045
				rot = facing * (0.05 + cos(_time * 4.8) * 0.035)
				sy = 1.0 + wave * 0.025
				sx = 1.0 - wave * 0.015
			MoveStyle.SLITHER:
				# 蛇龙类：贴地柔和波浪扭进
				var sway := sin(_time * 6.0)
				offset.y -= absf(sway) * height * 0.02
				rot = sway * 0.045
				sx = 1.0 + sway * 0.045
				sy = 1.0 - sway * 0.03
			_:
				# 四足/步走类：沉稳颠步
				var step := absf(sin(_time * 7.0))
				offset.y -= step * height * 0.055
				rot = sin(_time * 7.0) * 0.048
				sy = 1.0 - (1.0 - step) * 0.04
	else:
		if move_style == MoveStyle.FLOAT:
			var hover := sin(_time * 3.0)
			offset.y -= height * 0.05 + hover * height * 0.028
			sy = 1.0 + hover * 0.02
		else:
			sy = 1.0 + sin(_time * 2.4) * 0.025
			sx = 1.0 - sin(_time * 2.4) * 0.012

	# 3. 出怪柔淡入
	if _spawn_t < 0.26:
		var sk := _spawn_t / 0.26
		alpha = sk
		var pop := lerpf(0.76, 1.0, 1.0 - pow(1.0 - sk, 3.0))
		sx *= pop
		sy *= pop

	# 4. 部署弹性落座（从上方轻落 + 压缩回弹）
	if _deploy_t < 0.34:
		var dk := _deploy_t / 0.34
		if dk < 0.42:
			var fall := dk / 0.42
			offset.y -= (1.0 - fall * fall) * height * 0.42
			sx *= lerpf(0.86, 0.94, fall)
			sy *= lerpf(1.16, 1.06, fall)
			alpha = clampf(fall * 1.4, 0.0, 1.0)
		else:
			var bounce := (dk - 0.42) / 0.58
			var squash := sin(bounce * PI) * (1.0 - bounce * 0.4)
			sx *= 1.0 + 0.18 * squash
			sy *= 1.0 - 0.14 * squash

	# 5. 升级脉冲鼓胀 + 鎏金闪光
	if _upgrade_t < 0.4:
		var uk := _upgrade_t / 0.4
		var swell := sin(uk * PI)
		sx *= 1.0 + 0.18 * swell
		sy *= 1.0 + 0.18 * swell
		offset.y -= 10.0 * swell
		_mat.set_shader_parameter("tint", Color(TINT_UPGRADE.r, TINT_UPGRADE.g, TINT_UPGRADE.b, TINT_UPGRADE.a * (1.0 - uk)))
	else:
		_mat.set_shader_parameter("tint", _base_tint)

	# 6. 攻击前冲 & 接战撞击
	if _attack_t < 0.25:
		var k := _attack_t / 0.25
		var lunge := sin(k * PI) * (1.0 if k > 0.25 else -0.4)
		offset += _attack_dir * lunge * height * 0.17
		sx *= 1.0 + 0.13 * sin(k * PI)
		sy *= 1.0 - 0.08 * sin(k * PI)
	if _clash_t < 0.22:
		var ck := _clash_t / 0.22
		offset += _clash_dir * sin(ck * PI) * height * 0.14
		rot += facing * sin(ck * PI) * 0.08

	# 7. 受击闪白抖动
	if _hit_t < 0.18:
		var k := 1.0 - _hit_t / 0.18
		offset.x += sin(_hit_t * 95.0) * 4.5 * k
		_mat.set_shader_parameter("flash", k * 0.85)
	else:
		_mat.set_shader_parameter("flash", 0.0)

	# 8. 死亡倒下淡出
	if _dying:
		_die_t += delta
		var k := clampf(_die_t / 0.45, 0.0, 1.0)
		rot = facing * k * 1.2
		offset.y += k * height * 0.15
		alpha = 1.0 - k
		if k >= 1.0:
			_dying = false
			visible = false
			finished_dying.emit()

	modulate.a = alpha
	_sprite.position = offset
	_sprite.rotation = rot
	_sprite.scale = Vector2(base * sx * facing, base * sy)
	queue_redraw()


func _draw() -> void:
	if _sprite.texture == null or _capturing:
		return
	# 脚下柔和接地影（浮游类略小且更淡，贴合离地感）
	var float_scale := 0.78 if move_style == MoveStyle.FLOAT else 1.0
	var w := height * 0.42 * _level_scale * float_scale
	var shadow_a := (0.13 if move_style == MoveStyle.FLOAT else 0.19) * modulate.a
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.32))
	draw_circle(Vector2.ZERO, w, Color(0.11, 0.13, 0.12, shadow_a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
