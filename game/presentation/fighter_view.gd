class_name FighterView
extends Node3D
## Shows one fighter: its converted model at the roster's scale, facing and position from
## the simulation, and animations chosen by role (concepts_brief.md §7.4, §8). Roles the species
## has no animation for fall back to ProceduralMotion, applied to a node above the model.

## Crossfades into a looping animation (idle, walk), and into a one-off one (an attack, a
## flinch), which has to answer the battle at once.
const CROSSFADE := 0.15
const ONE_OFF_CROSSFADE := 0.05
## An attack animation is played up to this much faster, and started partway in, so that its
## strike lands as the move goes off (AnimationTiming.strike_time).
const MAX_FIT_RATE := 2.0
## The speed (m/s) a reference-height fighter's walk and run animations are played at normal
## speed for; faster or slower movement plays them faster or slower, within GAIT_RATES.
const WALK_PACE := 2.5
const RUN_PACE := 4.5
const GAIT_RATES := Vector2(0.6, 1.7)
const REFERENCE_HEIGHT := 1.5
## Hit flash: frames it lasts and its peak strength.
const FLASH_FRAMES := 6
const FLASH_STRENGTH := 0.6
## Head tracking: the bone that turns to watch the foe, at most HEAD_MAX either way, eased
## by HEAD_EASE per frame. Past HEAD_GIVE_UP off to the side the head turns back to centre,
## as a body that has turned away no longer watches.
const HEAD_BONE := "head"
## The share of the body's points half_width() takes in.
const WIDTH_SHARE := 0.95
const HEAD_MAX := deg_to_rad(60.0)
const HEAD_GIVE_UP := deg_to_rad(110.0)
const HEAD_EASE := 0.2
## Share of the way to a new ground height covered each frame.
const GROUND_EASE := 0.35
## Above this speed (m/s) a grounded fighter with a run animation runs instead of walking.
const RUN_SPEED := 3.5
## The overlay layer: frames between blinks or fidgets (picked at random within the range),
## and the share of them that are fidgets (quirks) when the species has any.
const OVERLAY_GAP := Vector2i(60, 180)
const QUIRK_SHARE := 0.25
## Shading (concepts_brief.md §12.7): models stay lit by the arena but matte, like Cobblemon in
## Minecraft, with a soft rim of the light's colour on edges seen side-on, so they stand out
## from busy ground. Godot narrows the rim with lower roughness, which otherwise barely shows
## once specular is off. Emissive layers (glowing eyes, flames) draw
## EMISSIVE_ENERGY brighter than their texture, so they bloom.
const RIM := 0.35
const RIM_TINT := 0.5
const RIM_ROUGHNESS := 0.6
const EMISSIVE_ENERGY := 2.0

