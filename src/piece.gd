class_name Piece extends Node2D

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
var tagged: bool = false # Used to indicate if castling is enabled for Rook or King
var possible_moves: PackedVector2Array
var promoted: bool = false
var value: int = 0
# Clockwise integer value to save current orientation for turning logic
var orientation: int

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
	"K": Vector2(8, 10),
	"P": Vector2(15, 15),
	"N": Vector2(15, 15),
	"B": Vector2(8, 8),
	"R": Vector2(15, 15),
	"Q": Vector2(8, 10)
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
		$AnimatedSprite2D.speed_scale = 100

func set_type(s: String, k: String):
	side = s
	key = k
	value = PIECE_VALUES[k]
	orientation = DEFAULT_ORIENTATION[s]
	var p = Pieces.get_piece(k, s)
	$AnimatedSprite2D.set_sprite_frames(p.get_sprite_frames())
	$AnimatedSprite2D.set_offset(p.offset)
	var frames = $AnimatedSprite2D.get_sprite_frames()
	for anim in frames.get_animation_names():
		if anim.begins_with("turn"):
			frames.set_animation_speed(anim, PIECE_FPS[key].y)
		else:
			frames.set_animation_speed(anim, PIECE_FPS[key].x)
	if key == "R":
		if board_position.x == 0:
			left_side = true
		$AnimatedSprite2D.material = p.material
	animation_idle()

func get_sprite():
	return $AnimatedSprite2D

#region Moving functions

func move(movement: Vector2i, offset: Vector2i, castling: bool = false):
	moving = true
	# Engine doesn't visually select pieces so play the ready animation first
	if key == "Q" or key == "R" and !$AnimatedSprite2D.animation.contains("start") and !castling:
		await animation_ready()
	target_position = BoardGeometry.center(new_board_position.x, new_board_position.y)
	if castling and key == "R":
		await animation_burrow(target_position)
	else:
		await animation_turn(ORIENTATION_OFFSETS[offset])
		var steps := maxi(abs(movement.x), abs(movement.y))
		await animation_walk(steps)
		
	await animation_turn(DEFAULT_ORIENTATION[side])
	if !castling:
		await animation_ready(false)
	await animation_idle()
	board_position = new_board_position
	moving = false
	$AnimatedSprite2D.speed_scale = 1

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
			await animation_leap(BoardGeometry.center(squares[j].x, squares[j].y))
			i = j + 1
		else:
			target_position = BoardGeometry.center(squares[i].x, squares[i].y)
			await animation_walk(1)
			i += 1

	await animation_turn(DEFAULT_ORIENTATION[side])
	await animation_idle()
	board_position = new_board_position
	moving = false
	$AnimatedSprite2D.speed_scale = 1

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

func play_animation(animation: String, backwards: bool = false):
	var animation_found: bool = false
	# Animation is present
	if $AnimatedSprite2D.get_sprite_frames().get_animation_names().has(animation):
		$AnimatedSprite2D.set_animation(animation)
		if !backwards:
			$AnimatedSprite2D.play()
		else:
			$AnimatedSprite2D.play_backwards()
		animation_found = true
	# Animation not present but it's an animation with two directions, try to look for reverse direction
	elif animation.count("_") == 3:
		var animation_split = animation.split("_")
		animation = animation_split[0]+"_"+animation_split[2]+"_"+animation_split[1]
		if $AnimatedSprite2D.get_sprite_frames().get_animation_names().has(animation):
			$AnimatedSprite2D.set_animation(animation)
			$AnimatedSprite2D.play_backwards()
			animation_found = true
	# No animation found, use default as a placeholder
	if !animation_found:
		animation = "default"
		$AnimatedSprite2D.set_animation(animation)
		$AnimatedSprite2D.play()
	else:
		await $AnimatedSprite2D.animation_finished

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
		# move randomly
		direction = [-1, 1].pick_random()
	# Knight and Rook don't have diagonal turning animations
	if key == "N" or key == "R":
		direction *= 2
	while target_orientation != orientation:
		var new_orientation: int = posmod(orientation + direction, 8)
		await play_animation("turn_"+ORIENTATION_VALUES[orientation]+"_"+ORIENTATION_VALUES[new_orientation])
		orientation = new_orientation

