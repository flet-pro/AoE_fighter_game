extends KinematicBody2D
signal attack_landed(target, damage, attack_type)
signal health_changed(new_health)
signal knocked_out(fighter_name)
signal guard_changed(new_guard)
signal guard_broken_changed(is_broken)
signal stamina_changed(new_stamina)
# kind is "hit", "block", "guard_break" or "evade"; point is the contact point.
signal impact(kind, point)

const PUNCH_DAMAGE = 10
const KICK_DAMAGE = 15
const KICK_COOLDOWN = 0.3
const CROUCH_SPEED = 90.0  # matches the crouch_move clip's 12 px per cycle at 2x
const BACKSTEP_SPEED = 450.0
const BACKSTEP_COOLDOWN = 0.3
const GUARD_HOLD_FRAME = 2
const GUARD_RELEASE_FRAME = 3
const GUARD_ANIMATIONS = ["standing_block", "crouch_block", "air_guard"]

# Guard meter: drains while held and when a punch is blocked. A blocked kick,
# or an empty meter, breaks the guard and stuns the fighter.
const GUARD_MAX = 100.0
const GUARD_HOLD_DRAIN = 20.0       # per second while guarding (5 s from full)
const GUARD_PUNCH_DRAIN = 25.0      # per blocked punch
const GUARD_REGEN = 12.0            # per second while not guarding
const GUARD_REGEN_DELAY = 0.6       # seconds after guarding before regen starts
const GUARD_BREAK_STUN = 1.2        # seconds the fighter cannot act
const GUARD_RESTORE_LEVEL = 30.0    # a broken guard is usable again from here

# Stamina: every backstep costs some; it refills slowly.
const STAMINA_MAX = 100.0
const BACKSTEP_STAMINA_COST = 35.0
const STAMINA_REGEN = 12.0          # per second
const STAMINA_REGEN_DELAY = 0.8     # seconds after a backstep before regen starts

# Declare member variables here. Examples:
# var a = 2
# var b = "text"

onready var sprite=$Visuals/AnimatedSprite
onready var body_collision: CollisionShape2D = $BodyCollision

var controls_enabled = true
var attacking = false
var health=100;
var hit_this_attack = false
var jumping = false
var guarding = false
var crouching = false
var reacting_to_hit = false
var guard_meter = GUARD_MAX
var guard_broken = false
var guard_regen_wait = 0.0
var stun_time = 0.0
var stamina = STAMINA_MAX
var stamina_regen_wait = 0.0
export(String) var strike_action = ""
export(String) var kick_action = ""
export(String) var left_action = ""
export(String) var right_action = ""
export(String) var up_action = ""
export(String) var guard_action = ""
export(String) var down_action = ""
export(String) var backstep_action = ""
export(int, -1, 1) var controller_player = -1
export(NodePath) var opponent_path


var velocity = Vector2.ZERO
var gravity = 3000.0
var move_speed = 300.0
var jump_speed = 1100.0
var kick_cooldown = 0.0
var backstep_cooldown = 0.0

onready var opponent = get_node(opponent_path)


# Called when the node enters the scene tree for the first time.
func _ready():
	print("READY!", strike_action)
	pass # Replace with function body.