## Rendered height in metres, from the roster.
var height := 1.0
var _player: AnimationPlayer
## See half_width(); negative until measured.
var _half_width := -1.0
var _mesh: MeshInstance3D
var _flash_material: StandardMaterial3D
var _flash_frames := 0
var _flash_delay := 0
var _head: HeadTurn
## Undulates a serpent whose animations hold its body still; null for other models.
var _wave: BodyWave
## Shows the poser's ground or air parts (folded or open wings); null when nothing swaps.
var _parts: PartSwap
var _watched: FighterView
var _ground_shown := 0.0
var _placed := false
var _animations: Dictionary = {}
var _fainted := false
## How far a serpent slumping flat on a knockout (BodyWave) moves to rest on the ground once
## it has slumped: down out of a pose that holds its body up, or up out of the ground.
var _slump_lift := 0.0
## The looping animation between one-off animations: "walk" while moving (if the species has
## one), else "idle".
var _base_role := "idle"
var _one_off := false
var _moving := false
var _asleep := false
var _time_scale := 1.0
var _motion: ProceduralMotion
var _motion_root: Node3D
## A second player for animations layered over the main one: blinks and idle fidgets. It only
## touches the bones those animations move (it isn't deterministic-blended).
var _overlay: AnimationPlayer
var _quirks: Array = []
## The blink animations: one for most species, one per head or eye where each blinks on its
## own (Doduo, Maushold).
var _blinks: Array = []
var _overlay_wait := 0.0
var _rng := RandomNumberGenerator.new()
var _celebrating := false
## A one-off role to play after a delay (the intro cry), in frames.
var _pending_role := ""
var _pending_frames := 0
## Strike times of attack animations by name, worked out as they're first played.
var _strikes: Dictionary = {}
## The idle animations (by role) that hold one pose, so the fighter breathes procedurally.
var _still_idles: Dictionary = {}
## The looping roles a fighter returns to between one-off animations (see pad_base_animations).
const BASE_ROLES: Array[String] = ["idle", "walk", "run", "air_idle", "air_fly", "sleep", "air_sleep", "happy"]
## Roles played once between base loops. Cobblemon loops many of these (hurt, angry, sad,
## shocked) since its battles hold them as a state; here they'd never end. The faint is left as
## authored, since nothing follows it.
const ONE_OFF_ROLES: Array[String] = ["physical", "special", "status", "recoil", "cry", "shock", "angry", "sad"]
## Procedural stand-ins for one-off roles the species has no animation for.
## The idle given to a species that has none (concepts_brief.md §7.5): its model's own pose,
## held, so it breathes like any still idle and comes back to it after a cry or a walk.
const REST_IDLE := "rest_idle"
const PROCEDURAL_ROLES := {"physical": "lunge", "special": "rear", "status": "spin", "recoil": "tilt"}


## Instances a converted species scene from the cache at the roster's scale and height, wearing
## the material at `skin` (a shiny skin, Appearance) when one is given. Returns null if the model
## can't be loaded; a skin that can't be is left off, with a warning.
static func from_model(path: String, scale: float, model_height: float, skin := "") -> FighterView:
	var scene: PackedScene = load(path) if ResourceLoader.exists(path) else null
	if scene == null:
		return null
	var view := FighterView.new()
	var model: Node3D = scene.instantiate()
	view._motion_root = Node3D.new()
	view.add_child(view._motion_root)
	view._motion_root.add_child(model)
	view._motion = ProceduralMotion.new(model_height, false)
	view._player = model.get_node("AnimationPlayer")
	view._animations = (model.get_meta("animations", {}) as Dictionary).duplicate()
	# A walk or run that holds one pose (Bulbasaur's, among others) would slide a statue about;
	# without it, the procedural layer hops instead.
	for role in ["walk", "run"]:
		if view._animations.has(role) and AnimationTiming.is_still(view._player.get_animation(view._animations[role])):
			view._animations.erase(role)
	var mesh: MeshInstance3D = model.get_node("Skeleton/Mesh")
	view._mesh = mesh
	if mesh.mesh != null:
		shade(mesh.mesh)
		if not skin.is_empty():
			var material: Material = load(skin) if ResourceLoader.exists(skin) else null
			if material == null:
				push_warning("cannot load the skin %s; the model keeps its own colours" % skin)
			else:
				shade_material(material)
				mesh.set_surface_override_material(0, material)
	view._flash_material = StandardMaterial3D.new()
	view._flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	view._flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	view._flash_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	view.height = model_height
	model.scale = Vector3.ONE * scale
	var skeleton: Skeleton3D = model.get_node("Skeleton")
	var parts: Dictionary = model.get_meta("parts", {})
	if not parts.is_empty():
		view._parts = PartSwap.new()
		view._parts.setup(skeleton, parts)
		skeleton.add_child(view._parts)
	if skeleton.find_bone(HEAD_BONE) >= 0:
		view._head = HeadTurn.new()
		view._head.bone = skeleton.find_bone(HEAD_BONE)
		skeleton.add_child(view._head)
	view._add_body_wave(skeleton)
	add_rest_idle(view._player.get_animation_library(""), view._animations)
	pad_base_animations(view._player.get_animation_library(""), view._animations, skeleton)
	play_one_offs_once(view._player.get_animation_library(""), view._animations)
	view._player.animation_finished.connect(view._on_animation_finished)
	view._quirks = model.get_meta("quirks", [])
	view._blinks = model.get_meta("blinks", [view._animations.blink] if view._animations.has("blink") else [])
	if view._animations.has("blink") or not view._quirks.is_empty():
		view._overlay = AnimationPlayer.new()
		view._overlay.deterministic = false
		view._overlay.add_animation_library("", view._player.get_animation_library(""))
		model.add_child(view._overlay)
	# Seeded by the model, so renders of the same battle are identical.
	view._rng.seed = hash(path)
	view._overlay_wait = view._rng.randi_range(OVERLAY_GAP.x, OVERLAY_GAP.y)
	for role in ["idle", "air_idle"]:
		view._still_idles[role] = not view._animations.has(role) or AnimationTiming.is_still(view._player.get_animation(view._animations[role]))
	view._base_role = ""
	view._update_base()
	return view


