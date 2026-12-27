extends SkeletonModifier3D
## Natural 3-joint Clavicle + 2-Bone Left-Arm IK with Pole-Vector Elbow Stabilization & Wrist Orientation Alignment.
## Operates in skeleton coordinates so both local and remote anglers physically grip the spinning reel crank knob
## or rod foregrip identically at any heading, with curled fingers wrapping the target cleanly.

var rod_transform: Transform3D
var knob := Vector3.ZERO
var grip_axis := Vector3(1.0, 0.0, 0.0) # Target crank/foregrip axis in rod local space
var grip: int = -1
var clavicle: int = -1
var shoulder: int = -1
var elbow: int = -1
var wrist: int = -1
var fingers: int = -1
var thumb: int = -1
var finger_curl_rad: float = -0.78


func _ready() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	grip = skeleton.find_bone("RodGrip")
	clavicle = skeleton.find_bone("Shoulder.L")
	shoulder = skeleton.find_bone("UpperArm.L")
	elbow = skeleton.find_bone("ForeArm.L")
	wrist = skeleton.find_bone("Hand.L")
	fingers = skeleton.find_bone("FingerGrip.L")
	thumb = skeleton.find_bone("Thumb.L")


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or grip < 0 or shoulder < 0 or elbow < 0 or wrist < 0:
		return
	var grip_pose := skeleton.get_bone_global_pose(grip)
	var rod_in_skel := grip_pose * rod_transform
	var target := rod_in_skel * knob
	var sh_pos := skeleton.get_bone_global_pose(shoulder).origin

	# Pole-vector bias keeps the left elbow naturally dropped & slightly outward (zero chicken-wing flip!)
	var pole := sh_pos + Vector3(0.26, -0.36, 0.14)
	var el_pose0 := skeleton.get_bone_global_pose(elbow)
	var wr_pos0 := skeleton.get_bone_global_pose(wrist).origin
	var arm_axis := (wr_pos0 - sh_pos).normalized()
	if arm_axis.length_squared() > 0.01:
		var cur_el_dir := ((el_pose0.origin - sh_pos) - arm_axis * (el_pose0.origin - sh_pos).dot(arm_axis)).normalized()
		var des_el_dir := ((pole - sh_pos) - arm_axis * (pole - sh_pos).dot(arm_axis)).normalized()
		if cur_el_dir.length_squared() > 0.01 and des_el_dir.length_squared() > 0.01:
			var pole_dot := clampf(cur_el_dir.dot(des_el_dir), -1.0, 1.0)
			if pole_dot < 0.97:
				var sh_pose := skeleton.get_bone_global_pose(shoulder)
				var pole_q := Quaternion(cur_el_dir, des_el_dir)
				sh_pose.basis = Basis(Quaternion.IDENTITY.slerp(pole_q, 0.30)) * sh_pose.basis
				skeleton.set_bone_global_pose(shoulder, sh_pose)

	# 10-iteration damped CCD with gentle clavicle reach + shoulder/elbow solve landing palm center directly onto knob!
	var palm_offset := Vector3(0.0, 0.044, 0.0)
	for _iteration in 10:
		var joints := [elbow, shoulder]
		if clavicle >= 0 and _iteration < 4:
			joints.append(clavicle)
		for joint in joints:
			var pose := skeleton.get_bone_global_pose(joint)
			var palm := skeleton.get_bone_global_pose(wrist) * palm_offset
			if palm.distance_squared_to(target) < 0.000004:
				break
			var direction := (palm - pose.origin).normalized()
			var desired := (target - pose.origin).normalized()
			if direction.length_squared() > 0.001 and desired.length_squared() > 0.001:
				var damp := 0.22 if joint == clavicle else 0.78
				var step_q := Quaternion.IDENTITY.slerp(Quaternion(direction, desired), damp)
				pose.basis = Basis(step_q) * pose.basis
				skeleton.set_bone_global_pose(joint, pose)

	# Smooth wrist alignment so the left hand's palm faces inward around the crank knob / rod foregrip!
	var wr_pose := skeleton.get_bone_global_pose(wrist)
	var to_target := (target - wr_pose.origin)
	if to_target.length_squared() > 0.0001:
		var cur_fwd := (wr_pose.basis * Vector3(0.0, 1.0, 0.0)).normalized()
		var des_fwd := to_target.normalized()
		var align_q := Quaternion.IDENTITY.slerp(Quaternion(cur_fwd, des_fwd), 0.65)
		wr_pose.basis = (Basis(align_q) * wr_pose.basis).orthonormalized()
		skeleton.set_bone_global_pose(wrist, wr_pose)

	# Physically curl left fingers & opposable thumb around the crank knob / rod foregrip
	if fingers >= 0:
		skeleton.set_bone_pose_rotation(fingers, Quaternion.from_euler(Vector3(0.0, 0.0, finger_curl_rad)))
	if thumb >= 0:
		skeleton.set_bone_pose_rotation(thumb, Quaternion.from_euler(Vector3(0.0, 0.0, -finger_curl_rad * 0.55)))