func _physics_process(delta):
	velocity.y+=gravity*delta
	$StunStars.set_active(stun_time > 0.0 and health > 0 and controls_enabled)
	if health <= 0:
		if sprite.animation != "knockdown":
			end_round()
			sprite.play("knockdown")
		velocity.x = 0
		_move_body()
		return
	if(controls_enabled==false):
		velocity.x=0
		_move_body()
		return
	kick_cooldown = max(0.0, kick_cooldown - delta)
	backstep_cooldown = max(0.0, backstep_cooldown - delta)
	stun_time = max(0.0, stun_time - delta)
	_regen_guard(delta)
	_regen_stamina(delta)
	if reacting_to_hit:
		velocity.x = 0
		_move_body()
		if is_on_floor():
			jumping = false
		return
	if stun_time > 0.0:
		velocity.x = 0
		_move_body()
		if is_on_floor():
			jumping = false
		if sprite.animation != "guard_break" and sprite.animation != "stun":
			sprite.play("stun")
		return
	if sprite.animation == "backstep_retreat":
		_move_backstep()
		return
	crouching = not attacking and is_on_floor() and _action_held(down_action, ControllerInput.CROUCH)
	if not attacking and not guard_broken and _action_held(guard_action, ControllerInput.GUARD):
		_hold_guard()
		return
	if guarding:
		_release_guard()
	if crouching:
		var crouch_direction = _move_direction()
		velocity.x = crouch_direction * CROUCH_SPEED
		_move_body()
		_face_opponent()
		var crouch_animation = "crouch_move" if crouch_direction else "crouch_idle"
		# Play the shuffle in reverse when backing away from the opponent.
		var backwards = crouch_direction != 0 and (crouch_direction < 0) != sprite.flip_h
		sprite.play(crouch_animation, backwards)
		return
	if not attacking:
		if backstep_cooldown == 0.0 and is_on_floor() and stamina >= BACKSTEP_STAMINA_COST and _action_pressed(backstep_action, ControllerInput.BACKSTEP):
			_set_stamina(stamina - BACKSTEP_STAMINA_COST)
			Audio.play_sfx("dodge")
			stamina_regen_wait = STAMINA_REGEN_DELAY
			sprite.flip_h = opponent.global_position.x < global_position.x
			sprite.play("backstep_retreat")
			_move_backstep()
			return
		if _action_pressed(strike_action, ControllerInput.PUNCH):
			_start_attack("straight_punch", $Hitbox/CollisionShape2D)
		elif kick_cooldown == 0.0 and is_on_floor() and _action_pressed(kick_action, ControllerInput.KICK):
			_start_attack("side_kick", $Hitbox/KickShape)
	if is_on_floor() and _action_pressed(up_action, ControllerInput.JUMP) and !attacking:
		jumping = true
		velocity.y=-jump_speed

	var direction = _move_direction()
	velocity.x=direction*move_speed
	_move_body()
	var grounded = is_on_floor()
	var landed = grounded and jumping
	if grounded:
		jumping = false
	if !attacking:
		if landed:
			sprite.play("landing")
		elif not grounded:
			if velocity.y<0:
				sprite.play("jump_ascent")
			else:
				sprite.play("fall_descent")
		elif sprite.animation != "landing" and not sprite.animation in GUARD_ANIMATIONS:
			if direction:
				sprite.play("step_walk")
			if direction == 0:
				sprite.play("idle")
		_face_opponent()
	var punch_is_active = attacking and sprite.animation == "straight_punch" and sprite.frame >= 3 and sprite.frame <= 5
	var kick_is_active = attacking and sprite.animation == "side_kick" and sprite.frame >= 3 and sprite.frame <= 4
	$Hitbox/CollisionShape2D.set_deferred("disabled", not punch_is_active)
	$Hitbox/KickShape.set_deferred("disabled", not kick_is_active)

func _action_pressed(keyboard_action: String, controller_action: int) -> bool:
	return Input.is_action_just_pressed(keyboard_action) or ControllerInput.just_pressed(controller_player, controller_action)

func _action_held(keyboard_action: String, controller_action: int) -> bool:
	return Input.is_action_pressed(keyboard_action) or ControllerInput.held(controller_player, controller_action)

func _move_direction() -> float:
	var direction = Input.get_action_strength(right_action) - Input.get_action_strength(left_action)
	if direction == 0:
		direction = ControllerInput.horizontal(controller_player)
	return direction

func _face_opponent() -> void:
	sprite.flip_h = opponent.global_position.x < global_position.x

