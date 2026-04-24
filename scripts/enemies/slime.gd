## Simple slime dummy with HP and optional short patrol.
extends CharacterBody2D

@export var max_hp: int = 3
@export var patrol_speed: float = 40.0
@export var chase_speed: float = 70.0
@export var patrol_distance: float = 80.0
@export var enable_patrol: bool = true
@export var detection_range: float = 180.0
@export var attack_range: float = 32.0
@export var attack_damage: int = 1
@export var attack_cooldown: float = 0.8
@export var gravity_scale: float = 1.0

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

var current_hp: int
var _spawn_x: float
var _direction: int = 1
var _gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")
var _attack_cooldown_left: float = 0.0
var _player: CharacterBody2D
var _is_hit_anim_playing: bool = false
var _is_attack_anim_playing: bool = false
var _is_dead: bool = false


func _ready() -> void:
	current_hp = max_hp
	_spawn_x = global_position.x
	add_to_group("enemy")
	_find_player()
	_ensure_sprite_animations()
	animated_sprite.animation_finished.connect(_on_animated_sprite_animation_finished)
	_update_animation()


func _physics_process(delta: float) -> void:
	if _is_dead:
		velocity = Vector2.ZERO
		_update_animation()
		return

	_attack_cooldown_left = maxf(_attack_cooldown_left - delta, 0.0)
	_find_player()

	if not is_on_floor():
		velocity.y += _gravity * gravity_scale * delta

	velocity.x = _get_horizontal_velocity()
	move_and_slide()
	_try_attack_player()
	_update_animation()


func _get_horizontal_velocity() -> float:
	if _player != null:
		var distance_to_player: float = global_position.distance_to(_player.global_position)
		if distance_to_player <= attack_range:
			_direction = 1 if _player.global_position.x >= global_position.x else -1
			return 0.0
		if distance_to_player <= detection_range:
			_direction = 1 if _player.global_position.x >= global_position.x else -1
			return _direction * chase_speed

	if not enable_patrol:
		return 0.0

	var offset_from_spawn: float = global_position.x - _spawn_x
	if absf(offset_from_spawn) >= patrol_distance:
		_direction *= -1

	return _direction * patrol_speed


func _try_attack_player() -> void:
	if _player == null:
		return
	if _attack_cooldown_left > 0.0:
		return
	if global_position.distance_to(_player.global_position) > attack_range:
		return
	if not _player.has_method("take_damage"):
		return

	_start_attack_animation()
	_player.take_damage(attack_damage)
	_attack_cooldown_left = attack_cooldown


func _find_player() -> void:
	if is_instance_valid(_player):
		return

	var player_node := get_tree().get_first_node_in_group("player")
	if player_node is CharacterBody2D:
		_player = player_node


func take_damage(amount: int) -> void:
	if _is_dead:
		return

	current_hp -= amount
	if current_hp <= 0:
		_trigger_death()
		return

	_start_hit_animation()


func _update_animation() -> void:
	animated_sprite.flip_h = _direction < 0

	if _is_dead:
		if animated_sprite.animation != "die" or not animated_sprite.is_playing():
			_play_animation_from_start("die")
		return

	if _is_hit_anim_playing:
		if animated_sprite.animation != "hit" or not animated_sprite.is_playing():
			_play_animation_from_start("hit")
		return

	if _is_attack_anim_playing:
		if animated_sprite.animation != "attack" or not animated_sprite.is_playing():
			_play_animation_from_start("attack")
		return

	if animated_sprite.sprite_frames.has_animation("run"):
		if animated_sprite.animation != "run" or not animated_sprite.is_playing():
			animated_sprite.play("run")


func _ensure_sprite_animations() -> void:
	var frames: SpriteFrames = animated_sprite.sprite_frames
	if frames == null:
		return

	if frames.has_animation("attack"):
		frames.set_animation_loop("attack", false)
	if frames.has_animation("hit"):
		frames.set_animation_loop("hit", false)
	if frames.has_animation("die"):
		frames.set_animation_loop("die", false)


func _start_attack_animation() -> void:
	if _is_dead or not animated_sprite.sprite_frames.has_animation("attack"):
		return

	_is_attack_anim_playing = true
	_play_animation_from_start("attack")


func _start_hit_animation() -> void:
	if _is_dead or not animated_sprite.sprite_frames.has_animation("hit"):
		return

	_is_hit_anim_playing = true
	_is_attack_anim_playing = false
	_play_animation_from_start("hit")


func _trigger_death() -> void:
	if _is_dead:
		return

	_is_dead = true
	_is_hit_anim_playing = false
	_is_attack_anim_playing = false
	_attack_cooldown_left = 0.0
	velocity = Vector2.ZERO

	if animated_sprite.sprite_frames.has_animation("die"):
		_play_animation_from_start("die")
	else:
		queue_free()


func _play_animation_from_start(animation_name: StringName) -> void:
	if not animated_sprite.sprite_frames.has_animation(animation_name):
		return

	animated_sprite.animation = animation_name
	animated_sprite.frame = 0
	animated_sprite.frame_progress = 0.0
	animated_sprite.play()


func _on_animated_sprite_animation_finished() -> void:
	if animated_sprite.animation == "hit":
		_is_hit_anim_playing = false
	elif animated_sprite.animation == "attack":
		_is_attack_anim_playing = false
	elif animated_sprite.animation == "die":
		queue_free()
