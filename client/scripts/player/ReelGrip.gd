extends SkeletonModifier3D
## Natural 2-bone analytical/CCD left-arm IK with pole-vector elbow stabilization and smooth wrist alignment.
## Operates in skeleton coordinates so both local and remote anglers grip the reel crank or rod foregrip identically at any heading.

var rod_transform: Transform3D
var knob := Vector3.ZERO
var grip: int = -1
var shoulder: int = -1
var elbow: int = -1
var wrist: int = -1


func _ready() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	grip = skeleton.find_bone("RodGrip")
	shoulder = skeleton.find_bone("UpperArm.L")
	elbow = skeleton.find_bone("ForeArm.L")
	wrist = skeleton.find_bone("Hand.L")


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or grip < 0 or shoulder < 0 or elbow < 0 or wrist < 0:
		return
	var target := skeleton.get_bone_global_pose(grip) * (rod_transform * knob)
	var sh_pos := skeleton.get_bone_global_pose(shoulder).origin

	# Pole-vector bias keeps the left elbow naturally dropped & slightly outward (zero chicken-wing flip!)
	var pole := sh_pos + Vector3(0.28, -0.34, 0.16)
	var el_pose0 := skeleton.get_bone_global_pose(elbow)
	var wr_pos0 := skeleton.get_bone_global_pose(wrist).origin
	var arm_axis := (wr_pos0 - sh_pos).normalized()
	if arm_axis.length_squared() > 0.01:
		var cur_el_dir := ((el_pose0.origin - sh_pos) - arm_axis * (el_pose0.origin - sh_pos).dot(arm_axis)).normalized()
		var des_el_dir := ((pole - sh_pos) - arm_axis * (pole - sh_pos).dot(arm_axis)).normalized()
		if cur_el_dir.length_squared() > 0.01 and des_el_dir.length_squared() > 0.01:
			var pole_dot := clampf(cur_el_dir.dot(des_el_dir), -1.0, 1.0)
			if pole_dot < 0.96:
				var sh_pose := skeleton.get_bone_global_pose(shoulder)
				var pole_q := Quaternion(cur_el_dir, des_el_dir)
				sh_pose.basis = Basis(Quaternion.IDENTITY.slerp(pole_q, 0.28)) * sh_pose.basis
				skeleton.set_bone_global_pose(shoulder, sh_pose)

	# 6-iteration damped CCD aiming the palm cleanly onto the moving reel crank knob or rod foregrip
	for _iteration in 6:
		for joint in [elbow, shoulder]:
			var pose := skeleton.get_bone_global_pose(joint)
			var palm := skeleton.get_bone_global_pose(wrist) * Vector3(0.0, 0.054, 0.0)
			if palm.distance_squared_to(target) < 0.000012:
				return
			var direction := (palm - pose.origin).normalized()
			var desired := (target - pose.origin).normalized()
			if direction.length_squared() > 0.001 and desired.length_squared() > 0.001:
				var step_q := Quaternion.IDENTITY.slerp(Quaternion(direction, desired), 0.72)
				pose.basis = Basis(step_q) * pose.basis
				skeleton.set_bone_global_pose(joint, pose)