func _hold_guard() -> void:
	var animation = "standing_block"
	if not is_on_floor():
		animation = "air_guard"
	elif crouching:
		animation = "crouch_block"
	if not guarding or sprite.animation != animation:
		guarding = true
		_face_opponent()
		sprite.play(animation)
	# Freeze on the held guard drawing until the button is released.
	if sprite.frame >= GUARD_HOLD_FRAME:
		sprite.frame = GUARD_HOLD_FRAME
		sprite.stop()
	if is_on_floor():
		velocity.x = 0
	_move_body()
	if is_on_floor():
		jumping = false
	guard_regen_wait = GUARD_REGEN_DELAY
	_set_guard(guard_meter - GUARD_HOLD_DRAIN * get_physics_process_delta_time())
	if guard_meter <= 0.0:
		_break_guard()

func _release_guard() -> void:
	guarding = false
	if sprite.animation in GUARD_ANIMATIONS:
		sprite.frame = GUARD_RELEASE_FRAME
		sprite.play()

func _set_guard(value: float) -> void:
	var clamped = clamp(value, 0.0, GUARD_MAX)
	if clamped != guard_meter:
		guard_meter = clamped
		emit_signal("guard_changed", guard_meter)

func _set_stamina(value: float) -> void:
	var clamped = clamp(value, 0.0, STAMINA_MAX)
	if clamped != stamina:
		stamina = clamped
		emit_signal("stamina_changed", stamina)

func _regen_guard(delta: float) -> void:
	if guarding or stun_time > 0.0:
		return
	if guard_regen_wait > 0.0:
		guard_regen_wait = max(0.0, guard_regen_wait - delta)
		return
	_set_guard(guard_meter + GUARD_REGEN * delta)
	if guard_broken and guard_meter >= GUARD_RESTORE_LEVEL:
		guard_broken = false
		emit_signal("guard_broken_changed", false)

func _regen_stamina(delta: float) -> void:
	if stamina_regen_wait > 0.0:
		stamina_regen_wait = max(0.0, stamina_regen_wait - delta)
		return
	_set_stamina(stamina + STAMINA_REGEN * delta)

func _break_guard() -> void:
	_set_guard(0.0)
	guarding = false
	crouching = false
	guard_broken = true
	emit_signal("guard_broken_changed", true)
	guard_regen_wait = 0.0
	stun_time = GUARD_BREAK_STUN
	reacting_to_hit = false
	_cancel_attack()
	if sprite.animation == "backstep_retreat":
		backstep_cooldown = BACKSTEP_COOLDOWN
	_face_opponent()
	sprite.play("guard_break")
	sprite.frame = 0

func _move_body() -> void:
	if not is_instance_valid(opponent):
		velocity = move_and_slide(velocity, Vector2.UP)
		return

	var other_body: CollisionShape2D = opponent.body_collision
	var height_to_clear = body_collision.shape.extents.y + other_body.shape.extents.y
	var vertical_gap = body_collision.global_position.y - other_body.global_position.y
	# Allow the small overlap introduced by collision recovery in a stack.
	var stack_height = height_to_clear - 4.0 * get_safe_margin()

	if velocity.x != 0 and velocity.y >= 0 and vertical_gap >= stack_height:
		# Let the lower fighter move without the upper body blocking the slide.
		add_collision_exception_with(opponent)
		velocity = move_and_slide(velocity, Vector2.UP)
		remove_collision_exception_with(opponent)
	elif is_on_floor() and vertical_gap <= -stack_height:
		# Keep the upper fighter from inheriting the opponent's platform motion.
		var opponent_rid = opponent.get_rid()
		var state = Physics2DServer.BODY_STATE_LINEAR_VELOCITY
		var platform_velocity = Physics2DServer.body_get_state(opponent_rid, state)
		Physics2DServer.body_set_state(opponent_rid, state, Vector2.ZERO)
		velocity = move_and_slide(velocity, Vector2.UP)
		Physics2DServer.body_set_state(opponent_rid, state, platform_velocity)
	else:
		velocity = move_and_slide(velocity, Vector2.UP)

