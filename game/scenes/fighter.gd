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

# The one air attack: a kick diving down to the left or right, once per jump.
const DIVE_MIN_AIR_TIME = 0.2       # no dive this soon after leaving the ground
const DIVE_DAMAGE = 12
const DIVE_VELOCITY = Vector2(340, 460)
const DIVE_BOX_CENTRE = Vector2(70, -15)  # facing right
const DIVE_BOX_EXTENTS = Vector2(58, 55)
const DIVE_MISS_RECOVERY = 0.4      # how long a missed landing leaves you open
const DIVE_HIT_RECOVERY = 0.08
const AIR_GUARD_DAMAGE = 35.0       # guard drain for a blocked dive kick or uppercut

# Uppercut: up + punch. A standing punch driven upward that catches jumpers.
const UPPERCUT_DAMAGE = 16
const UPPERCUT_HIT_START = 0.07
const UPPERCUT_TIME = 0.3           # the fist stays dangerous until then
const UPPERCUT_BOX_CENTRE = Vector2(90, -155)  # facing right
const UPPERCUT_BOX_EXTENTS = Vector2(60, 95)
const UPPERCUT_MISS_RECOVERY = 0.4
const UPPERCUT_HIT_RECOVERY = 0.1
# A jump waits this long, so up + punch never leaves the ground.
const UPPERCUT_INPUT_WINDOW = 0.08

const CROUCH_SPEED = 90.0  # matches the crouch_move clip's 12 px per cycle at 2x
const BACKSTEP_SPEED = 450.0
const BACKSTEP_COOLDOWN = 0.3
const GUARD_HOLD_FRAME = 2
const GUARD_RELEASE_FRAME = 3
const GUARD_ANIMATIONS = ["standing_block", "crouch_block", "air_guard"]

# Guard meter: drains while held and when an attack is blocked. A ground kick,
# or a blocked hit that empties the meter, breaks the guard and stuns.
const GUARD_MAX = 100.0
const GUARD_HOLD_DRAIN = 20.0       # per second while guarding (5 s from full)
const GUARD_PUNCH_DRAIN = 25.0      # per blocked punch
const GUARD_REGEN = 12.0            # per second while not guarding
const GUARD_REGEN_DELAY = 0.6       # seconds after guarding before regen starts
const GUARD_BREAK_STUN = 1.2        # seconds the fighter cannot act
const GUARD_RESTORE_LEVEL = 30.0    # a broken guard is usable again from here

# Hit recovery, modelled on Street Fighter: a fixed hitstun per attack, pushback
# so strings drift out of range, scaled combo damage, and a knockdown that ends
# the combo with an invulnerable get-up.
const HITSTUN = {"punch": 0.27, "kick": 0.33, "dive_kick": 0.33}
const PUSHBACK = {"punch": 420.0, "kick": 620.0, "dive_kick": 420.0, "uppercut": 500.0}
const BLOCK_PUSHBACK = 330.0
const PUSHBACK_DECAY = 0.85         # per tick
const COMBO_SCALING = [1.0, 0.8, 0.6]
const COMBO_LIMIT = 3               # this hit knocks down
const COMBO_DROP_TIME = 0.45        # a hit this soon after hitstun continues the combo
const HIT_PROTECTION = 0.1          # invulnerable just after hitstun ends
const DOWN_TIME = 0.8               # falling and lying
const GETUP_TIME = 0.2
const WAKEUP_PROTECTION = 0.2       # invulnerable just after standing up
const INPUT_BUFFER = 0.15           # a press this early still comes out
const BUFFERED = [ControllerInput.PUNCH, ControllerInput.KICK, ControllerInput.BACKSTEP, ControllerInput.JUMP]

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
var diving = false
var dive_used = false
var uppercutting = false
var air_time = 0.0
var uppercut_time = 0.0
var jump_wait = 0.0
var hitstun_time = 0.0
var down_time = 0.0
var getup_time = 0.0
var protection_time = 0.0
var combo_hits = 0
var combo_time = 0.0
var knock = 0.0
var buffer = {}
var land_recovery = 0.0
var air_shape: CollisionShape2D
var freeze_left = 0
var flash_left = 0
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
	# Each fighter needs its own material so only the one hit flashes.
	sprite.material = sprite.material.duplicate()
	air_shape = CollisionShape2D.new()
	air_shape.shape = RectangleShape2D.new()
	air_shape.shape.extents = DIVE_BOX_EXTENTS
	air_shape.disabled = true
	$Hitbox.add_child(air_shape)
	print("READY!", strike_action)
	pass # Replace with function body.



