extends Node3D
# Dust Trail: offline, single-race prototype for Godot 4.
const LENGTH = 420.0
const START = 12.0
var car: Node3D
var body: Node3D
var camera: Camera3D
var wheels: Array[Node3D] = []
var wheel_meshes: Array[Node3D] = []
var speed := 0.0
var heading := 0.0
var distance := 0.0
var elapsed := 0.0
var racing := false
var finished := false
var steer := 0.0
var gas := false
var brake := false
var left := false
var right := false
var motion_blur := false
var blur_rect: ColorRect
var cam_base := Vector3.ZERO
var cam_initialized := false
var dust: GPUParticles3D
var hud: Label
var overlay: ColorRect
var title: Label
var start_button: Button
var blur_button: Button
var touch_actions := {}
var ruts := {}
var last_rut := -1
var wheel_offsets = [Vector3(-0.86,0,1.25),Vector3(0.86,0,1.25),Vector3(-0.86,0,-1.25),Vector3(0.86,0,-1.25)]
var spring_vel = [0.0,0.0,0.0,0.0]
var spring_pos = [0.0,0.0,0.0,0.0]
var terrain_mesh: ArrayMesh
var terrain_node: MeshInstance3D
var terrain_mat: ShaderMaterial
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var ui: CanvasLayer

func road_x(z: float) -> float:
	return 5.0 * sin(z * 0.027)

func ground(x: float, z: float) -> float:
	var d = abs(x-road_x(z))
	var shoulder = smoothstep(5.0, 18.0, d)
	var base = 0.65*sin(z*0.045) + 0.28*sin(z*0.11)
	var hills = (2.0 + 2.0*noise.get_noise_2d(x*0.7,z*0.7)) * shoulder
	var mountains = smoothstep(18.0,75.0,d) * (14.0 + 15.0*noise.get_noise_2d(x*0.35,z*0.35))
	return base + hills + mountains + 0.09*detail.get_noise_2d(x*2.0,z*2.0)

func _ready():
	rng.seed = 117
	noise.seed = 71
	noise.frequency = 0.035
	detail.seed = 23
	detail.frequency = 0.18
	setup_world()
	build_terrain()
	build_scenery()
	build_car()
	build_ui()
	reset_race()

func setup_world():
	var env = WorldEnvironment.new()
	var e = Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	var sm = ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.19,0.36,0.56)
	sm.sky_horizon_color = Color(0.94,0.73,0.49)
	sm.ground_horizon_color = Color(0.85,0.66,0.48)
	sm.sun_angle_max = 14.0
	sky.sky_material = sm
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.75
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.05
	e.fog_enabled = true
	e.fog_light_color = Color(0.78,0.66,0.53)
	e.fog_density = 0.004
	env.environment = e
	add_child(env)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38,-32,0)
	sun.light_color = Color(1.0,0.83,0.64)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 75
	add_child(sun)
	camera = Camera3D.new()
	camera.fov = 65
	camera.near = 0.15
	camera.far = 260
	add_child(camera)
	camera.current = true

func make_noise_texture(kind: int) -> NoiseTexture2D:
	var n = FastNoiseLite.new()
	n.seed = 90 + kind
	n.frequency = 0.055 if kind == 0 else 0.11
	n.fractal_octaves = 4
	var t = NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.noise = n
	if kind == 1:
		t.as_normal_map = true
		t.bump_strength = 3.0
	return t

func build_terrain():
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = preload("res://ground.gdshader")
	terrain_mat.set_shader_parameter("grain", make_noise_texture(0))
	terrain_mat.set_shader_parameter("normals", make_noise_texture(1))
	terrain_mat.set_shader_parameter("rough", make_noise_texture(2))
	terrain_node = MeshInstance3D.new()
	add_child(terrain_node)
	rebuild_terrain()