func _move_backstep() -> void:
	velocity.x = BACKSTEP_SPEED if sprite.flip_h else -BACKSTEP_SPEED
	_move_body()

func _start_attack(animation: String, hitbox_shape: CollisionShape2D) -> void:
	attacking = true
	hit_this_attack = false
	sprite.flip_h = opponent.global_position.x < global_position.x
	var offset = abs(hitbox_shape.position.x)
	hitbox_shape.position.x = -offset if sprite.flip_h else offset
	sprite.play(animation)


func _on_AnimatedSprite_animation_finished():
	if sprite.animation == "backstep_retreat":
		backstep_cooldown = BACKSTEP_COOLDOWN
	if sprite.animation == "landing" or sprite.animation == "backstep_retreat":
		sprite.play("idle")
		return
	if sprite.animation in GUARD_ANIMATIONS:
		if not guarding:
			sprite.play("idle")
		return
	if sprite.animation == "guard_break":
		sprite.play("stun" if stun_time > 0.0 else "idle")
		return
	if reacting_to_hit:
		reacting_to_hit = false
		sprite.play("idle")
		return
	if sprite.animation == "side_kick":
		kick_cooldown = KICK_COOLDOWN
	if sprite.animation == "straight_punch" or sprite.animation == "side_kick":
		attacking=false
		sprite.play("idle")


func _on_Hitbox_area_entered(area):
	if not controls_enabled or not attacking or area != opponent.get_node("Hurtbox") or hit_this_attack:
		return
	hit_this_attack = true
	if sprite.animation == "side_kick":
		emit_signal("attack_landed", opponent, KICK_DAMAGE, "kick")
	else:
		emit_signal("attack_landed", opponent, PUNCH_DAMAGE, "punch")

func end_round() -> void:
	controls_enabled = false
	_cancel_attack()
	if health == 0:
		reacting_to_hit = false

func _cancel_attack() -> void:
	attacking = false
	$Hitbox/CollisionShape2D.set_deferred("disabled", true)
	$Hitbox/KickShape.set_deferred("disabled", true)

func _contact_point(attack_type: String) -> Vector2:
	var side = sign(opponent.global_position.x - global_position.x)
	if side == 0:
		side = -1 if sprite.flip_h else 1
	var height = -150.0 if attack_type == "punch" else -112.0
	if crouching:
		height += 40.0
	return global_position + Vector2(side * 26.0, height)

func take_damage(amount: int, attack_type: String = "punch") -> void:
	var point = _contact_point(attack_type)
	if attack_type == "kick" and jumping:
		emit_signal("impact", "evade", point)
		return
	if guarding:
		# Kicks are guard breaks; blocked punches wear the guard down.
		if attack_type == "kick":
			_break_guard()
			emit_signal("impact", "guard_break", point)
		else:
			_set_guard(guard_meter - GUARD_PUNCH_DRAIN)
			guard_regen_wait = GUARD_REGEN_DELAY
			if guard_meter <= 0.0:
				_break_guard()
				emit_signal("impact", "guard_break", point)
			else:
				emit_signal("impact", "block", point)
		return
	if attack_type == "punch" and crouching:
		emit_signal("impact", "evade", point)
		return
	emit_signal("impact", "hit", point)
	var previous_health = health
	health = max(0, health - amount)
	if health != previous_health:
		emit_signal("health_changed", health)
		print(name, " health: ", health)
		if health == 0:
			emit_signal("knocked_out", name)
			print(name, " was knocked out")
		else:
			_start_hit_reaction(attack_type)

func _start_hit_reaction(attack_type: String) -> void:
	if sprite.animation == "backstep_retreat":
		backstep_cooldown = BACKSTEP_COOLDOWN
	if attacking and sprite.animation == "side_kick":
		kick_cooldown = KICK_COOLDOWN
	_cancel_attack()
	guarding = false
	crouching = false
	reacting_to_hit = true
	sprite.play("light_hit_mid" if attack_type == "kick" else "light_hit_high")
	sprite.frame = 0