## Gives a serpent (BodyWave.SERPENT_SEGMENTS) a BodyWave, so it slumps flat on a knockout
## rather than tipping over and standing its coils on end. One whose base animations hold its
## body segments still also undulates and slithers instead of hopping and gliding about rigidly.
func _add_body_wave(skeleton: Skeleton3D) -> void:
	var segments := BodyWave.find_segments(skeleton)
	if segments.size() < BodyWave.SERPENT_SEGMENTS:
		return
	_wave = BodyWave.new()
	_wave.segments = segments
	_wave.spine_bones = BodyWave.spine(skeleton, segments, skeleton.find_bone(HEAD_BONE))
	skeleton.add_child(_wave)
	_motion.slumps = true
	var base: Array[Animation] = []
	for role in ["idle", "walk", "run", "air_idle", "air_fly"]:
		if _animations.has(role):
			base.append(_player.get_animation(_animations[role]))
	_motion.slithers = not BodyWave.animated(base, skeleton, segments)


## Gives each base animation (BASE_ROLES in `roles`) a rest-pose track for every bone channel
## another animation in `library` moves and it doesn't, so the fighter comes back to its own
## pose after a one-off, a blink or a fidget. Godot's mixer leaves a bone no playing animation
## tracks where it was last put, which left eyelids closed after an attack or recoil that
## closes them. Animations are shared by every instance of the model; padding again adds nothing.
static func pad_base_animations(library: AnimationLibrary, roles: Dictionary, skeleton: Skeleton3D) -> void:
	var moved := {}
	for animation_name in library.get_animation_list():
		var animation := library.get_animation(animation_name)
		for track in animation.get_track_count():
			moved[[animation.track_get_path(track), animation.track_get_type(track)]] = true
	for role in BASE_ROLES:
		if not roles.has(role) or not library.has_animation(roles[role]):
			continue
		var animation := library.get_animation(roles[role])
		for key: Array in moved:
			var path: NodePath = key[0]
			var type: Animation.TrackType = key[1]
			if animation.find_track(path, type) >= 0:
				continue
			var bone := skeleton.find_bone(String(path.get_concatenated_subnames()))
			if bone < 0:
				continue
			var rest := skeleton.get_bone_rest(bone)
			var track := animation.add_track(type)
			animation.track_set_path(track, path)
			match type:
				Animation.TYPE_POSITION_3D:
					animation.position_track_insert_key(track, 0.0, rest.origin)
				Animation.TYPE_ROTATION_3D:
					animation.rotation_track_insert_key(track, 0.0, rest.basis.get_rotation_quaternion())
				Animation.TYPE_SCALE_3D:
					animation.scale_track_insert_key(track, 0.0, rest.basis.get_scale())


## Gives `roles` an idle that holds the model's own pose (REST_IDLE) when it has none, for
## the seven species without one in Cobblemon (Tangela, Pupitar, Lillipup, Herdier, Durant,
## Bounsweet, Pyukumuku). pad_base_animations() fills it with the rest pose of every bone the
## other animations move; without it nothing would put back the bones a cry or Durant's walk
## leaves posed, and Durant would walk on the spot once it stopped.
static func add_rest_idle(library: AnimationLibrary, roles: Dictionary) -> void:
	if roles.has("idle"):
		return
	if not library.has_animation(REST_IDLE):
		library.add_animation(REST_IDLE, Animation.new())
	roles.idle = REST_IDLE


