## Player controller for vertical slice: move, jump, dash, and basic melee attack.
extends CharacterBody2D

@export var move_speed: float = 220.0
@export var jump_velocity: float = -420.0
@export var gravity_scale: float = 1.0

@export var dash_speed: float = 1400.0
@export var dash_duration: float = 0.24
@export var dash_cooldown: float = 0.45

@export var max_hp: int = 5
@export var attack_damage: int = 1
@export var attack_cooldown: float = 0.25
@export var fall_death_delay: float = 2.0

@onready var attack_area: Area2D = $AttackArea
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

var _gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")
var _facing_direction: int = 1

var _dash_time_left: float = 0.0
var _dash_cooldown_left: float = 0.0
var _dash_direction: int = 1

var current_hp: int = 0
var _attack_cooldown_left: float = 0.0
var _air_time: float = 0.0
var _is_attack_anim_playing: bool = false
var _is_dead: bool = false
var _player_hp_bar: ProgressBar


func _ready() -> void:
	current_hp = max_hp
	add_to_group("player")
	_cache_player_hp_bar()
	_ensure_attack_action_binding()
	_ensure_sprite_animations()

	# Warn when custom actions are missing; keyboard fallback still works.
	var required_actions := ["move_left", "move_right", "jump", "dash", "attack"]
	for action_name in required_actions:
		if not InputMap.has_action(action_name):
			push_warning("Missing InputMap action: %s" % action_name)

	animated_sprite.animation_finished.connect(_on_animated_sprite_animation_finished)
	_update_hp_bar()
	_update_animation()


func _physics_process(delta: float) -> void:
	if _is_dead:
		velocity = Vector2.ZERO
		_update_animation()
		return

	_update_timers(delta)
	_handle_attack()
	_handle_dash_input()

	if _dash_time_left > 0.0:
		velocity.x = _dash_direction * dash_speed
		velocity.y = 0.0
		move_and_slide()
		_update_fall_death(delta)
		_update_animation()
		return

	_handle_gravity(delta)
	_handle_jump()
	_handle_horizontal_move()
	move_and_slide()
	_update_fall_death(delta)
	_update_animation()


func _update_timers(delta: float) -> void:
	_dash_time_left = maxf(_dash_time_left - delta, 0.0)
	_dash_cooldown_left = maxf(_dash_cooldown_left - delta, 0.0)
	_attack_cooldown_left = maxf(_attack_cooldown_left - delta, 0.0)


func _handle_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y += _gravity * gravity_scale * delta


func _handle_jump() -> void:
	if _is_jump_just_pressed() and is_on_floor():
		velocity.y = jump_velocity


func _handle_horizontal_move() -> void:
	var input_axis: float = _get_horizontal_input()
	if input_axis != 0.0:
		_facing_direction = int(sign(input_axis))
	velocity.x = input_axis * move_speed


func _handle_dash_input() -> void:
	if not _is_dash_just_pressed():
		return
	if _dash_time_left > 0.0 or _dash_cooldown_left > 0.0:
		return

	var input_axis: float = _get_horizontal_input()
	if input_axis != 0.0:
		_dash_direction = int(sign(input_axis))
		_facing_direction = _dash_direction
	else:
		_dash_direction = _facing_direction

	_dash_time_left = dash_duration
	_dash_cooldown_left = dash_cooldown


func _handle_attack() -> void:
	if not _is_attack_just_pressed():
		return
	if _attack_cooldown_left > 0.0:
		return

	_attack_cooldown_left = attack_cooldown
	_start_attack_animation()

	for body in attack_area.get_overlapping_bodies():
		if body != self and body.has_method("take_damage"):
			body.take_damage(attack_damage)


func _get_horizontal_input() -> float:
	var left_pressed: bool = Input.is_action_pressed("move_left") or Input.is_physical_key_pressed(KEY_A)
	var right_pressed: bool = Input.is_action_pressed("move_right") or Input.is_physical_key_pressed(KEY_D)
	return float(right_pressed) - float(left_pressed)


func _is_jump_just_pressed() -> bool:
	return Input.is_action_just_pressed("jump") or Input.is_physical_key_pressed(KEY_SPACE)


func _is_dash_just_pressed() -> bool:
	return Input.is_action_just_pressed("dash") or Input.is_physical_key_pressed(KEY_SHIFT)


func _is_attack_just_pressed() -> bool:
	return Input.is_action_just_pressed("attack")