# Brief freeze on the contact drawing, with a flash for the fighter who was hit.
func impact_react(freeze_ticks: int, flash_ticks: int) -> void:
	freeze_left = freeze_ticks
	flash_left = flash_ticks
	sprite.speed_scale = 0.0 if freeze_ticks > 0 else 1.0

func _update_impact_react() -> void:
	if freeze_left > 0:
		freeze_left -= 1
		if freeze_left == 0:
			sprite.speed_scale = 1.0
	sprite.material.set_shader_param("flash", 0.85 if flash_left > 0 else 0.0)
	flash_left = int(max(0, flash_left - 1))

func _physics_process(delta):
	_update_impact_react()
	_read_buffer(delta)
	# Hitstop: both fighters hold completely still, timers included.
	if freeze_left > 0:
		return
	_update_protection(delta)
	velocity.y+=gravity*delta
	air_time = 0.0 if is_on_floor() else air_time + delta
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
	if down_time > 0.0 or getup_time > 0.0:
		_update_knockdown(delta)
		return
	if reacting_to_hit:
		velocity.x = 0
		_move_body()
		if is_on_floor():
			jumping = false
		hitstun_time = max(0.0, hitstun_time - delta)
		if hitstun_time > 0.0:
			return
		reacting_to_hit = false
		protection_time = HIT_PROTECTION
		sprite.play("idle")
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
	if diving:
		_update_dive_kick()
		return
	if uppercutting:
		_update_uppercut(delta)
		return
	if land_recovery > 0.0:
		land_recovery = max(0.0, land_recovery - delta)
		velocity.x = 0
		_move_body()
		if land_recovery == 0.0:
			sprite.play("idle")
		return
	if is_on_floor():
		dive_used = false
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
	if _uppercut_input():
		_start_uppercut()
		_update_uppercut(delta)
		return
	if not is_on_floor() and air_time < DIVE_MIN_AIR_TIME:
		buffer.erase(ControllerInput.KICK)
	if not attacking and not is_on_floor():
		if not dive_used and air_time >= DIVE_MIN_AIR_TIME and _action_pressed(kick_action, ControllerInput.KICK):
			_start_dive_kick()
			_update_dive_kick()
			return
	elif not attacking:
		if backstep_cooldown == 0.0 and is_on_floor() and stamina >= BACKSTEP_STAMINA_COST and _action_pressed(backstep_action, ControllerInput.BACKSTEP):
			_set_stamina(stamina - BACKSTEP_STAMINA_COST)
			Audio.play_sfx("dodge")
			stamina_regen_wait = STAMINA_REGEN_DELAY
			sprite.flip_h = opponent.global_position.x < global_position.x
			sprite.play("backstep_retreat")
			buffer.clear()
			_move_backstep()
			return
		if _action_pressed(strike_action, ControllerInput.PUNCH):
			_start_attack("straight_punch", $Hitbox/CollisionShape2D)
		elif kick_cooldown == 0.0 and is_on_floor() and _action_pressed(kick_action, ControllerInput.KICK):
			_start_attack("side_kick", $Hitbox/KickShape)
	if jump_wait > 0.0:
		jump_wait = max(0.0, jump_wait - delta)
		if jump_wait == 0.0 and is_on_floor() and not attacking:
			jumping = true
			velocity.y=-jump_speed
	elif is_on_floor() and _action_pressed(up_action, ControllerInput.JUMP) and !attacking:
		jump_wait = UPPERCUT_INPUT_WINDOW
		buffer.erase(ControllerInput.JUMP)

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

func _action_pressed(_keyboard_action: String, controller_action: int) -> bool:
	return buffer.get(controller_action, 0.0) > 0.0

# Remember presses briefly, so one made during hitstop, hitstun or the end of a
# move comes out on the first free frame instead of being lost.
func _read_buffer(delta: float) -> void:
	var keys = [strike_action, kick_action, backstep_action, up_action]
	for index in range(BUFFERED.size()):
		var action = BUFFERED[index]
		if Input.is_action_just_pressed(keys[index]) or ControllerInput.just_pressed(controller_player, action):
			buffer[action] = INPUT_BUFFER
		elif freeze_left == 0 and buffer.has(action):
			buffer[action] -= delta
			if buffer[action] <= 0.0:
				buffer.erase(action)

