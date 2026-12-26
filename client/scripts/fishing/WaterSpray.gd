extends CPUParticles3D

func configure(continuous: bool) -> void:
	emitting = false
	one_shot = not continuous
	amount = 28 if continuous else 18
	lifetime = 0.56
	explosiveness = 0.08 if continuous else 0.93
	direction = Vector3(0,1,0.5 if continuous else 0.0)
	spread = 44
	initial_velocity_min = 1.0
	initial_velocity_max = 2.9
	gravity = Vector3(0,-7,0)
	scale_amount_min = 0.55
	scale_amount_max = 1.5
	var sprite := GradientTexture2D.new()
	sprite.fill = GradientTexture2D.FILL_RADIAL
	sprite.fill_from = Vector2(0.5,0.5)
	sprite.fill_to = Vector2(1,0.5)
	sprite.gradient = Gradient.new()
	sprite.gradient.colors = PackedColorArray([Color("#e5f7f4ce"),Color("#c5e5df00")])
	var foam := StandardMaterial3D.new()
	foam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	foam.albedo_texture = sprite
	var sheet := QuadMesh.new()
	sheet.size = Vector2(0.048,0.096)
	sheet.material = foam
	mesh = sheet
	emitting = continuous
