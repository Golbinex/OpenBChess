class_name Piece extends Node2D

signal moved_to_position
signal moved_to_battle_position

var side: String # The Black or the white "B" or "W"
# The key code used in notation (PRNBQK)
# Pawn Rook kNight Bishop Queen King
var key: String
# Initial horizontal position on the board used for determining rook sprite
var left_side: bool = false
var board_position: Vector2i = Vector2i(0, 0) # position in grid
var new_board_position: Vector2i = Vector2i(0, 0) # position to move to in grid coors
var target_position: Vector2 # Position to move to in pixel coors
var moving: bool = false # Whether the piece is moving right now
var attacking: bool = false # Whether the piece is attacking another piece
var attacked: bool = false # Whether the piece is attacked by another piece
var tagged: bool = false # Used to indicate if castling is enabled for Rook or King
var possible_moves: PackedVector2Array
var promoted: bool = false
var value: int = 0
# Clockwise integer value to save current orientation for turning logic
var orientation: int

# Used for rook burrowing animation and knight leaping animation
var particle_effect: CPUParticles2D

const ORIENTATION_VALUES: Dictionary[int, String] = {
	0: "Up",
	1: "UpRight",
	2: "Right",
	3: "DownRight",
	4: "Down",
	5: "DownLeft",
	6: "Left",
	7: "UpLeft"
}

const ORIENTATION_OFFSETS: Dictionary[Vector2i, int] = {
	Vector2i(0, -1): 0,
	Vector2i(1, -1): 1,
	Vector2i(1, 0): 2,
	Vector2i(1, 1): 3,
	Vector2i(0, 1): 4,
	Vector2i(-1, 1): 5,
	Vector2i(-1, 0): 6,
	Vector2i(-1, -1): 7
}

const PIECE_NAMES: Dictionary[String, String] = {
	"K": "king",
	"P": "pawn",
	"N": "knight",
	"B": "bishop",
	"R": "rook",
	"Q": "queen"
}

const PIECE_VALUES: Dictionary[String, int] = {
	"K": 0,
	"P": 1,
	"N": 3,
	"B": 3,
	"R": 5,
	"Q": 9
}

# Animation speed for every piece
# X: Moving + other animation FPS
# Y: Turning animation FPS
const PIECE_FPS: Dictionary[String, Vector2] = {
	"B": Vector2(8, 8),
	"K": Vector2(8, 10),
	"N": Vector2(15, 10),
	"P": Vector2(15, 15),
	"Q": Vector2(8, 12),
	"R": Vector2(10, 15)
}

# Animations that leave a corpse behind from killed piece
const ANIMATIONS_WITH_CORPSE: Dictionary[String, Array] = {
	"B": [ "knight", "pawn", "queen", "rook" ],
	"K": [ "bishop", "knight", "pawn", "queen" ],
	"N": [ "bishop", "king", "knight", "pawn", "rook" ],
	"P": [ "knight", "pawn", "rook" ],
	"Q": [ "bishop", "king", "knight", "rook" ],
	"R": [ "bishop", "king", "knight", "pawn", "rook" ]
}

# Since distance between corners can vary on the isometric board,
# make the defending piece go to the top right corner just like attacking piece
# adjusted by this offset
# [attacking_piece, defending_piece]
const DEFENSE_OFFSET: Dictionary[String, Dictionary] = {
	"B": { # done
		"B": Vector2(-62, 38),
		"K": Vector2(-62, 37),
		"N": Vector2(-62, 34),
		"P": Vector2(-64, 36),
		"Q": Vector2(-62, 42),
		"R": Vector2(-63, 38)
	},
	"K": { # done
		"B": Vector2(-64, 42),
		"N": Vector2(-66, 36),
		"P": Vector2(-68, 46),
		"Q": Vector2(-63, 44),
		"R": Vector2(-64, 40)
	},
	"N": { # done
		"B": Vector2(-64, 50),
		"K": Vector2(-64, 46),
		"N": Vector2(-64, 44),
		"P": Vector2(-66, 45),
		"Q": Vector2(-64, 52),
		"R": Vector2(-65, 46)
	},
	"P": { # done
		"B": Vector2(-58, 42),
		"K": Vector2(-66, 38),
		"N": Vector2(-63, 36),
		"P": Vector2(-62, 38),
		"Q": Vector2(-63, 44),
		"R": Vector2(-64, 40)
	},
	"Q": {
		"B": Vector2(-63, 38),
		"K": Vector2(-64, 36),
		"N": Vector2(-63, 32),
		"P": Vector2(-64, 35),
		"Q": Vector2(-63, 40),
		"R": Vector2(-64, 36)
	},
	"R": {
		"B": Vector2(-70, 31),
		"K": Vector2(-70, 28),
		"N": Vector2(-70, 31),
		"P": Vector2(-71, 26),
		"Q": Vector2(-70, 31),
		"R": Vector2(-70, 28)
	}
}