func _update_protection(delta: float) -> void:
	protection_time = max(0.0, protection_time - delta)
	combo_time = max(0.0, combo_time - delta)
	if combo_time == 0.0:
		combo_hits = 0
	var safe = health > 0 and (protection_time > 0.0 or down_time > 0.0 or getup_time > 0.0)
	# Blink while attacks pass through.
	sprite.self_modulate.a = 0.45 if safe and Engine.get_physics_frames() % 8 < 4 else 1.0

func is_invulnerable() -> bool:
	return protection_time > 0.0 or down_time > 0.0 or getup_time > 0.0

func _knock_down() -> void:
	_cancel_attack()
	guarding = false
	crouching = false
	reacting_to_hit = false
	hitstun_time = 0.0
	stun_time = 0.0
	combo_hits = 0
	combo_time = 0.0
	down_time = DOWN_TIME
	sprite.play("knockdown")
	sprite.frame = 0

func _update_knockdown(delta: float) -> void:
	velocity.x = 0
	_move_body()
	if is_on_floor():
		jumping = false
	if down_time > 0.0:
		down_time = max(0.0, down_time - delta)
		if down_time == 0.0:
			getup_time = GETUP_TIME
			sprite.play("crouch_idle")
		return
	getup_time = max(0.0, getup_time - delta)
	if getup_time == 0.0:
		protection_time = WAKEUP_PROTECTION
		sprite.play("idle")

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
	jump_wait = 0.0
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
		_exhaust_guard()

# Holding until the meter is empty only drops the guard: no stun. It stays
# unusable until it has refilled, like a broken guard.
func _exhaust_guard() -> void:
	guard_broken = true
	emit_signal("guard_broken_changed", true)
	guard_regen_wait = GUARD_REGEN_DELAY
	_release_guard()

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
	hitstun_time = 0.0
	_cancel_attack()
	if sprite.animation == "backstep_retreat":
		backstep_cooldown = BACKSTEP_COOLDOWN
	_face_opponent()
	sprite.play("guard_break")
	sprite.frame = 0

func _move_body() -> void:
	var pushed = knock
	velocity.x += pushed
	knock = knock * PUSHBACK_DECAY if abs(knock) > 10.0 else 0.0
	_slide_body()
	# Pinned against a wall: the attacker slides away instead.
	if pushed != 0.0 and is_on_wall() and is_instance_valid(opponent):
		opponent.knock = -pushed
		knock = 0.0

func _slide_body() -> void:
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
	buffer.clear()
	attacking = true
	hit_this_attack = false
	sprite.flip_h = opponent.global_position.x < global_position.x
	var offset = abs(hitbox_shape.position.x)
	hitbox_shape.position.x = -offset if sprite.flip_h else offset
	sprite.play(animation)


# Up and punch together, from the ground. A punch that has only just begun can
# still turn into an uppercut.
func _uppercut_input() -> bool:
	if not is_on_floor():
		return false
	if attacking:
		var early_punch = sprite.animation == "straight_punch" and sprite.frame < 3
		return early_punch and _action_pressed(up_action, ControllerInput.JUMP)
	var up = jump_wait > 0.0 or _action_held(up_action, ControllerInput.JUMP)
	return up and _action_pressed(strike_action, ControllerInput.PUNCH)

func _start_uppercut() -> void:
	buffer.clear()
	_cancel_attack()
	uppercutting = true
	attacking = true
	hit_this_attack = false
	uppercut_time = 0.0
	_face_opponent()
	var centre = UPPERCUT_BOX_CENTRE
	air_shape.shape.extents = UPPERCUT_BOX_EXTENTS
	air_shape.position = Vector2(-centre.x if sprite.flip_h else centre.x, centre.y)
	sprite.play("uppercut")
	sprite.frame = 0

func _update_uppercut(delta: float) -> void:
	velocity.x = 0
	_move_body()
	uppercut_time += delta
	if uppercut_time >= UPPERCUT_TIME:
		_land_special(UPPERCUT_HIT_RECOVERY if hit_this_attack else UPPERCUT_MISS_RECOVERY)
		return
	air_shape.set_deferred("disabled", uppercut_time < UPPERCUT_HIT_START)

func _start_dive_kick() -> void:
	buffer.clear()
	diving = true
	dive_used = true
	attacking = true
	hit_this_attack = false
	# Dive toward whichever side the stick is held; otherwise at the opponent.
	var direction = _move_direction()
	if direction == 0:
		_face_opponent()
	else:
		sprite.flip_h = direction < 0
	var centre = DIVE_BOX_CENTRE
	air_shape.shape.extents = DIVE_BOX_EXTENTS
	air_shape.position = Vector2(-centre.x if sprite.flip_h else centre.x, centre.y)
	sprite.play("dive_kick")
	sprite.frame = 0