## Makes the animations of ONE_OFF_ROLES in `roles` play once, so the fighter returns to its
## base loop after them. No species uses one of them for a base role too.
static func play_one_offs_once(library: AnimationLibrary, roles: Dictionary) -> void:
	for role in ONE_OFF_ROLES:
		if roles.has(role) and library.has_animation(roles[role]):
			library.get_animation(roles[role]).loop_mode = Animation.LOOP_NONE


## Sets the shading of a converted model's materials (each surface's and its layer passes).
## The materials are shared by every instance of the model, and setting them again is harmless.
static func shade(mesh: Mesh) -> void:
	for surface in mesh.get_surface_count():
		shade_material(mesh.surface_get_material(surface))


## Sets the shading of one material and its layer passes, as shade() does.
static func shade_material(first: Material) -> void:
	var material := first as BaseMaterial3D
	while material != null:
		if material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			material.albedo_color = Color(EMISSIVE_ENERGY, EMISSIVE_ENERGY, EMISSIVE_ENERGY, material.albedo_color.a)
		else:
			material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			material.roughness = RIM_ROUGHNESS
			material.rim_enabled = true
			material.rim = RIM
			material.rim_tint = RIM_TINT
		material = material.next_pass as BaseMaterial3D


## Hovering fighters float above the ground (§9.2), play their air animations when the species
## has them, and show their air parts (open wings).
func set_hovering(hovering: bool) -> void:
	_motion.hovers = hovering
	if _parts != null:
		_parts.air = hovering
	_motion.moving = _moving and not _animations.has(_walk_role())
	_update_base()


## Whether the species only idles in the air (its idle animation is its air idle), so it hovers
## whatever its types. Many species have air animations just for being ridden in flight
## (Blastoise, Garchomp) and stay grounded.
func floats() -> bool:
	return _animations.has("air_idle") and _animations.get("idle") == _animations.air_idle


## Whether a species with these `types` hovers in battle (concepts_brief.md §7.4). A Flying
## type hovers when it can really fly: Cobblemon lets it (`flies`, from the roster) or it has a
## flying animation. Flightless ones (Doduo, Dodrio, Natu, Hawlucha) walk. Any species that only
## idles in the air hovers too.
func hovers_as(types: Array, flies: bool) -> bool:
	return floats() or ("Flying" in types and (flies or _animations.has("air_fly")))


func _idle_role() -> String:
	return "air_idle" if _motion.hovers and _animations.has("air_idle") else "idle"


func _walk_role() -> String:
	if _motion.hovers and _animations.has("air_fly"):
		return "air_fly"
	if _motion.hovers and _animations.has("air_idle"):
		return "air_idle"
	return "run" if _animations.has("run") and _motion.velocity.length() > RUN_SPEED else "walk"


func has_animation(role: String) -> bool:
	return _animations.has(role)


## Plays `role` once after `delay_frames` (the cry when the fighter is sent out).
func play_role_after(role: String, delay_frames: int) -> void:
	_pending_role = role
	_pending_frames = delay_frames


## The winner's loop: its happy animation, when it has one.
func celebrate() -> void:
	_celebrating = true
	_update_base()


## Back on its feet and idling, with no celebration, faint or pending animation: how the
## instant replay picks the fighter up again before replaying the knockout.
func rewind() -> void:
	_fainted = false
	_celebrating = false
	_one_off = false
	_pending_role = ""
	_motion.revive()
	_base_role = ""
	_update_base()


## Moves the view to a simulation position (x, z on the floor) facing a direction. The
## simulation does knockback itself.
func place(position_2d: Vector2, facing: Vector2, ground := 0.0) -> void:
	# Steps up and down ease over a few frames rather than snapping a whole block.
	_ground_shown = ground if not _placed else lerpf(_ground_shown, ground, GROUND_EASE)
	_placed = true
	position = Vector3(position_2d.x, _ground_shown, position_2d.y)
	if facing.length_squared() > 0.0:
		look_at(position + Vector3(facing.x, 0, facing.y), Vector3.UP)
		_motion.facing = facing
	if _head != null and _watched != null and not _fainted and facing.length_squared() > 0.0:
		var to_foe := Vector2(_watched.position.x - position.x, _watched.position.z - position.z)
		var off := facing.angle_to(to_foe) if to_foe.length_squared() > 1e-6 else 0.0
		# Floor angles run from x toward z, the opposite way to turning about +Y.
		_motion.head_target = 0.0 if absf(off) > HEAD_GIVE_UP else clampf(-off, -HEAD_MAX, HEAD_MAX)