const BURROW_DEPTH: float = 140.0   # must be >= sprite height so it fully disappears
const BURROW_TIME: float = 3.0
const SHAKE_AMOUNT: float = 3.0
const GROUND_OFFSET: float = 15.0    # feet Y relative to the Piece origin; tune by eye

const LEAP_HEIGHT: float = 60.0   # pixels at the top of the arc, tune by eye
const LEAP_TIME: float = 1.0
const STREAK_BODY_OFFSET: Vector2 = Vector2(0, -30)   # emit from the knight's body, tune by eye

const DEFAULT_ORIENTATION: Dictionary[String, int] = {
	"W": 0,
	"B": 4
}

func _ready() -> void:
	possible_moves.resize(64)

# Allow skipping the animation
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton \
	and event.button_index == MOUSE_BUTTON_LEFT \
	and event.pressed \
	and moving:
		$MainSprite.speed_scale = 100
		$BattleSprite.speed_scale = 100

func set_type(s: String, k: String):
	side = s
	key = k
	value = PIECE_VALUES[k]
	orientation = DEFAULT_ORIENTATION[s]
	#var p = Pieces.get_piece(k, s)
	#$AnimatedSprite2D.set_sprite_frames(p.get_sprite_frames())
	#$AnimatedSprite2D.set_offset(p.offset)
	var frames = $MainSprite.get_sprite_frames()
	for anim in frames.get_animation_names():
		if anim.begins_with("turn"):
			frames.set_animation_speed(anim, PIECE_FPS[key].y)
		elif !anim.begins_with("kill"):
			frames.set_animation_speed(anim, PIECE_FPS[key].x)
	if key == "R":
		if board_position.x == 0:
			left_side = true
		#$AnimatedSprite2D.material = p.material
	animation_idle()

func get_main_sprite():
	return $MainSprite

func get_battle_sprite():
	return $BattleSprite

func promote(p: Piece, k: String):
	promoted = true
	$PromoteParticles.emitting = true
	await moved_to_position
	$PromoteParticles.emitting = false
	$MainSprite.set_sprite_frames(p.get_main_sprite().get_sprite_frames())
	$MainSprite.set_sprite_frames(p.get_battle_sprite().get_sprite_frames())
	$MainSprite.offset = p.get_main_sprite().offset
	$BattleSprite.offset = p.get_battle_sprite().offset
	set_type(side, k.to_upper())
	if key == "R":
		play_animation("idle_RightRook")

#region Moving functions

func move(movement: Vector2i, offset: Vector2i, castling: bool = false):
	moving = true
	# Engine doesn't visually select pieces so play the ready animation first
	if key == "Q" or key == "R" and !$MainSprite.animation.contains("ready") and !castling:
		await animation_ready()
	var steps: int = maxi(abs(movement.x), abs(movement.y))
	# Walk to the center of the square before target square before moving into attack position
	if attacking:
		target_position = BoardGeometry.center(new_board_position.x - offset.x, new_board_position.y - offset.y)
		steps -= 1
	else:
		target_position = BoardGeometry.center(new_board_position.x, new_board_position.y)
	if castling and key == "R":
		await animation_burrow(target_position)
	else:
		await animation_turn(ORIENTATION_OFFSETS[offset])
		await animation_walk(steps)
		if attacking:
			target_position = BoardGeometry.corners(new_board_position.x, new_board_position.y)[1]
			var attack_steps: int = 1
			var corner_offset: Vector2i
			@warning_ignore("narrowing_conversion")
			corner_offset.x = signi(target_position.x - position.x)
			@warning_ignore("narrowing_conversion")
			corner_offset.y = signi(target_position.y - position.y)
			# Rook doesn't have diagonal walking animation
			if key != "R":
				await animation_turn(ORIENTATION_OFFSETS[corner_offset])
			# Make two steps if the piece is coming from left or bottom side
			if corner_offset.x == 1 or corner_offset.y == 1:
				attack_steps = 2
			await animation_walk(attack_steps)
			# Rook only has Down_DownLeft turning animation so face down first
			if key == "R":
				await animation_turn(4)
			moving = false
			moved_to_battle_position.emit()
			await animation_turn(5)
	
	if !attacking:
		await idle(castling)