func _update_dive_kick() -> void:
	velocity = Vector2(-DIVE_VELOCITY.x if sprite.flip_h else DIVE_VELOCITY.x, DIVE_VELOCITY.y)
	_move_body()
	if is_on_floor():
		_land_special(DIVE_HIT_RECOVERY if hit_this_attack else DIVE_MISS_RECOVERY)
		sprite.play("landing")
		return
	air_shape.set_deferred("disabled", false)

func _land_special(recovery: float) -> void:
	_cancel_attack()
	jumping = false
	velocity.x = 0
	land_recovery = recovery

func _on_AnimatedSprite_animation_finished():
	# Dive and uppercut hold their last drawing until touchdown, and the landing
	# pose holds for the whole recovery.
	if diving or uppercutting or land_recovery > 0.0:
		return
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
	# Hit reactions and knockdowns end on their own timers.
	if reacting_to_hit or down_time > 0.0 or getup_time > 0.0:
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
	if diving:
		emit_signal("attack_landed", opponent, DIVE_DAMAGE, "dive_kick")
	elif uppercutting:
		emit_signal("attack_landed", opponent, UPPERCUT_DAMAGE, "uppercut")
	elif sprite.animation == "side_kick":
		emit_signal("attack_landed", opponent, KICK_DAMAGE, "kick")
	else:
		emit_signal("attack_landed", opponent, PUNCH_DAMAGE, "punch")

func end_round() -> void:
	controls_enabled = false
	_cancel_attack()
	knock = 0.0
	down_time = 0.0
	getup_time = 0.0
	protection_time = 0.0
	sprite.self_modulate.a = 1.0
	if health == 0:
		reacting_to_hit = false

func _cancel_attack() -> void:
	attacking = false
	diving = false
	uppercutting = false
	jump_wait = 0.0
	land_recovery = 0.0
	if air_shape:
		air_shape.set_deferred("disabled", true)
	$Hitbox/CollisionShape2D.set_deferred("disabled", true)
	$Hitbox/KickShape.set_deferred("disabled", true)

func _contact_point(attack_type: String) -> Vector2:
	var side = sign(opponent.global_position.x - global_position.x)
	if side == 0:
		side = -1 if sprite.flip_h else 1
	var height = -112.0 if attack_type == "kick" else -150.0
	if crouching:
		height += 40.0
	return global_position + Vector2(side * 26.0, height)

func take_damage(amount: int, attack_type: String = "punch") -> void:
	if is_invulnerable():
		return
	var point = _contact_point(attack_type)
	if attack_type == "kick" and jumping:
		emit_signal("impact", "evade", point)
		return
	# The dive kick comes from above: a crouching guard does not stop it.
	var from_air = attack_type == "dive_kick"
	var away = sign(global_position.x - opponent.global_position.x)
	if away == 0:
		away = 1.0 if sprite.flip_h else -1.0
	if guarding and not (from_air and crouching):
		# Ground kicks are guard breaks; other blocked attacks wear the guard down.
		if attack_type == "kick":
			_break_guard()
			emit_signal("impact", "guard_break", point)
		else:
			var heavy = from_air or attack_type == "uppercut"
			var drain = AIR_GUARD_DAMAGE if heavy else GUARD_PUNCH_DRAIN
			_set_guard(guard_meter - drain)
			guard_regen_wait = GUARD_REGEN_DELAY
			if guard_meter <= 0.0:
				_break_guard()
				emit_signal("impact", "guard_break", point)
			else:
				knock = away * BLOCK_PUSHBACK
				emit_signal("impact", "block", point)
		return
	if attack_type == "punch" and crouching:
		emit_signal("impact", "evade", point)
		return
	emit_signal("impact", "hit", point)
	var previous_health = health
	combo_hits = int(min(combo_hits + 1, COMBO_LIMIT))
	health = int(max(0, health - round(amount * COMBO_SCALING[combo_hits - 1])))
	if health != previous_health:
		emit_signal("health_changed", health)
		print(name, " health: ", health)
		if health == 0:
			emit_signal("knocked_out", name)
			print(name, " was knocked out")
		else:
			knock = away * PUSHBACK[attack_type]
			if attack_type == "uppercut" or combo_hits >= COMBO_LIMIT:
				_knock_down()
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
	hitstun_time = HITSTUN[attack_type]
	combo_time = hitstun_time + COMBO_DROP_TIME
	sprite.play("light_hit_mid" if attack_type == "kick" else "light_hit_high")
	sprite.frame = 0