## The nodes SmoothMotion draws between video frames: the view's place and facing, and the
## procedural motion of the model inside it.
func smoothed_nodes() -> Array[Node3D]:
	return [self, _motion_root]


## The fighter's movement over the last tick (m/s on the floor), for leaning and swooping.
func set_velocity(velocity: Vector2) -> void:
	_motion.velocity = velocity
	if _moving:
		_update_base()
	_update_speed()


## Squashes briefly on landing (the end of a dodge).
func land() -> void:
	if not _fainted:
		_motion.start("land")


## Turns this fighter's head (if its model has one) to follow `foe`.
func watch(foe: FighterView) -> void:
	_watched = foe


## Flashes white. `delay_frames` holds the flash back, e.g. until full-screen impact frames
## have passed, since a white model would vanish in the two-tone impact frame.
func take_hit(delay_frames := 0) -> void:
	_flash_frames = FLASH_FRAMES
	_flash_delay = delay_frames


## Advances the hit flash and procedural motion by one video frame.
func next_frame() -> void:
	if _flash_delay > 0:
		_flash_delay -= 1
	elif _flash_frames > 0:
		_flash_frames -= 1
		var fade := float(_flash_frames) / FLASH_FRAMES
		_flash_material.albedo_color = Color(1, 1, 1, FLASH_STRENGTH * fade * fade)
		_mesh.material_overlay = _flash_material if _flash_frames > 0 else null
	if not _pending_role.is_empty():
		_pending_frames -= 1
		if _pending_frames <= 0:
			play_role(_pending_role)
			_pending_role = ""
	_next_overlay()
	_motion.ground_lift = _faint_lift() if _fainted else 0.0
	_motion.next_frame(_time_scale)
	if _head != null:
		_head.yaw = _motion.head_yaw
	if _wave != null:
		_wave.phase = _motion.wave_phase
		_wave.strength = _motion.wave_strength
		_wave.slump = _motion.wave_slump
	_motion_root.transform = _motion.transform()


## Counts down to the next blink or fidget and starts it. Fidgets only play while idling,
## since they move the head and limbs; blinks only touch the eyes.
func _next_overlay() -> void:
	if _overlay == null or _fainted:
		return
	_overlay_wait -= _time_scale
	if _overlay_wait > 0.0:
		return
	_overlay_wait = _rng.randi_range(OVERLAY_GAP.x, OVERLAY_GAP.y)
	var fidget := not _quirks.is_empty() and not _one_off and not _moving and not _asleep and _rng.randf() < QUIRK_SHARE
	var animation := ""
	if fidget:
		animation = _quirks[_rng.randi() % _quirks.size()]
	elif _blinks.size() == 1:
		animation = _blinks[0]
	elif not _blinks.is_empty():
		animation = _blinks[_rng.randi() % _blinks.size()]
	if not animation.is_empty() and not _asleep:
		_overlay.play(animation)


## Animation speed relative to normal: 0 freezes (hit-stop), below 1 is slow motion.
func set_time_scale(scale: float) -> void:
	_time_scale = scale
	_update_speed()
	if _overlay != null:
		_overlay.speed_scale = scale


func play_idle() -> void:
	if not _fainted:
		_play(_base_role, true)
	_update_speed()


## The main animation's speed: the time scale, times the gait's rate while walking or running.
func _update_speed() -> void:
	var rate := 1.0
	if not _one_off and not _fainted and (_base_role == "walk" or _base_role == "run"):
		var pace := (RUN_PACE if _base_role == "run" else WALK_PACE) * sqrt(height / REFERENCE_HEIGHT)
		rate = clampf(_motion.velocity.length() / pace, GAIT_RATES.x, GAIT_RATES.y)
	_player.speed_scale = _time_scale * rate