func idle(castling: bool = false):
	var target_orientation: int
	# Rook has neutral-facing idle animation so pick the optimal turning route
	if key == "R":
		var turns_to_up: int = mini(orientation, 8 - orientation)
		if turns_to_up < 2:
			target_orientation = 0
		elif turns_to_up > 2:
			target_orientation = 4
		else:
			target_orientation = DEFAULT_ORIENTATION[side]
	else:
		target_orientation = DEFAULT_ORIENTATION[side]
	await animation_turn(target_orientation)
	if !castling:
		await animation_ready(false)
	await animation_idle()
	board_position = new_board_position
	moving = false
	$MainSprite.speed_scale = 1
	$BattleSprite.speed_scale = 1
	moved_to_position.emit()

func move_knight(movement: Vector2i, offset: Vector2i, alternative_path: bool, occupied_squares: Array):
	moving = true
	var axes: Array = [1, 0] if alternative_path else [0, 1]

	# one entry per single-square step, in walking order
	var squares: Array[Vector2i] = []
	var directions: Array[Vector2i] = []
	var current: Vector2i = board_position
	for axis in axes:
		var direction: Vector2i
		direction[axis] = offset[axis]
		for _n in absi(movement[axis]):
			current += direction
			squares.append(current)
			directions.append(direction)

	var last: int = squares.size() - 1
	var facing: Vector2i
	var i: int = 0
	while i <= last:
		# find where a leap would land, if this step leaps
		var leaping: bool = i < last and occupied_squares[i]
		var j: int = i
		if leaping:
			j = i + 1
			while j < last and occupied_squares[j]:
				j += 1

		# decide which way to face before moving
		var wanted: Vector2i = directions[i]
		if leaping:
			var from_square: Vector2i = squares[i - 1] if i > 0 else board_position
			wanted = leap_facing(squares[j] - from_square, movement, offset)
		if wanted != facing:
			facing = wanted
			await animation_turn(ORIENTATION_OFFSETS[facing])

		if leaping:
			if attacking and j == last:
				await animation_leap(BoardGeometry.corners(squares[j].x, squares[j].y)[1])
			else:
				await animation_leap(BoardGeometry.center(squares[j].x, squares[j].y))
			i = j + 1
		else:
			if attacking and i == last:
				target_position = BoardGeometry.corners(squares[i].x, squares[i].y)[1]
			else:
				target_position = BoardGeometry.center(squares[i].x, squares[i].y)
			await animation_walk(1)
			i += 1

	if attacking:
		moving = false
		moved_to_battle_position.emit()
		await animation_turn(4)
	else:
		await idle()

func move_defense(attacking_piece: Piece, two_steps: bool = false):
	moving = true
	attacked = true
	await animation_ready()
	# move to the left side first, then down
	if two_steps:
		# Bishop moves only diagonally
		if key == "B":
			await animation_turn(7)
			var corner_1: Vector2 = BoardGeometry.corners(board_position.x, board_position.y)[1]
			corner_1.x += DEFENSE_OFFSET[attacking_piece.key][key].x
			target_position = (corner_1 \
			+ BoardGeometry.center(board_position.x, board_position.y)) / 2
			await animation_walk(1)
			await animation_turn(5)
		else:
			await animation_turn(6)
			var corner_1: Vector2 = BoardGeometry.corners(board_position.x, board_position.y)[1]
			corner_1.x += DEFENSE_OFFSET[attacking_piece.key][key].x
			var corner_2: Vector2 = BoardGeometry.corners(board_position.x, board_position.y)[1] \
									+ DEFENSE_OFFSET[attacking_piece.key][key]
			target_position = (corner_1 + corner_2) / 2
			#target_position.x += DEFENSE_OFFSET[attacking_key][key].x
			await animation_walk(1)
			await animation_turn(4)
		if attacking_piece.moving:
			await attacking_piece.moved_to_battle_position
	else:
		await animation_turn(4 if key == "N" or key == "R" else 5)
	target_position = BoardGeometry.corners(board_position.x, board_position.y)[1]
	target_position += DEFENSE_OFFSET[attacking_piece.key][key]
	await animation_walk(1)
	await animation_turn(0 if key == "N" or key == "R" else 1)
	moving = false
	moved_to_battle_position.emit()