func _update_animation() -> void:
	animated_sprite.flip_h = _facing_direction < 0

	if _is_dead:
		if animated_sprite.sprite_frames.has_animation("death") and animated_sprite.animation != "death":
			_play_animation_from_start("death")
		return

	if _is_attack_anim_playing:
		if animated_sprite.sprite_frames.has_animation("attack") and (
			animated_sprite.animation != "attack" or not animated_sprite.is_playing()
		):
			_play_animation_from_start("attack")
		return

	if _dash_time_left > 0.0:
		if animated_sprite.sprite_frames.has_animation("dash"):
			if animated_sprite.animation != "dash" or not animated_sprite.is_playing():
				animated_sprite.play("dash")
		elif animated_sprite.sprite_frames.has_animation("run"):
			if animated_sprite.animation != "run" or not animated_sprite.is_playing():
				animated_sprite.play("run")
		return

	if not is_on_floor():
		if animated_sprite.sprite_frames.has_animation("jump"):
			if animated_sprite.animation != "jump" or not animated_sprite.is_playing():
				animated_sprite.play("jump")
		return

	var is_running: bool = absf(velocity.x) > 0.1 and is_on_floor()

	if is_running:
		var move_animation: StringName = &"walk"
		if not animated_sprite.sprite_frames.has_animation(move_animation):
			move_animation = &"run"
		if animated_sprite.sprite_frames.has_animation(move_animation):
			if animated_sprite.animation != move_animation or not animated_sprite.is_playing():
				animated_sprite.play(move_animation)
		return

	if animated_sprite.sprite_frames.has_animation("idle"):
		if animated_sprite.animation != "idle" or not animated_sprite.is_playing():
			animated_sprite.play("idle")
		return

	animated_sprite.stop()
	animated_sprite.frame = 0


func _ensure_attack_action_binding() -> void:
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")

	var has_j_binding: bool = false
	for event in InputMap.action_get_events("attack"):
		if event is InputEventKey:
			var key_event: InputEventKey = event
			if key_event.physical_keycode == KEY_J or key_event.keycode == KEY_J:
				has_j_binding = true
				break

	if has_j_binding:
		return

	var j_key_event := InputEventKey.new()
	j_key_event.physical_keycode = KEY_J
	j_key_event.keycode = KEY_J
	InputMap.action_add_event("attack", j_key_event)


func _ensure_sprite_animations() -> void:
	var frames: SpriteFrames = animated_sprite.sprite_frames
	if frames == null:
		return

	if frames.has_animation("attack"):
		frames.set_animation_loop("attack", false)
	if frames.has_animation("death"):
		frames.set_animation_loop("death", false)

	_ensure_death_animation(frames)


func _ensure_death_animation(frames: SpriteFrames) -> void:
	if frames.has_animation("death"):
		frames.set_animation_loop("death", false)
		return

	var death_sheet: Texture2D = load("res://assets/sprites/player/Death.png")
	if death_sheet == null:
		push_warning("Missing death spritesheet: res://assets/sprites/player/Death.png")
		return

	frames.add_animation("death")
	frames.set_animation_speed("death", 8.0)
	frames.set_animation_loop("death", false)

	var frame_size := Vector2(64, 64)
	for y in range(3):
		for x in range(3):
			var frame_texture := AtlasTexture.new()
			frame_texture.atlas = death_sheet
			frame_texture.region = Rect2(Vector2(x, y) * frame_size, frame_size)
			frames.add_frame("death", frame_texture)


func _update_fall_death(delta: float) -> void:
	if is_on_floor():
		_air_time = 0.0
		return

	_air_time += delta
	if _air_time >= fall_death_delay:
		_trigger_death()


func _trigger_death() -> void:
	if _is_dead:
		return

	_is_dead = true
	_is_attack_anim_playing = false
	_dash_time_left = 0.0
	_dash_cooldown_left = 0.0
	velocity = Vector2.ZERO
	_update_hp_bar()

	if animated_sprite.sprite_frames.has_animation("death"):
		_play_animation_from_start("death")
	else:
		animated_sprite.stop()
		animated_sprite.frame = 0


func take_damage(amount: int) -> void:
	if _is_dead:
		return

	current_hp = max(current_hp - amount, 0)
	_update_hp_bar()
	if current_hp <= 0:
		_trigger_death()


func _start_attack_animation() -> void:
	if _is_dead:
		return
	if not animated_sprite.sprite_frames.has_animation("attack"):
		return

	_is_attack_anim_playing = true
	_play_animation_from_start("attack")


func _play_animation_from_start(animation_name: StringName) -> void:
	if not animated_sprite.sprite_frames.has_animation(animation_name):
		return

	animated_sprite.animation = animation_name
	animated_sprite.frame = 0
	animated_sprite.frame_progress = 0.0
	animated_sprite.play()


func _on_animated_sprite_animation_finished() -> void:
	if animated_sprite.animation == "attack":
		_is_attack_anim_playing = false


func _cache_player_hp_bar() -> void:
	var current_scene: Node = get_tree().current_scene
	if current_scene == null:
		return

	var hp_bar_node := current_scene.get_node_or_null("UI/PlayerHP")
	if hp_bar_node is ProgressBar:
		_player_hp_bar = hp_bar_node


func _update_hp_bar() -> void:
	if _player_hp_bar == null:
		return

	_player_hp_bar.min_value = 0
	_player_hp_bar.max_value = max_hp
	_player_hp_bar.value = current_hp