func rebuild_terrain():
	# Dense near the course; outer slopes use wider spacing.
	var xs: Array[float] = []
	for x in range(-100,-20,4): xs.append(float(x))
	for x in range(-20,21): xs.append(float(x))
	for x in range(24,101,4): xs.append(float(x))
	var verts = PackedVector3Array()
	var uv = PackedVector2Array()
	var indices = PackedInt32Array()
	var count = xs.size()
	var rows = 251
	for j in range(rows):
		var z = -20.0 + j*2.0
		for x in xs:
			var h = ground(x,z)
			var key = str(roundi(x))+":"+str(roundi(z))
			h -= float(ruts.get(key,0.0))
			verts.append(Vector3(x,h,-z))
			uv.append(Vector2(x*0.1,z*0.1))
	for j in range(rows-1):
		for i in range(count-1):
			var a = j*count+i
			indices.append_array(PackedInt32Array([a,a+count,a+1,a+1,a+count,a+count+1]))
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var st = SurfaceTool.new()
	st.create_from_arrays(arrays,Mesh.PRIMITIVE_TRIANGLES)
	st.generate_normals()
	terrain_mesh = st.commit()
	terrain_node.mesh = terrain_mesh
	terrain_node.material_override = terrain_mat

func material(c: Color, rough := 0.8) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m = MeshInstance3D.new()
	var b = BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m

func build_scenery():
	var rock = material(Color(0.32,0.25,0.19))
	var rockmesh = SphereMesh.new()
	rockmesh.radius = 1
	rockmesh.height = 1.5
	rockmesh.radial_segments = 7
	rockmesh.rings = 4
	for i in range(220):
		var z = rng.randf_range(-8,LENGTH+20)
		var side = -1 if rng.randf()<0.5 else 1
		var x = road_x(z)+side*rng.randf_range(8.5,48)
		var m = MeshInstance3D.new()
		m.mesh = rockmesh
		m.material_override = rock
		m.position = Vector3(x,ground(x,z),-z)
		var s = rng.randf_range(0.3,1.7)
		m.scale = Vector3(s*rng.randf_range(0.8,1.6),s,s)
		m.rotation.y = rng.randf_range(0,6.28)
		add_child(m)
	var post = material(Color(0.82,0.75,0.59))
	var stripe = material(Color(0.8,0.28,0.06))
	for z in range(0,430,18):
		for side in [-1,1]:
			var x = road_x(z)+side*6.0
			var y = ground(x,z)
			box(self,Vector3(0.16,1.1,0.16),Vector3(x,y+0.55,-z),post)
			box(self,Vector3(0.19,0.22,0.19),Vector3(x,y+0.85,-z),stripe)
	var z = LENGTH
	var x = road_x(z)
	var y = ground(x,z)
	box(self,Vector3(0.35,5,0.35),Vector3(x-5,y+2.5,-z),post)
	box(self,Vector3(0.35,5,0.35),Vector3(x+5,y+2.5,-z),post)
	box(self,Vector3(10.4,0.65,0.35),Vector3(x,y+4.8,-z),stripe)

func build_car():
	car = Node3D.new()
	add_child(car)
	body = Node3D.new()
	car.add_child(body)
	var paint = material(Color(0.77,0.19,0.055),0.32)
	var dark = material(Color(0.035,0.043,0.048),0.62)
	var glass = material(Color(0.12,0.23,0.27),0.18)
	var metal = material(Color(0.45,0.47,0.46),0.32)
	var lamp = material(Color(0.95,0.86,0.65),0.3)
	box(body,Vector3(1.65,0.45,3.5),Vector3(0,0.82,0),paint)
	box(body,Vector3(1.55,0.24,1.15),Vector3(0,1.14,-1.15),paint)
	box(body,Vector3(1.48,0.68,1.48),Vector3(0,1.38,0.15),glass)
	box(body,Vector3(1.57,0.12,1.58),Vector3(0,1.76,0.15),paint)
	box(body,Vector3(1.7,0.22,0.85),Vector3(0,1.12,1.28),dark)
	box(body,Vector3(1.8,0.18,0.18),Vector3(0,0.69,1.8),metal)
	box(body,Vector3(1.8,0.18,0.18),Vector3(0,0.69,-1.8),metal)
	for x in [-0.55,0.55]:
		box(body,Vector3(0.35,0.18,0.05),Vector3(x,0.99,-1.78),lamp)
		box(body,Vector3(0.26,0.16,0.05),Vector3(x,0.99,1.78),paint)
	for off in wheel_offsets:
		var pivot = Node3D.new()
		car.add_child(pivot)
		pivot.position = off + Vector3(0,0.48,0)
		wheels.append(pivot)
		var spin = Node3D.new()
		pivot.add_child(spin)
		wheel_meshes.append(spin)
		var tire = MeshInstance3D.new()
		var cyl = CylinderMesh.new()
		cyl.top_radius = 0.43
		cyl.bottom_radius = 0.43
		cyl.height = 0.31
		cyl.radial_segments = 16
		tire.mesh = cyl
		tire.material_override = dark
		tire.rotation.z = PI/2
		spin.add_child(tire)
		var hub = MeshInstance3D.new()
		var hc = CylinderMesh.new()
		hc.top_radius = 0.22
		hc.bottom_radius = 0.22
		hc.height = 0.325
		hub.mesh = hc
		hub.material_override = metal
		hub.rotation.z = PI/2
		spin.add_child(hub)
	dust = GPUParticles3D.new()
	dust.amount = 100
	dust.lifetime = 1.5
	dust.local_coords = false
	dust.position = Vector3(0,0.35,1.7)
	var pm = ParticleProcessMaterial.new()
	pm.direction = Vector3(0,0.6,1)
	pm.spread = 35
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 3.0
	pm.gravity = Vector3(0,-0.6,0)
	pm.scale_min = 0.25
	pm.scale_max = 0.9
	dust.process_material = pm
	var puff = SphereMesh.new()
	puff.radius = 0.15
	puff.height = 0.3
	var dm = material(Color(0.61,0.46,0.30,0.45))
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.material = dm
	dust.draw_pass_1 = puff
	car.add_child(dust)
	dust.emitting = false