func attack(target_key: String):
	$MainSprite.visible = false
	$BattleSprite.visible = true
	var corpse_left: bool = await play_animation("kill_" + PIECE_NAMES[target_key], false, $BattleSprite)
	$MainSprite.visible = true
	if corpse_left:
		var corpse: AnimatedSprite2D = $BattleSprite.duplicate()
		get_parent().add_child(corpse)
		corpse.global_transform = $BattleSprite.global_transform
		corpse.offset = $BattleSprite.offset
		corpse.animation = $BattleSprite.animation
		corpse.frame = $BattleSprite.frame
		corpse.add_to_group("corpse")
	$BattleSprite.visible = false # FIXME
	target_position = BoardGeometry.center(new_board_position.x, new_board_position.y)
	if key == "R":
		# Rook moves to the center during these kill animations
		if [ "B", "K", "Q" ].has(target_key):
			position = target_position
			await animation_turn(4)
		# Turn down before walking
		else:
			await animation_turn(4)
			await animation_walk(1)
	else:
		await animation_walk(1)
	await idle()

func leap_facing(delta: Vector2i, movement: Vector2i, offset: Vector2i) -> Vector2i:
	var axis: int
	if absi(delta.x) != absi(delta.y):
		axis = 0 if absi(delta.x) > absi(delta.y) else 1       # face the dominant direction of the jump
	else:
		axis = 0 if absi(movement.x) > absi(movement.y) else 1  # diagonal hop: face the knight's long axis
	var direction: Vector2i = Vector2i.ZERO
	direction[axis] = offset[axis]
	return direction

#endregion

#region Animations

# returns true if corpse is left behind
func play_animation(animation: String, backwards: bool = false, sprite: AnimatedSprite2D = $MainSprite):
	var animation_found: bool = false
	# Animation is present
	if sprite.get_sprite_frames().get_animation_names().has(animation):
		sprite.set_animation(animation)
		if !backwards:
			sprite.play()
		else:
			sprite.play_backwards()
		animation_found = true
	# Animation not present but it's an animation with two directions, try to look for reverse direction
	elif animation.count("_") == 3:
		var animation_split = animation.split("_")
		animation = animation_split[0]+"_"+animation_split[2]+"_"+animation_split[1]
		if sprite.get_sprite_frames().get_animation_names().has(animation):
			sprite.set_animation(animation)
			sprite.play_backwards()
			animation_found = true
	# No animation found, use default as a placeholder
	if !animation_found:
		animation = "default"
		sprite.set_animation(animation)
		sprite.play()
	else:
		# Some kill animations have a corpse as a last frame
		# Stop the animation one frame before it's finished
		if animation.begins_with("kill") and ANIMATIONS_WITH_CORPSE[key].has(animation.trim_prefix("kill_")):
			var frame_count: int = $BattleSprite.get_sprite_frames().get_frame_count(animation)
			while sprite.frame != frame_count - 1:
				await sprite.frame_changed
			return true
			#sprite.pause()
		else:
			await sprite.animation_finished
			return false

func animation_idle():
	if key == "R":
		if left_side:
			play_animation("idle_LeftRook")
		else:
			play_animation("idle_RightRook")
	else:
		if side == "W":
			play_animation("idle_Up")
		else:
			play_animation("idle_Down")

func animation_turn(target_orientation: int):
	if orientation == target_orientation:
		return
	var direction: int
	var clockwise_distance: int = posmod(target_orientation - orientation, 8)
	var counterclockwise_distance: int = posmod(orientation - target_orientation, 8)
	if clockwise_distance < counterclockwise_distance:
		# move clockwise
		direction = 1
	elif clockwise_distance > counterclockwise_distance:
		# move counter-clockwise
		direction = -1
	else:
		# move randomly unless in battle
		if attacking or attacked:
			direction = -1
		else:
			direction = [-1, 1].pick_random()
	# Knight and Rook don't have diagonal turning animations
	if key == "N" or key == "R":
		direction *= 2
	while target_orientation != orientation:
		# Rook has DownLeft orientation for attacking position
		if target_orientation == 5 and key == "R" and orientation == 4 or \
		target_orientation == 4 and key == "R" and orientation == 5:
			direction /= 2
		var new_orientation: int = posmod(orientation + direction, 8)
		await play_animation("turn_"+ORIENTATION_VALUES[orientation]+"_"+ORIENTATION_VALUES[new_orientation])
		orientation = new_orientation

