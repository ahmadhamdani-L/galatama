extends RefCounted
## One shared vertex-coloured surface per distant seated pose and shirt colour.
## No skeleton, hand IK, line mesh, lights or per-actor materials.

static var _cache := {}
static var _surface: StandardMaterial3D
const SHIRTS := [Color("#1763a2"), Color("#c74835"), Color("#167c70"), Color("#454660")]


static func seated(variant: int, fighting: bool, rod: bool) -> Mesh:
	var key := variant * 4 + int(fighting) * 2 + int(rod)
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shirt: Color = SHIRTS[variant]
	var skin := Color("#bd825c")
	var dark := Color("#202839")
	_segment(st, Vector3(0, 0.44, 0), Vector3(0, 1.00, 0.07), 0.17, 0.21, shirt)
	_segment(st, Vector3(0, 0.98, 0.08), Vector3(0, 1.09, 0.09), 0.075, 0.07, skin)
	_ball(st, Vector3(0, 1.19, 0.10), 0.115, skin)
	_segment(st, Vector3(0, 1.24, 0.10), Vector3(0, 1.32, 0.10), 0.125, 0.095, dark)
	_segment(st, Vector3(0, 1.24, 0.19), Vector3(0, 1.26, 0.19), 0.105, 0.105, dark)
	var hands := Vector3(0, 0.96 if fighting else 0.74, 0.48)
	for side in [-1.0, 1.0]:
		var knee := Vector3(0.16 * side, 0.46, 0.46)
		_segment(st, Vector3(0.1 * side, 0.44, 0), knee, 0.125, 0.09, dark)
		_segment(st, knee, Vector3(0.18 * side, 0.04, 0.57), 0.095, 0.065, dark)
		var elbow := Vector3(0.24 * side, 0.72, 0.23)
		_segment(st, Vector3(0.17 * side, 0.94, 0.08), elbow, 0.09, 0.07, shirt)
		_segment(st, elbow, hands, 0.07, 0.045, skin)
	if rod:
		var tip := hands + Vector3(0, 1.58 if fighting else 0.42, 1.48 if fighting else 2.0)
		_segment(st, hands, tip, 0.024, 0.009, dark)
	if not _surface:
		_surface = StandardMaterial3D.new()
		_surface.vertex_color_use_as_albedo = true
		_surface.vertex_color_is_srgb = true
	st.set_material(_surface)
	_cache[key] = st.commit()
	return _cache[key]


static func _ball(st: SurfaceTool, center: Vector3, radius: float, tint: Color) -> void:
	var sph := SphereMesh.new()
	sph.radius = radius
	sph.height = radius * 2.0
	sph.radial_segments = 10
	sph.rings = 6
	var arrays := sph.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in arrays[Mesh.ARRAY_INDEX]:
		st.set_color(tint)
		st.set_normal(normals[i])
		st.add_vertex(vertices[i] + center)


static func _segment(st: SurfaceTool, a: Vector3, b: Vector3, bottom: float, top: float, tint: Color) -> void:
	var part := CylinderMesh.new()
	part.radial_segments = 10
	part.rings = 0
	part.top_radius = top
	part.bottom_radius = bottom
	part.height = a.distance_to(b)
	var rotation := Basis(Quaternion(Vector3.UP, (b - a).normalized()))
	var arrays := part.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in arrays[Mesh.ARRAY_INDEX]:
		st.set_color(tint)
		st.set_normal(rotation * normals[i])
		st.add_vertex(rotation * vertices[i] + (a + b) * 0.5)