func animation_walk(steps: int):
	#var target_steps := maxi(abs(movement.x), abs(movement.y))
	assert(steps != 0, "Walking animation triggered with null movement")
	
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
	var append: String = ORIENTATION_VALUES[DEFAULT_ORIENTATION[side]]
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
	var streaks: CPUParticles2D = streak_particles()
	var sprite: AnimatedSprite2D = $AnimatedSprite2D
	var start: Vector2 = position
	var base: Vector2 = sprite.position
	
	await play_animation("leap_"+ORIENTATION_VALUES[orientation])

	z_index = 1   # draw above the pieces it flies over
	streaks.emitting = true
	var tw: Tween = create_tween()
	tw.tween_method(func(t: float) -> void:
		position = start.lerp(destination, t)
		var shake: float = randf_range(-1.0, 1.0) * 0.9
		sprite.position = (base + Vector2(shake, -sin(t * PI) * LEAP_HEIGHT)).round()
		streaks.position = sprite.position + STREAK_BODY_OFFSET   # follow the rising body
		if t >= 0.25 and streaks.emitting:
			streaks.emitting = false,                              # stop at the apex
		0.0, 1.0, LEAP_TIME)
	await tw.finished

	streaks.emitting = false
	await play_animation("leap_"+ORIENTATION_VALUES[orientation], true)
	position = destination
	target_position = destination
	sprite.position = base
	z_index = 0
	
func streak_particles() -> CPUParticles2D:
	var img: Image = Image.create(1, 5, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.7, 1.0, 1.0))

	var d: CPUParticles2D = CPUParticles2D.new()
	d.texture = ImageTexture.create_from_image(img)
	d.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	d.show_behind_parent = true                 # draw behind the knight sprite
	d.emitting = false
	d.amount = 32
	d.lifetime = 0.5
	d.local_coords = false
	d.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	d.emission_rect_extents = Vector2(12, 8)    # half-size of the area the lines spawn in
	d.direction = Vector2(0, 1)                 # downwards
	d.spread = 4.0
	d.initial_velocity_min = 140.0
	d.initial_velocity_max = 220.0
	d.gravity = Vector2.ZERO
	d.scale_amount_min = 2.0                    # 2x12 px lines, whole-pixel scale
	d.scale_amount_max = 2.0
	d.angle_min = -12.0
	d.angle_max = 12.0

	add_child(d)
	return d

func animation_burrow(destination: Vector2) -> void:
	var sprite: AnimatedSprite2D = $AnimatedSprite2D
	var mat: ShaderMaterial = sprite.material
	var base: Vector2 = sprite.position
	
	var dust: CPUParticles2D = dust_particles()

	mat.set_shader_parameter("cut_y", global_position.y + GROUND_OFFSET)
	dust.emitting = true
	await burrow_tween(sprite, base, 0.0, 1.0)      # sink
	dust.emitting = false

	position = destination                           # hidden, so teleport
	mat.set_shader_parameter("cut_y", global_position.y + GROUND_OFFSET)
	dust.emitting = true
	await burrow_tween(sprite, base, 1.0, 0.0)      # surface
	dust.emitting = false

	sprite.position = base
	mat.set_shader_parameter("cut_y", 100000.0)

func burrow_tween(sprite: AnimatedSprite2D, base: Vector2, from: float, to: float) -> void:
	var tw: Tween = create_tween()
	tw.tween_method(func(p: float) -> void:
		var shake: float = randf_range(-1.0, 1.0) * SHAKE_AMOUNT
		sprite.position = (base + Vector2(shake, BURROW_DEPTH * p)).round(),
		from, to, BURROW_TIME)
	await tw.finished

func dust_particles() -> CPUParticles2D:
	var d: CPUParticles2D = CPUParticles2D.new()
	d.emitting = false
	d.amount = 512
	d.lifetime = 0.5
	d.local_coords = false                      # old dust stays behind when the rook teleports
	d.position = Vector2(0, GROUND_OFFSET)
	d.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	d.emission_rect_extents = Vector2(32, 2)    # half-width of the dirt patch, tune to your sprite
	d.direction = Vector2(0, -1)
	d.spread = 150.0
	d.initial_velocity_min = 20.0
	d.initial_velocity_max = 60.0
	d.gravity = Vector2(0, 0)
	d.scale_amount_min = 4.0
	d.scale_amount_max = 4.0
	d.color = Color(0.45, 0.30, 0.18)           # brown
	var fade: Gradient = Gradient.new()         # fade out over the lifetime
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	d.color_ramp = fade
	add_child(d)
	return d

func get_animation_duration(anim: StringName) -> float:
	var frames = $AnimatedSprite2D.get_sprite_frames()
	var total := 0.0
	for i in frames.get_frame_count(anim):
		total += frames.get_frame_duration(anim, i)  # relative frame length, usually 1.0
	return total / frames.get_animation_speed(anim) / $AnimatedSprite2D.speed_scale

#endregion

func promote(promote_key = "q"):
	set_type(side, promote_key.to_upper())
	promoted = true