func animation_walk(steps: int):
	#var target_steps := maxi(abs(movement.x), abs(movement.y))
	if steps < 1:
		return
	
	var animation := "move_" + ORIENTATION_VALUES[orientation]
	var animation_length := get_animation_duration(animation) * steps
	
	# movement runs in parallel with the animation loop
	var tw := create_tween()
	tw.tween_property(self, "position", target_position, animation_length)
	
	var i = 0
	while i != steps:
		await play_animation("move_"+ORIENTATION_VALUES[orientation])
		i += 1
	
	if tw.is_running():
		tw.kill()
	
	position = target_position

func animation_ready(prepare: bool = true):
	# Only queen and rook have starting animation
	if key != "Q" and key != "R":
		return
	var append: String = ORIENTATION_VALUES[orientation]
	if key == "R":
		if left_side:
			append += "_LeftRook"
		else:
			append += "_RightRook"
	if prepare:
		await play_animation("ready_"+append)
	else:
		await play_animation("unready_"+append)

func animation_leap(destination: Vector2) -> void:
	var sprite: AnimatedSprite2D = $MainSprite
	var start: Vector2 = position
	var base: Vector2 = sprite.position
	
	await play_animation("leap_"+ORIENTATION_VALUES[orientation])

	z_index = 1   # draw above the pieces it flies over
	$AirParticles.emitting = true
	var tw: Tween = create_tween()
	tw.tween_method(func(t: float) -> void:
		position = start.lerp(destination, t)
		var shake: float = randf_range(-1.0, 1.0) * 0.9
		sprite.position = (base + Vector2(shake, -sin(t * PI) * LEAP_HEIGHT)).round()
		$AirParticles.position = sprite.position + STREAK_BODY_OFFSET   # follow the rising body
		if t >= 0.25 and $AirParticles.emitting:
			$AirParticles.emitting = false,                              # stop at the apex
		0.0, 1.0, LEAP_TIME)
	await tw.finished

	$AirParticles.emitting = false
	await play_animation("leap_"+ORIENTATION_VALUES[orientation], true)
	position = destination
	target_position = destination
	sprite.position = base
	z_index = 0

func animation_burrow(destination: Vector2) -> void:
	var sprite: AnimatedSprite2D = $MainSprite
	var mat: ShaderMaterial = sprite.material
	var base: Vector2 = sprite.position

	mat.set_shader_parameter("cut_y", global_position.y + GROUND_OFFSET)
	$DustParticles.emitting = true
	await burrow_tween(sprite, base, 0.0, 1.0)      # sink
	$DustParticles.emitting = false

	position = destination                           # hidden, so teleport
	mat.set_shader_parameter("cut_y", global_position.y + GROUND_OFFSET)
	$DustParticles.emitting = true
	await burrow_tween(sprite, base, 1.0, 0.0)      # surface
	$DustParticles.emitting = false

	sprite.position = base
	mat.set_shader_parameter("cut_y", 100000.0)

func burrow_tween(sprite: AnimatedSprite2D, base: Vector2, from: float, to: float) -> void:
	var tw: Tween = create_tween()
	tw.tween_method(func(p: float) -> void:
		var shake: float = randf_range(-1.0, 1.0) * SHAKE_AMOUNT
		sprite.position = (base + Vector2(shake, BURROW_DEPTH * p)).round(),
		from, to, BURROW_TIME)
	await tw.finished

func animation_checkmate():
	await animation_turn(6)
	await animation_turn(3)
	await animation_turn(1)
	# animation from knight kill_king animation
	var tw: Tween = create_tween()
	tw.tween_property($MainSprite, "rotation", deg_to_rad(90.0), 1.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished

func get_animation_duration(anim: StringName) -> float:
	var frames = $MainSprite.get_sprite_frames()
	var total := 0.0
	for i in frames.get_frame_count(anim):
		total += frames.get_frame_duration(anim, i)  # relative frame length, usually 1.0
	return total / frames.get_animation_speed(anim) / $MainSprite.speed_scale

#endregion