func reset_race():
	distance = START
	speed = 0
	heading = 0
	steer = 0
	elapsed = 0
	finished = false
	racing = false
	gas = false
	brake = false
	left = false
	right = false
	touch_actions.clear()
	for i in range(4):
		spring_pos[i] = 0.0
		spring_vel[i] = 0.0
	if ruts.size()>0:
		ruts.clear()
		rebuild_terrain()
	last_rut = -1
	car.position = Vector3(road_x(distance),ground(road_x(distance),distance)+0.05,-distance)
	car.rotation = Vector3.ZERO
	body.rotation = Vector3.ZERO
	cam_initialized = false
	dust.emitting = false
	update_camera(1.0)
	overlay.visible = true
	title.text = "DUST TRAIL  /  3D"
	start_button.text = "START RACE"

func start_race():
	if finished:
		reset_race()
	racing = true
	overlay.visible = false

func _physics_process(dt):
	if not is_instance_valid(car): return
	if not racing:
		update_camera(dt)
		return
	elapsed += dt
	var accel = gas or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var braking = brake or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	var target = float(right or Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))-float(left or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	steer = move_toward(steer,target,dt*3.0)
	if accel: speed += 8.0*dt
	else: speed = move_toward(speed,0,1.4*dt)
	if braking: speed = move_toward(speed,0,15.0*dt)
	var z = -car.position.z
	var offroad = abs(car.position.x-road_x(z))>5.5
	if offroad: speed = move_toward(speed,0,3.5*dt)
	speed = clampf(speed,0,27 if not offroad else 13)
	heading -= steer*speed*0.043*dt
	var forward = Vector3(-sin(heading),0,-cos(heading))
	car.position += forward*speed*dt
	car.rotation.y = heading
	z = -car.position.z
	var h = ground(car.position.x,z)
	car.position.y = lerpf(car.position.y,h,1.0-exp(-dt*8.0))
	var front = 0.0
	var back = 0.0
	var l = 0.0
	var r = 0.0
	for i in range(4):
		var off = wheel_offsets[i]
		var world = car.to_global(off)
		var wh = ground(world.x,-world.z)-car.position.y
		var desired = clampf(wh,-0.28,0.28)
		var force = (desired-spring_pos[i])*65.0-spring_vel[i]*12.0
		spring_vel[i] += force*dt
		spring_pos[i] += spring_vel[i]*dt
		wheels[i].position.y = 0.43+spring_pos[i]
		wheels[i].rotation.y = -steer*0.35 if i>=2 else 0
		wheel_meshes[i].rotation.x -= speed*dt/0.43
		if i>=2: front += spring_pos[i]
		else: back += spring_pos[i]
		if i%2==0: l += spring_pos[i]
		else: r += spring_pos[i]
	body.rotation.x = lerpf(body.rotation.x,(back-front)*0.14,dt*6)
	body.rotation.z = lerpf(body.rotation.z,(r-l)*0.12-steer*speed*0.002,dt*6)
	dust.emitting = speed>3
	dust.amount_ratio = clampf(speed/22.0,0.1,1)
	if motion_blur:
		(blur_rect.material as ShaderMaterial).set_shader_parameter("strength",speed/27.0*0.018)
	# Small wheel ruts are visual depressions, rebuilt infrequently.
	if speed>8 and int(z/12)!=last_rut:
		last_rut = int(z/12)
		for off in wheel_offsets:
			var w = car.to_global(off)
			ruts[str(roundi(w.x))+":"+str(roundi(-w.z))] = 0.08
		rebuild_terrain()
	update_camera(dt)
	distance = z
	hud.text = "%03d km/h   |   %02d:%02d   |   %d / %d m" % [int(speed*3.6),int(elapsed)/60,int(elapsed)%60,int(clampf(z-START,0,LENGTH-START)),int(LENGTH-START)]
	if z>=LENGTH:
		racing = false
		finished = true
		dust.emitting = false
		title.text = "FINISH  /  %.1f s" % elapsed
		start_button.text = "RACE AGAIN"
		overlay.visible = true
	if z < -15 or abs(car.position.x)>65:
		reset_race()

func update_camera(dt):
	var forward = Vector3(-sin(heading),0,-cos(heading))
	var target = car.position-forward*6.4+Vector3(0,3.1,0)
	if not cam_initialized:
		cam_base = target
		cam_initialized = true
	else:
		cam_base = cam_base.lerp(target,1.0-exp(-dt*5))
	camera.position = cam_base
	camera.look_at(car.position+forward*3+Vector3(0,0.95,0),Vector3.UP)
	camera.fov = lerpf(camera.fov,65+speed*0.35,dt*3)

func build_ui():
	var post = CanvasLayer.new()
	post.layer = 0
	add_child(post)
	blur_rect = ColorRect.new()
	blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blur_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bm = ShaderMaterial.new()
	bm.shader = preload("res://blur.gdshader")
	blur_rect.material = bm
	blur_rect.visible = false
	post.add_child(blur_rect)
	ui = CanvasLayer.new()
	ui.layer = 1
	add_child(ui)
	hud = Label.new()
	hud.position = Vector2(24,16)
	hud.add_theme_font_size_override("font_size",28)
	hud.add_theme_color_override("font_outline_color",Color.BLACK)
	hud.add_theme_constant_override("outline_size",5)
	ui.add_child(hud)
	hud.text = "DUST TRAIL  |  OFFLINE"
	make_control("◀",Vector2(30,590),"left")
	make_control("▶",Vector2(145,590),"right")
	make_control("BRAKE",Vector2(1010,590),"brake")
	make_control("GAS",Vector2(1130,590),"gas")
	var reset = Button.new()
	reset.text = "RESET"
	reset.position = Vector2(1150,12)
	reset.size = Vector2(105,45)
	reset.pressed.connect(reset_race)
	ui.add_child(reset)
	var blur = Button.new()
	blur.text = "BLUR OFF"
	blur.position = Vector2(1010,12)
	blur.size = Vector2(125,45)
	blur.pressed.connect(toggle_blur.bind(blur))
	ui.add_child(blur)
	overlay = ColorRect.new()
	overlay.color = Color(0.035,0.045,0.05,0.82)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(overlay)
	title = Label.new()
	title.text = "DUST TRAIL / 3D"
	title.add_theme_font_size_override("font_size",52)
	title.position = Vector2(400,210)
	overlay.add_child(title)
	start_button = Button.new()
	start_button.text = "START RACE"
	start_button.position = Vector2(490,340)
	start_button.size = Vector2(300,65)
	start_button.pressed.connect(start_race)
	overlay.add_child(start_button)
	var info = Label.new()
	info.text = "OFF-ROAD  •  SINGLE RACE  •  408 m"
	info.position = Vector2(420,430)
	info.add_theme_font_size_override("font_size",22)
	overlay.add_child(info)

func make_control(label: String, pos: Vector2, action: String):
	var b = Button.new()
	b.text = label
	b.position = pos
	b.size = Vector2(100,90)
	b.focus_mode = Control.FOCUS_NONE
	b.modulate = Color(1,1,1,0.85)
	b.button_down.connect(set_action.bind(action,true))
	b.button_up.connect(set_action.bind(action,false))
	ui.add_child(b)

func set_action(action: String, value: bool):
	match action:
		"left": left = value
		"right": right = value
		"gas": gas = value
		"brake": brake = value

func toggle_blur(button: Button):
	motion_blur = not motion_blur
	blur_rect.visible = motion_blur
	button.text = "BLUR ON" if motion_blur else "BLUR OFF"