## Holds the first frame of the idle animation and stops animating (for a still portrait).
func pose_still() -> void:
	_player.advance(0.0)
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if _overlay != null:
		_overlay.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


## Half the body's width in metres: how far to either side it reaches in the pose it's first asked
## in, but for the outermost points (WIDTH_SHARE), so a wing tip or a tail doesn't count.
func half_width() -> float:
	if _half_width < 0.0:
		_player.advance(0.0)
		var reach := PackedFloat32Array()
		for point in posed_points():
			reach.append(absf(point.x))
		reach.sort()
		_half_width = reach[int((reach.size() - 1) * WIDTH_SHARE)] if not reach.is_empty() else 0.0
	return _half_width


## The mesh's vertices as currently posed, in this view's space, skinned on the CPU (the GPU's
## skinned positions can't be read back). Each vertex follows its heaviest bone, which is exact
## for Cobblemon's rigid cuboids.
func posed_points() -> PackedVector3Array:
	return _posed_points(-1)


## The head's vertices as currently posed, in this view's space: those on the head bone or a
## bone under it (ears, jaw, horns). Empty without a head bone.
func head_points() -> PackedVector3Array:
	var head := (_mesh.get_parent() as Skeleton3D).find_bone(HEAD_BONE)
	return _posed_points(head) if head >= 0 else PackedVector3Array()


## The posed vertices on bone `under` and the bones under it, or every vertex for -1, with the
## local `rotations` ({bone: Quaternion}, BodyWave.global_pose) in place of the bones' own.
func _posed_points(under: int, rotations := {}) -> PackedVector3Array:
	var points := PackedVector3Array()
	var skeleton: Skeleton3D = _mesh.get_parent()
	var skin := _mesh.skin
	if _mesh.mesh == null or skin == null:
		return points
	var to_view := _to_view(skeleton)
	var binds: Array[Transform3D] = []
	var kept: Array[bool] = []
	var globals := {}
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(i))
		var pose := skeleton.get_bone_global_pose(maxi(bone, 0)) if rotations.is_empty() else BodyWave.global_pose(skeleton, maxi(bone, 0), rotations, globals)
		binds.append(to_view * pose * skin.get_bind_pose(i))
		var keep := under < 0
		while not keep and bone >= 0:
			keep = bone == under
			bone = skeleton.get_bone_parent(bone)
		kept.append(keep)
	for surface in _mesh.mesh.get_surface_count():
		var arrays := _mesh.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		if bones.is_empty():
			continue
		var per_vertex := bones.size() / vertices.size()
		for v in vertices.size():
			var heaviest := v * per_vertex
			for k in range(v * per_vertex + 1, (v + 1) * per_vertex):
				if weights[k] > weights[heaviest]:
					heaviest = k
			if kept[bones[heaviest]]:
				points.append(binds[bones[heaviest]] * vertices[v])
	return points


## The posed model seen from the front, in the space ProceduralMotion moves (below its own
## offset): x and y of every vertex, for tipping over onto the ground.
func _faint_outline() -> PackedVector2Array:
	var to_model := _motion_root.transform.affine_inverse()
	var outline := PackedVector2Array()
	for point in posed_points():
		var local := to_model * point
		outline.append(Vector2(local.x, local.y))
	return outline


## How far the faint animation sinks the model below the ground as currently posed (all but
## ProceduralMotion's FAINT_REST_SHARE of it), measured while it plays and then held. A
## slumping serpent instead eases toward its _slump_lift as it slumps.
func _faint_lift() -> float:
	if _wave != null and not _animations.has("faint"):
		return _slump_lift * _motion.wave_slump
	if not _animations.has("faint") or _player.current_animation != _animations.faint:
		return _motion.ground_lift
	var to_model := _motion_root.transform.affine_inverse()
	var heights := PackedFloat32Array()
	for point in posed_points():
		heights.append((to_model * point).y)
	if heights.is_empty():
		return 0.0
	heights.sort()
	return maxf(0.0, -heights[int(heights.size() * ProceduralMotion.FAINT_REST_SHARE)])


