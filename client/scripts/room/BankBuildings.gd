extends Node3D

# Group the roof tiles, beams and windows into one instanced draw per material.
var batches := {}

func part(color: Color, pos: Vector3, dimensions: Vector3, angle := 0.0) -> void:
	if not batches.has(color):
		batches[color] = []
	var axes := Basis(Vector3.RIGHT, angle) * Basis.from_scale(dimensions)
	batches[color].append(Transform3D(axes, pos))

func rebuild(pond: String) -> void:
	for child in get_children():
		child.queue_free()
	var style: Array = {
		"pond_subang": [4, 4.6, 0.48, "#865536", "#d49b55"],
		"pond_bogor_vip": [3, 6.6, 0.40, "#533934", "#ede1c3"],
		"pond_cikole": [6, 4.9, 0.69, "#284338", "#ac754c"],
		"pond_bekasi": [5, 6.2, 0.13, "#25334f", "#adbbca"],
	}.get(pond, [7, 4.4, 0.27, "#9e412c", "#dec09b"])
	var count: int = style[0]
	var height: float = style[1]
	var pitch: float = style[2]
	var roof := Color(style[3])
	var wall := Color(style[4])
	var timber := Color("#422c23")
	var glass := Color("#233941")
	var span := 54.0 / count
	for bank in [-1, 1]:
		for i in count:
			var x := -27.0 + (i + 0.5) * span
			var z: float = bank * 23.4
			var h := height + (0.6 if i % 2 == 0 else 0.0)
			part(wall, Vector3(x,h/2,z), Vector3(span-1.4,h,4.2))
			for side in [-1,1]:
				var edge := Vector3(x,h+1.5*tan(pitch),z+side*1.5)
				part(roof, edge, Vector3(span-0.55,0.22,3.1/cos(pitch)), side*pitch)
				part(timber, Vector3(x,h,z+side*3), Vector3(span-0.5,0.24,0.14))
			part(roof.lightened(0.15), Vector3(x,h+3*tan(pitch),z), Vector3(span-0.45,0.23,0.32))
			var front: float = z - bank * 2.2
			var bay := i % 3
			if bay == 0:
				# Open serving hatch, tiled counter and a striped warung canopy.
				part(timber, Vector3(x, 2.15, front), Vector3(span - 2.3, 1.9, 0.16))
				part(wall.lightened(0.22), Vector3(x, 1.22, front - bank * 0.32), Vector3(span - 2, 0.18, 0.86))
				for stripe in 7:
					var width := (span - 1.9) / 7.0
					var canvas := roof if stripe % 2 == 0 else Color("#ddca9f")
					part(canvas, Vector3(x + (stripe - 3) * width, 3.35, front - bank * 0.66), Vector3(width, 0.12, 1.55), -bank * 0.19)
			elif bay == 1:
				# Raised timber veranda with a shaded doorway and waist-high rail.
				part(timber, Vector3(x, 1.45, front), Vector3(1.25, 2.9, 0.16))
				part(timber, Vector3(x, 1.05, front - bank * 0.8), Vector3(span - 2.0, 0.13, 0.13))
				for spindle in 8:
					part(timber, Vector3(x + (spindle - 3.5) * (span - 2.2) / 7, 0.53, front - bank * 0.8), Vector3(0.09, 1.06, 0.09))
			for j in range(1, int(span)-1):
				var px := x - (int(span)-1)*0.5 + j
				if bay == 0 or (bay == 1 and absf(px - x) < 1.2):
					continue
				part(glass, Vector3(px, h-1.22, z-bank*2.13), Vector3(0.89,1.66,0.08))
				part(timber, Vector3(px, h-1.0,z-bank*2.2),Vector3(1,0.09,0.13))
			for side in [-1,1]:
				part(timber,Vector3(x+side*(span/2-0.8), h/2,z-bank*2.7),Vector3(0.17,h,0.18))
	var PBRLib := preload("res://scripts/rendering/PBRMaterialLibrary.gd")
	for color in batches:
		var box := BoxMesh.new()
		box.size = Vector3.ONE
		if color == roof:
			box.material = PBRLib.get_pbr_mat("roof", color.lightened(0.38), Vector3(0.38, 0.38, 0.38), 0.64, 0.16, 1.30, true, true)
		elif color == wall:
			box.material = PBRLib.get_pbr_mat("concrete", color.lightened(0.14), Vector3(0.32, 0.32, 0.32), 0.88, 0.0, 0.95, true, true)
		elif color == timber:
			box.material = PBRLib.get_pbr_mat("wood", Color(0.72, 0.58, 0.44), Vector3(0.55, 0.55, 0.55), 0.84, 0.0, 1.15, true, true)
		else:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = color
			mat.roughness = 0.24 if color == glass else 0.72
			mat.metallic = 0.35 if color == glass else 0.0
			box.material = mat
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.mesh = box
		mesh.instance_count = batches[color].size()
		for i in mesh.instance_count:
			mesh.set_instance_transform(i,batches[color][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mesh
		add_child(node)
	batches.clear()
