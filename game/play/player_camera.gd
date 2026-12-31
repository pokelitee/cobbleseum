class_name PlayerCamera
extends RefCounted
## The camera in play mode (concepts_brief.md §17, M4): behind and a little to the side of
## the player's fighter, looking past it towards the opponent, easing after them. The wider
## the fighter, the further to the side it stands, so its body doesn't hide the foe. Its
## forward direction makes movement input camera-relative.

const DISTANCE := 2.2
const HEIGHT := 0.9
## The least it stands to the side.
const SHOULDER := 0.7
## The most, as a share of its distance behind: past this it would look across the arena.
const MAX_SHOULDER_SHARE := 0.8
## How much of the foe to keep in sight past the player's body: this far to each side of its middle.
const FOE_IN_SIGHT := 1.0
## Room for the player's body to move in, as a share of its width: wings and arms swing out.
const BODY_ROOM := 1.2
## Fighters closer than this count as this far apart, so the camera doesn't swing in melee.
const NEAREST_FOE := 3.0
## Share of the step to the side that the point looked at takes too.
const LOOK_SIDE_SHARE := 0.5
const FOV := 55.0
## How far along from the player to the opponent the camera looks.
const LOOK_SHARE := 0.5
## Share of the way to the new pose covered each frame.
const EASE := 0.15

var eye := Vector3.ZERO
## See CameraRig.limit.
var limit := INF
var target := Vector3.ZERO
var _placed := false


## The pose for a player and opponent standing at `player` and `foe` (floor positions).
## `player_width` is half the player's body's width (FighterView.half_width()).
static func pose(player: Vector3, foe: Vector3, player_height: float, foe_height: float, player_width := 0.0) -> Dictionary:
	var toward := (foe - player) * Vector3(1, 0, 1)
	toward = toward.normalized() if toward.length_squared() > 1e-6 else Vector3.FORWARD
	var right := toward.cross(Vector3.UP).normalized()
	var back := DISTANCE + player_height * 0.9 + player_width * 0.6
	# Far enough to the side that the line to the foe's near edge passes the player's body.
	var gap := maxf(Vector2(foe.x - player.x, foe.z - player.z).length(), NEAREST_FOE)
	var side := clampf((player_width * BODY_ROOM * (back + gap) + FOE_IN_SIGHT * back) / gap, SHOULDER, back * MAX_SHOULDER_SHARE)
	return {
		"eye": player - toward * back + right * side + Vector3.UP * (HEIGHT + player_height * 0.7),
		"target": player.lerp(foe, LOOK_SHARE) + Vector3.UP * maxf(player_height, foe_height) * 0.45
			+ right * side * LOOK_SIDE_SHARE,
	}


func apply(camera: Camera3D, player: FighterView, foe: FighterView) -> void:
	var wanted := pose(player.position, foe.position, player.height, foe.height, player.half_width())
	if not _placed:
		eye = wanted.eye
		target = wanted.target
		_placed = true
	else:
		eye = eye.lerp(wanted.eye, EASE)
		target = target.lerp(wanted.target, EASE)
	camera.fov = FOV
	camera.look_at_from_position(CameraRig.keep_inside(eye, limit), target, Vector3.UP)


## The camera's forward direction on the floor, in simulation coordinates (x, z).
func forward() -> Vector2:
	var direction := target - eye
	return Vector2(direction.x, direction.z).normalized() if Vector2(direction.x, direction.z).length_squared() > 1e-6 else Vector2(0, 1)
