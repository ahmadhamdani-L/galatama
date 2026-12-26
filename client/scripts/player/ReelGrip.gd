extends SkeletonModifier3D

# Work in the skeleton's coordinates so remote anglers use the same grip at any heading.
var rod_transform: Transform3D
var knob := Vector3.ZERO
var grip: int
var shoulder: int
var elbow: int
var wrist: int

func _ready() -> void:
	var skeleton := get_skeleton()
	grip = skeleton.find_bone("RodGrip")
	shoulder = skeleton.find_bone("UpperArm.L")
	elbow = skeleton.find_bone("ForeArm.L")
	wrist = skeleton.find_bone("Hand.L")

func _process_modification() -> void:
	var skeleton := get_skeleton()
	var target := skeleton.get_bone_global_pose(grip) * (rod_transform * knob)
	# Aim the palm, allowing the elbow to retain its animated bend.
	for iteration in 5:
		for joint in [elbow, shoulder]:
			var pose := skeleton.get_bone_global_pose(joint)
			var palm := skeleton.get_bone_global_pose(wrist) * Vector3(0, 0.052, 0)
			if palm.distance_squared_to(target) < 0.000016:
				return
			var direction := (palm - pose.origin).normalized()
			var desired := (target - pose.origin).normalized()
			pose.basis = Basis(Quaternion(direction, desired)) * pose.basis
			skeleton.set_bone_global_pose(joint, pose)