## How far to move the model up so all but ProceduralMotion's FAINT_REST_SHARE of it is
## above the ground once its spine has slumped flat (negative: down onto the ground), settled
## into it by FAINT_SINK as a tipped-over body is.
func _measure_slump_lift() -> float:
	var skeleton: Skeleton3D = _mesh.get_parent()
	var to_model := _motion_root.transform.affine_inverse()
	var heights := PackedFloat32Array()
	for point in _posed_points(-1, BodyWave.lie_down(skeleton, _wave.spine_bones, 1.0)):
		heights.append((to_model * point).y)
	if heights.is_empty():
		return 0.0
	heights.sort()
	return -heights[int(heights.size() * ProceduralMotion.FAINT_REST_SHARE)] - height * ProceduralMotion.FAINT_SINK


## The transform from `node`'s space to this view's, without needing the tree.
func _to_view(node: Node3D) -> Transform3D:
	var transform := Transform3D.IDENTITY
	while node != self:
		transform = node.transform * transform
		node = node.get_parent()
	return transform


## Switches the looping animation between walking and idling; one-off animations play out first.
func set_moving(moving: bool) -> void:
	_moving = moving
	_motion.moving = moving and not _animations.has(_walk_role())
	_update_base()


## Asleep fighters loop their sleep animation, when the species has one.
func set_asleep(asleep: bool) -> void:
	_asleep = asleep
	_motion.asleep = asleep and not (_animations.has("sleep") or (_motion.hovers and _animations.has("air_sleep")))
	_update_base()


func _update_base() -> void:
	var role := _idle_role()
	if _asleep and _motion.hovers and _animations.has("air_sleep"):
		role = "air_sleep"
	elif _asleep and _animations.has("sleep"):
		role = "sleep"
	elif _celebrating and _animations.has("happy"):
		role = "happy"
	elif _moving and _animations.has(_walk_role()):
		role = _walk_role()
	if role == _base_role:
		return
	_base_role = role
	_motion.breathes = _still_idles.get(role, false)
	if not _one_off:
		play_idle()


## Plays a one-off animation for a role (physical, special, status, recoil, faint, cry, shock,
## angry, sad), or its procedural stand-in when the species has no animation for it. A wind-up
## gives `windup_seconds`, the time until the move goes off: the attack is fitted so its strike
## lands then.
func play_role(role: String, windup_seconds := 0.0) -> void:
	if _fainted:
		return
	if role == "faint":
		_fainted = true
		if _animations.has("faint"):
			_play("faint", false)
			_motion.fall()
		else:
			_player.pause()
			_motion.faint(_faint_outline())
			if _wave != null:
				_slump_lift = _measure_slump_lift()
		return
	_one_off = _play(role, false, windup_seconds)
	if not _one_off and PROCEDURAL_ROLES.has(role):
		_motion.start(PROCEDURAL_ROLES[role], windup_seconds * Rules.TICK_RATE)
	_update_speed()


## Breaks off a one-off animation (a feint's wind-up), blending back to the idle or walk.
func break_off() -> void:
	if _one_off and not _fainted:
		_one_off = false
		play_idle()


func _play(role: String, looping: bool, fit_seconds := 0.0) -> bool:
	if not _animations.has(role):
		return false
	var animation: String = _animations[role]
	if looping:
		_player.get_animation(animation).loop_mode = Animation.LOOP_LINEAR
		_player.play(animation, CROSSFADE)
		return true
	if fit_seconds <= 0.0:
		_player.play(animation, ONE_OFF_CROSSFADE)
		return true
	if not _strikes.has(animation):
		_strikes[animation] = AnimationTiming.strike_time(_player.get_animation(animation))
	var strike: float = _strikes[animation]
	var rate := clampf(strike / fit_seconds, 1.0, MAX_FIT_RATE)
	_player.play(animation, ONE_OFF_CROSSFADE, rate)
	var start := strike - fit_seconds * rate
	if start > 0.0:
		_player.seek(start, true)
	return true


func _on_animation_finished(_animation: StringName) -> void:
	_one_off = false
	play_idle()
