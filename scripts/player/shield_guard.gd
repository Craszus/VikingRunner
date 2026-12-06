extends SkeletonModifier3D
## Raises the viking's shield: on top of whatever animation plays, the shield
## (worn on the back) comes round in front of the chest, facing forward, and
## the left arm reaches behind it to hold it. `raised` eases the pose in and
## out through the modifier's influence.

const OUT := 0.42 ## m in front of the chest
const UP := -0.02
const SIDE := 0.1 ## m towards the shield arm
const EASE := 9.0 ## how fast it comes up and goes down (1/s)

var raised := false
var _bones := {} ## name -> index
var _forward := Vector3.FORWARD ## in skeleton space, from the rest pose
var _up := Vector3.UP
var _upper_len := 0.3
var _fore_len := 0.3


func _ready() -> void:
	influence = 0.0
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	for bone: String in ["chest", "shield", "upper_arm.L", "forearm.L", "hand.L", "foot.L", "toe.L", "hips", "head"]:
		_bones[bone] = skeleton.find_bone(bone)
	if _bones.values().has(-1):
		_bones.clear()
		return
	var rest := func(bone: String) -> Vector3: return skeleton.get_bone_global_rest(_bones[bone]).origin
	_up = (rest.call("head") - rest.call("hips")).normalized()
	var toe: Vector3 = rest.call("toe.L") - rest.call("foot.L")
	_forward = (toe - _up * toe.dot(_up)).normalized()
	_upper_len = rest.call("forearm.L").distance_to(rest.call("upper_arm.L"))
	_fore_len = rest.call("hand.L").distance_to(rest.call("forearm.L"))


func _process(delta: float) -> void:
	influence = move_toward(influence, 1.0 if raised else 0.0, delta * EASE)
	active = influence > 0.0


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _bones.is_empty():
		return
	var chest := skeleton.get_bone_global_pose(_bones.chest)
	# The chest's own forward and up, so the guard follows a lean or a bend.
	var forward := (chest.basis * (skeleton.get_bone_global_rest(_bones.chest).basis.inverse() * _forward)).normalized()
	var up := (chest.basis * (skeleton.get_bone_global_rest(_bones.chest).basis.inverse() * _up)).normalized()
	var left := up.cross(forward).normalized()
	# The shield: turned half round about the spine, from the back to the front.
	var worn := skeleton.get_bone_global_pose(_bones.shield)
	var centre := chest.origin + forward * OUT + up * UP + left * SIDE
	skeleton.set_bone_global_pose(_bones.shield, Transform3D(Basis(up, PI) * worn.basis, centre))
	# The left arm: a two-bone reach to just behind the shield, elbow down and out.
	var shoulder := skeleton.get_bone_global_pose(_bones["upper_arm.L"]).origin
	var grip := centre - forward * 0.12
	var reach := clampf(shoulder.distance_to(grip), 0.05, _upper_len + _fore_len - 0.001)
	var along := (grip - shoulder).normalized()
	var bend := (-up * 0.8 + left * 0.6)
	bend = (bend - along * bend.dot(along)).normalized()
	var a := (reach * reach + _upper_len * _upper_len - _fore_len * _fore_len) / (2.0 * reach)
	var h := sqrt(maxf(_upper_len * _upper_len - a * a, 0.0))
	var elbow := shoulder + along * a + bend * h
	_aim(skeleton, "upper_arm.L", "forearm.L", elbow)
	_aim(skeleton, "forearm.L", "hand.L", grip)


## Turns `bone` so its child `toward` lies on the line to `target`.
func _aim(skeleton: Skeleton3D, bone: String, toward: String, target: Vector3) -> void:
	var pose := skeleton.get_bone_global_pose(_bones[bone])
	var now := skeleton.get_bone_global_pose(_bones[toward]).origin - pose.origin
	var want := target - pose.origin
	if now.length_squared() < 1e-8 or want.length_squared() < 1e-8:
		return
	var turn := Quaternion(now.normalized(), want.normalized())
	skeleton.set_bone_global_pose(_bones[bone], Transform3D(Basis(turn) * pose.basis, pose.origin))
