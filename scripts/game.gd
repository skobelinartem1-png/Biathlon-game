extends Node3D

# BIATHLON RPG — Godot 4.7 playable vertical-slice prototype.
# Controls: WASD skate, Shift sprint, mouse look, RMB aim, LMB shoot, Space prone,
# E interact/leave shooting range, Esc pause.

const TRACK_RADIUS: float = 43.0
const TRACK_WIDTH: float = 8.0
const LANE_COUNT: int = 20
const ATHLETES: Array[Dictionary] = [
    {"name":"Sturla Holm Laegreid","country":"Norway","code":"NOR"},
    {"name":"Philipp Nawrath","country":"Germany","code":"GER"},
    {"name":"Eric Perrot","country":"France","code":"FRA"},
    {"name":"Sebastian Samuelsson","country":"Sweden","code":"SWE"},
    {"name":"Nicola Romanin","country":"Italy","code":"ITA"},
    {"name":"Vitezslav Hornig","country":"Czechia","code":"CZE"},
    {"name":"Tuomas Harjula","country":"Finland","code":"FIN"},
    {"name":"Campbell Wright","country":"USA","code":"USA"},
    {"name":"Niklas Hartweg","country":"Switzerland","code":"SUI"},
    {"name":"Dominik Unterweger","country":"Austria","code":"AUT"},
    {"name":"Jan Gunka","country":"Poland","code":"POL"},
    {"name":"Vitalii Mandzyn","country":"Ukraine","code":"UKR"},
    {"name":"Mark-Markos Kehva","country":"Estonia","code":"EST"},
    {"name":"Andrejs Rastorgujevs","country":"Latvia","code":"LAT"},
    {"name":"Jakov Fak","country":"Slovenia","code":"SLO"},
    {"name":"Thierry Langer","country":"Belgium","code":"BEL"},
    {"name":"Blagoy Todev","country":"Bulgaria","code":"BUL"},
    {"name":"Jakub Borgula","country":"Slovakia","code":"SVK"},
    {"name":"Vytautas Strolia","country":"Lithuania","code":"LTU"},
    {"name":"Vladislav Kireev","country":"Kazakhstan","code":"KAZ"},
    {"name":"Karim Khalili","country":"Russia","code":"RUS"}
]
const COLORS: Array[Color] = [
    Color(0.08,0.28,0.78), Color(0.9,0.12,0.08), Color(0.08,0.55,0.25),
    Color(0.95,0.75,0.08), Color(0.5,0.18,0.65), Color(0.08,0.65,0.72)
]

var ui: CanvasLayer
var ui_root: Control
var world: Node3D
var player: CharacterBody3D
var player_visual: Node3D
var follow_camera: Camera3D
var aim_camera: Camera3D
var rivals: Array[Node3D] = []
var rival_data: Array[Dictionary] = []
var target_meshes: Array[MeshInstance3D] = []
var target_down: Array[bool] = []
var selected_index: int = 20
var race_kind: String = "Спринт"
var race_active: bool = false
var paused: bool = false
var aiming: bool = false
var shooting: bool = false
var prone: bool = false
var elapsed: float = 0.0
var race_clock: float = 0.0
var lap: int = 0
var misses: int = 0
var hits: int = 0
var shots_in_series: int = 0
var series_index: int = 0
var penalty_seconds: float = 0.0
var penalty_lap: bool = false
var speed: float = 0.0
var stamina: float = 100.0
var skill_points: int = 0
var skills: Dictionary = {"Выносливость":0, "Скорость":0, "Точность":0}
var mouse_sensitivity: float = 0.0025
var selected_lane: int = 9
var reticle_position: Vector2 = Vector2(720,405)
var current_screen: String = "main"
var hud: Label
var message_label: Label
var pause_overlay: Control
var shot_result_timer: float = 0.0
var lap_distance: float = 0.0
var last_lap_angle: float = 0.0
var current_stage: int = 0
var race_completed: bool = false

func _ready() -> void:
    randomize()
    _build_world()
    _build_ui()
    _show_main_menu()

func _process(delta: float) -> void:
    if race_active and not paused:
        elapsed += delta
        if penalty_seconds > 0.0:
            penalty_seconds = maxf(0.0, penalty_seconds - delta)
        _update_rivals(delta)
        _update_hud()
        if shot_result_timer > 0.0:
            shot_result_timer -= delta
    if aiming and not paused:
        _update_aim_ui()

func _physics_process(delta: float) -> void:
    if not race_active or paused or aiming or shooting or not is_instance_valid(player):
        return
    _update_player_skating(delta)

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_ESCAPE:
            if race_active:
                _toggle_pause()
        elif event.keycode == KEY_SPACE and race_active and not aiming:
            prone = true
            _set_message("Положение лёжа")
        elif event.keycode == KEY_E and race_active:
            if aiming:
                _leave_aim()
            elif _near_range():
                _enter_aim()
        elif event.keycode == KEY_SHIFT:
            pass
    if event is InputEventMouseButton and race_active and not paused:
        if event.button_index == MOUSE_BUTTON_RIGHT:
            if event.pressed:
                if _near_range():
                    _enter_aim()
            elif aiming:
                _leave_aim()
        elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed and aiming:
            _fire_shot()
        elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
            mouse_sensitivity = clampf(mouse_sensitivity + 0.0002, 0.001, 0.008)
        elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            mouse_sensitivity = clampf(mouse_sensitivity - 0.0002, 0.001, 0.008)
    if event is InputEventMouseMotion and race_active and not paused:
        if aiming:
            reticle_position += event.relative
            reticle_position.x = clampf(reticle_position.x, 100.0, 1340.0)
            reticle_position.y = clampf(reticle_position.y, 100.0, 710.0)
        elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
            player.rotate_y(-event.relative.x * mouse_sensitivity)
            follow_camera.rotate_x(-event.relative.y * mouse_sensitivity)
            follow_camera.rotation.x = clampf(follow_camera.rotation.x, deg_to_rad(-55), deg_to_rad(20))

func _build_world() -> void:
    world = Node3D.new()
    world.name = "World"
    add_child(world)
    var env_node := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    env.sky = Sky.new()
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.72,0.82,0.95)
    env.ambient_light_energy = 0.8
    env_node.environment = env
    world.add_child(env_node)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48,-25,0)
    sun.light_energy = 1.15
    world.add_child(sun)
    _box(world, "Snow", Vector3(0,-0.65,0), Vector3(160,1,160), Color(0.88,0.94,1))
    _build_track()
    _build_start_finish()
    _build_stadium()
    _build_range()
    _build_player()
    _build_rivals()
    _add_tree_line()

func _material(c: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    m.roughness = 0.96
    return m

func _box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, c: Color) -> MeshInstance3D:
    var mesh := BoxMesh.new()
    mesh.size = size
    var inst := MeshInstance3D.new()
    inst.name = node_name
    inst.mesh = mesh
    inst.position = pos
    inst.material_override = _material(c)
    parent.add_child(inst)
    return inst

func _cylinder(parent: Node3D, node_name: String, pos: Vector3, radius: float, height: float, c: Color) -> MeshInstance3D:
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    var inst := MeshInstance3D.new()
    inst.name = node_name
    inst.mesh = mesh
    inst.position = pos
    inst.material_override = _material(c)
    parent.add_child(inst)
    return inst

func _build_track() -> void:
    var mesh := ImmediateMesh.new()
    mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _material(Color(0.76,0.87,0.96)))
    for i in range(257):
        var a := TAU * float(i) / 256.0
        var center := Vector3(cos(a)*TRACK_RADIUS,0.02,sin(a)*TRACK_RADIUS)
        var side := Vector3(cos(a),0,sin(a)) * TRACK_WIDTH * 0.5
        mesh.surface_add_vertex(center-side)
        mesh.surface_add_vertex(center+side)
    mesh.surface_end()
    var track := MeshInstance3D.new()
    track.mesh = mesh
    world.add_child(track)
    for i in range(80):
        var a := TAU * float(i)/80.0
        var p := Vector3(cos(a)*TRACK_RADIUS,0.08,sin(a)*TRACK_RADIUS)
        _box(world,"TrackEdgeMarker",p,Vector3(0.45,0.18,0.45),Color(0.36,0.62,0.78))

func _build_start_finish() -> void:
    _box(world,"START line",Vector3(0,0.1,-TRACK_RADIUS),Vector3(12,0.12,0.4),Color(0.1,0.8,0.35))
    _box(world,"FINISH line",Vector3(0,0.11,-TRACK_RADIUS-1.1),Vector3(12,0.12,0.4),Color(0.9,0.12,0.1))
    _box(world,"START banner",Vector3(0,5,-TRACK_RADIUS),Vector3(12,0.7,0.5),Color(0.05,0.3,0.55))
    _box(world,"FINISH banner",Vector3(0,6,-TRACK_RADIUS-1.1),Vector3(12,0.7,0.5),Color(0.55,0.06,0.08))

func _build_stadium() -> void:
    for side in [-1,1]:
        for row in range(4):
            _box(world,"Grandstand",Vector3(side*53,1.0+row*0.9,-4),Vector3(7,0.7,54),Color(0.25+float(row)*0.06,0.32,0.43))
        for i in range(34):
            var fan := Node3D.new()
            fan.position = Vector3(side*randf_range(49,56),2.1+float(i%4)*0.85,-29+float(i)*1.5)
            world.add_child(fan)
            _box(fan,"Fan body",Vector3.ZERO,Vector3(0.48,0.8,0.42),COLORS[i%COLORS.size()])
            _cylinder(fan,"Fan head",Vector3(0,0.58,0),0.22,0.38,Color(0.85,0.68,0.53))
            if i%6==0:
                _box(fan,"Fan sign",Vector3(0,1.25,0),Vector3(2.1,0.7,0.12),Color(1,0.86,0.12))

func _build_range() -> void:
    _box(world,"Shooting range snow deck",Vector3(0,0.04,57),Vector3(68,0.18,20),Color(0.78,0.88,0.96))
    for lane in range(LANE_COUNT):
        var x := -31.0 + float(lane)*3.25
        _box(world,"Red shooting mat",Vector3(x,0.17,51),Vector3(2.55,0.12,5.5),Color(0.78,0.07,0.09))
        _box(world,"Lane marker",Vector3(x,0.3,54),Vector3(0.08,0.15,8),Color(0.2,0.25,0.32))
        var target := _cylinder(world,"Biathlon target %02d"%lane,Vector3(x,2.1,64),0.62,0.16,Color(0.06,0.07,0.08))
        target.rotation.x = PI/2
        target_meshes.append(target)
        target_down.append(false)
        _box(world,"Target stand",Vector3(x,1.1,64),Vector3(0.12,1.8,0.12),Color(0.25,0.28,0.3))
    _box(world,"Range roof",Vector3(0,7,59),Vector3(68,0.4,16),Color(0.2,0.28,0.38))

func _create_athlete(parent: Node3D, athlete_color: Color, athlete_name: String) -> Node3D:
    var root := Node3D.new()
    root.name = athlete_name
    parent.add_child(root)
    _box(root,"Torso",Vector3(0,1.25,0),Vector3(0.62,0.9,0.34),athlete_color)
    _cylinder(root,"Head",Vector3(0,1.95,0),0.25,0.45,Color(0.84,0.66,0.52))
    _box(root,"Left leg",Vector3(-0.19,0.55,0),Vector3(0.19,0.72,0.22),Color(0.1,0.14,0.22))
    _box(root,"Right leg",Vector3(0.19,0.55,0),Vector3(0.19,0.72,0.22),Color(0.1,0.14,0.22))
    _box(root,"Left ski",Vector3(-0.23,0.08,-0.42),Vector3(0.16,0.12,2.0),Color(0.9,0.08,0.1))
    _box(root,"Right ski",Vector3(0.23,0.08,-0.42),Vector3(0.16,0.12,2.0),Color(0.92,0.92,0.95))
    for side in [-1,1]:
        var pole := _cylinder(root,"Ski pole",Vector3(float(side)*0.52,0.9,-0.15),0.035,1.9,Color(0.12,0.14,0.17))
        pole.rotation.z = deg_to_rad(float(side)*12.0)
        _cylinder(root,"Pole basket",Vector3(float(side)*0.52,0.05,-0.15),0.13,0.06,Color(0.12,0.12,0.13))
    # Rifle carried diagonally across the back: a visual prop, not a functional real-world model.
    var rifle := Node3D.new()
    rifle.name = "RifleOnBack"
    rifle.position = Vector3(0,1.55,0.23)
    rifle.rotation_degrees = Vector3(15,0,-12)
    root.add_child(rifle)
    _box(rifle,"Rifle stock",Vector3(0,0,0),Vector3(0.17,0.18,0.65),Color(0.18,0.12,0.08))
    _box(rifle,"Rifle barrel",Vector3(0,0.08,-0.42),Vector3(0.055,0.055,0.95),Color(0.16,0.18,0.2))
    return root

func _build_player() -> void:
    player = CharacterBody3D.new()
    player.name = "Player"
    player.position = Vector3(0,0.1,-TRACK_RADIUS-5)
    world.add_child(player)
    player_visual = _create_athlete(player,Color(0.1,0.28,0.85),"Selected athlete")
    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.42
    capsule.height = 1.9
    collision.shape = capsule
    collision.position.y = 1.0
    player.add_child(collision)
    follow_camera = Camera3D.new()
    follow_camera.position = Vector3(0,4.0,8.5)
    follow_camera.rotation_degrees = Vector3(-17,0,0)
    follow_camera.current = true
    player.add_child(follow_camera)

func _build_rivals() -> void:
    for i in range(19):
        var index := (i+1)%ATHLETES.size()
        var rival := _create_athlete(world,COLORS[i%COLORS.size()],String(ATHLETES[index]["name"]))
        var angle := TAU*float(i+1)/20.0
        rival.position = Vector3(cos(angle)*TRACK_RADIUS,0.1,sin(angle)*TRACK_RADIUS)
        rival_data.append({
            "angle":angle,
            "pace":randf_range(0.85,1.16),
            "mistake_timer":randf_range(5.0,18.0),
            "mistake_factor":1.0,
            "decision_timer":randf_range(1.0,4.0),
            "lane":i%LANE_COUNT
        })
        rivals.append(rival)

func _add_tree_line() -> void:
    for i in range(42):
        var angle := TAU*float(i)/42.0
        var pos := Vector3(cos(angle)*68,0,sin(angle)*68)
        _cylinder(world,"Tree trunk",pos+Vector3(0,1.2,0),0.38,2.4,Color(0.32,0.2,0.12))
        var crown := _cylinder(world,"Snowy tree crown",pos+Vector3(0,3.0,0),1.25,3.2,Color(0.18,0.38,0.3))
        crown.scale = Vector3(1,1.1,1)

func _build_ui() -> void:
    ui = CanvasLayer.new()
    add_child(ui)
    ui_root = Control.new()
    ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    ui.add_child(ui_root)

func _clear_ui() -> void:
    for child in ui_root.get_children():
        child.queue_free()

func _make_menu_panel(title: String) -> VBoxContainer:
    var panel := VBoxContainer.new()
    panel.anchor_left = 0.5
    panel.anchor_top = 0.5
    panel.anchor_right = 0.5
    panel.anchor_bottom = 0.5
    panel.offset_left = -290
    panel.offset_top = -300
    panel.offset_right = 290
    panel.offset_bottom = 300
    panel.add_theme_constant_override("separation",12)
    ui_root.add_child(panel)
    var heading := Label.new()
    heading.text = title
    heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    heading.add_theme_font_size_override("font_size",34)
    heading.add_theme_color_override("font_color",Color(0.08,0.17,0.27))
    panel.add_child(heading)
    return panel

func _add_button(parent: Control, text: String, action: Callable) -> Button:
    var button := Button.new()
    button.text = text
    button.custom_minimum_size = Vector2(0,44)
    button.pressed.connect(action)
    parent.add_child(button)
    return button

func _show_main_menu() -> void:
    current_screen = "main"
    race_active = false
    paused = false
    aiming = false
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    _clear_ui()
    var panel := _make_menu_panel("BIATHLON RPG")
    var sub := Label.new()
    sub.text = "LOW-POLY WINTER BIATHLON"
    sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    panel.add_child(sub)
    _add_button(panel,"Выбрать спортсмена",Callable(self,"_show_athlete_list"))
    _add_button(panel,"Настройки",Callable(self,"_show_settings"))
    _add_button(panel,"Выход",Callable(self,"_quit_game"))

func _show_athlete_list() -> void:
    current_screen = "athletes"
    _clear_ui()
    var panel := _make_menu_panel("ВЫБОР СПОРТСМЕНА")
    var scroll := ScrollContainer.new()
    scroll.custom_minimum_size = Vector2(560,430)
    panel.add_child(scroll)
    var list := VBoxContainer.new()
    scroll.add_child(list)
    for i in range(ATHLETES.size()):
        var athlete: Dictionary = ATHLETES[i]
        _add_button(list,"%s  —  %s"%[athlete["name"],athlete["country"]],Callable(self,"_select_athlete").bind(i))
    _add_button(panel,"Назад",Callable(self,"_show_main_menu"))

func _select_athlete(index: int) -> void:
    selected_index = index
    _show_athlete_detail()

func _show_athlete_detail() -> void:
    current_screen = "athlete_detail"
    _clear_ui()
    var athlete: Dictionary = ATHLETES[selected_index]
    var panel := _make_menu_panel("СПОРТСМЕН")
    var portrait := ColorRect.new()
    portrait.custom_minimum_size = Vector2(190,130)
    portrait.color = COLORS[selected_index%COLORS.size()]
    portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    panel.add_child(portrait)
    var info := Label.new()
    info.text = "%s\n%s  |  %s"%[athlete["name"],athlete["country"],athlete["code"]]
    info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    info.add_theme_font_size_override("font_size",22)
    panel.add_child(info)
    _add_button(panel,"Продолжить",Callable(self,"_show_competition_menu"))
    _add_button(panel,"Назад",Callable(self,"_show_athlete_list"))

func _show_competition_menu() -> void:
    current_screen = "competition"
    _clear_ui()
    var panel := _make_menu_panel("ВЫБОР СОРЕВНОВАНИЯ")
    for kind in ["Спринт","Индивидуальная гонка","Масс-старт","Гонка преследования","Эстафета","Чемпионат мира","Олимпийские игры","Тренировка"]:
        _add_button(panel,kind,Callable(self,"_start_race").bind(kind))
    _add_button(panel,"Назад",Callable(self,"_show_athlete_detail"))

func _start_race(kind: String) -> void:
    race_kind = kind
    race_active = true
    paused = false
    aiming = false
    shooting = false
    elapsed = 0.0
    race_clock = 0.0
    lap = 0
    misses = 0
    hits = 0
    shots_in_series = 0
    series_index = 0
    penalty_seconds = 0.0
    penalty_lap = false
    stamina = 100.0
    lap_distance = 0.0
    race_completed = false
    current_stage = 0
    player.position = Vector3(0,0.1,-TRACK_RADIUS-5)
    player.rotation = Vector3.ZERO
    player.velocity = Vector3.ZERO
    for i in range(rivals.size()):
        var a := TAU*float(i+1)/20.0
        rivals[i].position = Vector3(cos(a)*TRACK_RADIUS,0.1,sin(a)*TRACK_RADIUS)
        rival_data[i]["angle"] = a
        rival_data[i]["pace"] = randf_range(0.85,1.16)
        rival_data[i]["mistake_factor"] = 1.0
    for i in range(target_down.size()):
        target_down[i] = false
        target_meshes[i].material_override = _material(Color(0.06,0.07,0.08))
    _clear_ui()
    _create_hud()
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    follow_camera.current = true

func _create_hud() -> void:
    hud = Label.new()
    hud.position = Vector2(24,18)
    hud.add_theme_font_size_override("font_size",21)
    hud.add_theme_color_override("font_color",Color(0.04,0.1,0.16))
    ui_root.add_child(hud)
    message_label = Label.new()
    message_label.anchor_left = 0.5
    message_label.anchor_right = 0.5
    message_label.offset_left = -250
    message_label.offset_top = 26
    message_label.offset_right = 250
    message_label.add_theme_font_size_override("font_size",24)
    message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    message_label.add_theme_color_override("font_color",Color(0.8,0.08,0.05))
    ui_root.add_child(message_label)
    var controls := Label.new()
    controls.text = "WASD — коньковый ход  |  Shift — ускорение  |  ПКМ — прицел  |  ЛКМ — выстрел  |  Space — лёжа  |  E — рубеж"
    controls.anchor_top = 1.0
    controls.anchor_bottom = 1.0
    controls.offset_left = 18
    controls.offset_top = -35
    controls.add_theme_color_override("font_color",Color(0.05,0.12,0.2))
    ui_root.add_child(controls)
    _update_hud()

func _update_hud() -> void:
    if not is_instance_valid(hud):
        return
    var athlete: Dictionary = ATHLETES[selected_index]
    hud.text = "%s  |  %s\n%s   Время: %s   Промахи: %d   Круг: %d   Скорость: %d км/ч   Выносливость: %d%%"%[
        athlete["name"],athlete["country"],race_kind,_format_time(elapsed),misses,lap+1,int(speed*3.6),int(stamina)]

func _format_time(value: float) -> String:
    var total := int(value)
    var minutes := total/60
    var seconds := total%60
    var hundredths := int((value-float(total))*100.0)
    return "%02d:%02d.%02d"%[minutes,seconds,hundredths]

func _update_player_skating(delta: float) -> void:
    var x_input := Input.get_action_strength("ui_right")-Input.get_action_strength("ui_left")
    var z_input := Input.get_action_strength("ui_up")-Input.get_action_strength("ui_down")
    if Input.is_key_pressed(KEY_A): x_input = -1.0
    if Input.is_key_pressed(KEY_D): x_input = 1.0
    if Input.is_key_pressed(KEY_W): z_input = 1.0
    if Input.is_key_pressed(KEY_S): z_input = -1.0
    var input_vector := Vector2(x_input,z_input)
    var max_speed := 10.5 + float(skills["Скорость"])*0.35
    var sprinting := Input.is_key_pressed(KEY_SHIFT) and stamina > 1.0
    if sprinting:
        max_speed *= 1.42
        stamina = maxf(0.0,stamina-delta*12.0)
    else:
        stamina = minf(100.0,stamina+delta*5.0)
    if penalty_lap:
        max_speed *= 0.72
    var local_dir := Vector3(input_vector.x,0,-input_vector.y)
    var desired := player.global_transform.basis*local_dir.normalized()
    if input_vector.length()>0.05:
        speed = move_toward(speed,max_speed,delta*8.0)
        player.velocity.x = lerpf(player.velocity.x,desired.x*speed,delta*4.5)
        player.velocity.z = lerpf(player.velocity.z,desired.z*speed,delta*4.5)
        var desired_yaw := atan2(-desired.x,-desired.z)
        player.rotation.y = lerp_angle(player.rotation.y,desired_yaw,delta*5.0)
        # Alternating skate stride animation, exaggerated ski angle and pole swing.
        var stride := sin(elapsed*10.0)*0.18
        player_visual.rotation.z = stride
        player_visual.rotation.x = sin(elapsed*10.0+PI/2.0)*0.04
    else:
        speed = move_toward(speed,0.0,delta*5.0)
        player.velocity.x = move_toward(player.velocity.x,0.0,delta*2.0)
        player.velocity.z = move_toward(player.velocity.z,0.0,delta*2.0)
        player_visual.rotation = player_visual.rotation.lerp(Vector3.ZERO,delta*4.0)
    player.velocity.y = 0.0
    player.move_and_slide()
    lap_distance += Vector2(player.velocity.x,player.velocity.z).length()*delta
    var angle := atan2(player.position.x,player.position.z)
    if lap_distance > TRACK_RADIUS*TAU*0.75 and last_lap_angle < 0.15 and angle >= 0.0:
        lap += 1
        lap_distance = 0.0
        if penalty_lap:
            penalty_lap = false
            _set_message("Штрафной круг завершён")
        if lap >= _laps_for_race():
            _finish_race()
    last_lap_angle = angle

func _laps_for_race() -> int:
    if race_kind=="Тренировка":
        return 2
    if race_kind=="Индивидуальная гонка":
        return 4
    if race_kind=="Масс-старт":
        return 5
    return 3

func _update_rivals(delta: float) -> void:
    for i in range(rivals.size()):
        var data: Dictionary = rival_data[i]
        data["mistake_timer"] = float(data["mistake_timer"])-delta
        data["decision_timer"] = float(data["decision_timer"])-delta
        if float(data["mistake_timer"])<=0.0:
            data["mistake_factor"] = randf_range(0.42,0.72)
            data["mistake_timer"] = randf_range(7.0,20.0)
            data["decision_timer"] = randf_range(1.0,4.0)
        else:
            data["mistake_factor"] = move_toward(float(data["mistake_factor"]),1.0,delta*0.12)
        # Autonomous AI: pace choice, tactical variation, and occasional mistakes.
        if float(data["decision_timer"])<=0.0:
            var stamina_factor := randf_range(0.9,1.08)
            data["pace"] = clampf(float(data["pace"])*stamina_factor,0.75,1.22)
            data["decision_timer"] = randf_range(2.0,6.0)
        var angle := float(data["angle"])+delta*0.095*float(data["pace"])*float(data["mistake_factor"])
        data["angle"] = angle
        rival_data[i] = data
        rivals[i].position = Vector3(cos(angle)*TRACK_RADIUS,0.1,sin(angle)*TRACK_RADIUS)
        rivals[i].rotation.y = -angle
        var visual := rivals[i].get_child(0) as Node3D
        visual.rotation.z = sin(elapsed*9.0+float(i))*0.14

func _near_range() -> bool:
    return player.global_position.distance_to(Vector3(0,0,57)) < 22.0

func _enter_aim() -> void:
    if aiming or not race_active or paused:
        return
    aiming = true
    shooting = true
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    follow_camera.current = false
    aim_camera = Camera3D.new()
    aim_camera.name = "ShootingCamera"
    world.add_child(aim_camera)
    aim_camera.global_position = Vector3(-31.0+float(selected_lane)*3.25,2.0,52.0)
    aim_camera.look_at(Vector3(-31.0+float(selected_lane)*3.25,2.1,64.0),Vector3.UP)
    aim_camera.current = true
    reticle_position = Vector2(720,405)
    _draw_aim_overlay()
    _set_message("Стрельба: %s"%("лёжа" if prone else "стоя"))

func _draw_aim_overlay() -> void:
    var overlay := ColorRect.new()
    overlay.name = "AimBackground"
    overlay.color = Color(0.015,0.02,0.025,0.96)
    overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    ui_root.add_child(overlay)
    overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var title := Label.new()
    title.name = "AimTitle"
    title.text = "РУБЕЖ  |  %s  |  Серия %d/4  |  Выстрел %d/5"%["ЛЁЖА" if prone else "СТОЯ",series_index+1,shots_in_series+1]
    title.position = Vector2(24,20)
    title.add_theme_font_size_override("font_size",22)
    title.add_theme_color_override("font_color",Color.WHITE)
    ui_root.add_child(title)
    var reticle := Label.new()
    reticle.name = "Reticle"
    reticle.text = "⊕"
    reticle.position = reticle_position-Vector2(22,35)
    reticle.add_theme_font_size_override("font_size",52)
    reticle.add_theme_color_override("font_color",Color(0.95,0.96,0.88))
    ui_root.add_child(reticle)
    var help := Label.new()
    help.name = "AimHelp"
    help.text = "Двигай мышь, чтобы навести прицел. ЛКМ — выстрел. ПКМ или E — закончить серию."
    help.position = Vector2(24,760)
    help.add_theme_color_override("font_color",Color.WHITE)
    ui_root.add_child(help)

func _update_aim_ui() -> void:
    var reticle := ui_root.get_node_or_null("Reticle") as Label
    if is_instance_valid(reticle):
        reticle.position = reticle_position-Vector2(22,35)
    var title := ui_root.get_node_or_null("AimTitle") as Label
    if is_instance_valid(title):
        title.text = "РУБЕЖ  |  %s  |  Серия %d/4  |  Выстрел %d/5"%["ЛЁЖА" if prone else "СТОЯ",series_index+1,shots_in_series+1]

func _fire_shot() -> void:
    if not aiming or shots_in_series>=5:
        return
    shots_in_series += 1
    var dx := absf(reticle_position.x-720.0)
    var dy := absf(reticle_position.y-405.0)
    var accuracy_bonus := float(skills["Точность"])*2.5
    var hit := dx < 55.0+accuracy_bonus and dy < 48.0+accuracy_bonus
    if hit:
        hits += 1
        _close_next_target()
        _set_message("ПОПАДАНИЕ")
    else:
        misses += 1
        _set_message("ПРОМАХ")
    if shots_in_series>=5:
        _complete_shooting_series()

func _close_next_target() -> void:
    for i in range(target_down.size()):
        if not target_down[i]:
            target_down[i] = true
            var target := target_meshes[i]
            target.material_override = _material(Color(0.9,0.92,0.96))
            var tween := create_tween()
            tween.tween_property(target,"scale",Vector3(1,0.12,1),0.18)
            break

func _complete_shooting_series() -> void:
    series_index += 1
    shots_in_series = 0
    if race_kind=="Индивидуальная гонка" and misses>0:
        elapsed += 45.0
        _set_message("Штраф +45 секунд за промах")
    elif misses>0:
        penalty_lap = true
        _set_message("Штрафной круг!")
    if series_index>=_series_for_race():
        _leave_aim()
    else:
        prone = series_index%2==0
        _set_message("Серия завершена. Подготовка к следующему рубежу.")

func _series_for_race() -> int:
    if race_kind=="Спринт":
        return 2
    if race_kind=="Индивидуальная гонка" or race_kind=="Масс-старт":
        return 4
    return 2

func _leave_aim() -> void:
    if not aiming:
        return
    aiming = false
    shooting = false
    if is_instance_valid(aim_camera):
        aim_camera.queue_free()
    follow_camera.current = true
    for node_name in ["AimBackground","AimTitle","Reticle","AimHelp"]:
        var node := ui_root.get_node_or_null(node_name)
        if node:
            node.queue_free()
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    if prone:
        prone = false

func _set_message(text: String) -> void:
    if is_instance_valid(message_label):
        message_label.text = text
        shot_result_timer = 2.0

func _toggle_pause() -> void:
    if not race_active:
        return
    if aiming:
        _leave_aim()
    paused = not paused
    if paused:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
        _show_pause_menu()
    else:
        _clear_ui()
        _create_hud()
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _show_pause_menu() -> void:
    current_screen = "pause"
    _clear_ui()
    var panel := _make_menu_panel("ПАУЗА")
    _add_button(panel,"Продолжить",Callable(self,"_toggle_pause"))
    _add_button(panel,"Настройки",Callable(self,"_show_settings"))
    _add_button(panel,"Выйти в главное меню",Callable(self,"_confirm_exit"))

func _confirm_exit() -> void:
    _clear_ui()
    var panel := _make_menu_panel("ВЫХОД")
    var text := Label.new()
    text.text = "Вы точно хотите выйти, вы потеряете прогресс гонки?"
    text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    panel.add_child(text)
    _add_button(panel,"Да, выйти",Callable(self,"_show_main_menu"))
    _add_button(panel,"Отмена",Callable(self,"_show_pause_menu"))

func _show_settings() -> void:
    var previous := current_screen
    current_screen = "settings"
    _clear_ui()
    var panel := _make_menu_panel("НАСТРОЙКИ")
    _add_slider(panel,"Громкость выстрела",0.0,1.0,0.8)
    _add_slider(panel,"Громкость музыки",0.0,1.0,0.4)
    _add_slider(panel,"Чувствительность мыши",0.001,0.008,mouse_sensitivity)
    var note := Label.new()
    note.text = "Управление: WASD, Shift, ПКМ, ЛКМ, Space, E, ESC"
    panel.add_child(note)
    if previous=="pause":
        _add_button(panel,"Назад",Callable(self,"_show_pause_menu"))
    else:
        _add_button(panel,"Назад",Callable(self,"_show_main_menu"))

func _add_slider(parent: Control, caption: String, minimum: float, maximum: float, value: float) -> void:
    var label := Label.new()
    label.text = caption
    parent.add_child(label)
    var slider := HSlider.new()
    slider.min_value = minimum
    slider.max_value = maximum
    slider.value = value
    slider.custom_minimum_size = Vector2(300,24)
    if caption=="Чувствительность мыши":
        slider.value_changed.connect(func(v: float): mouse_sensitivity = v)
    parent.add_child(slider)

func _finish_race() -> void:
    if race_completed:
        return
    race_completed = true
    race_active = false
    paused = false
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    _clear_ui()
    var panel := _make_menu_panel("ФИНИШ!")
    var result := Label.new()
    result.text = "Спортсмен: %s\nДисциплина: %s\nВремя: %s\nПопадания: %d\nПромахи: %d\nОчки навыков: %d"%[
        ATHLETES[selected_index]["name"],race_kind,_format_time(elapsed),hits,misses,skill_points]
    result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    panel.add_child(result)
    _add_button(panel,"Развитие спортсмена",Callable(self,"_show_upgrades"))
    _add_button(panel,"Главное меню",Callable(self,"_show_main_menu"))

func _show_upgrades() -> void:
    current_screen = "upgrades"
    _clear_ui()
    var panel := _make_menu_panel("РАЗВИТИЕ СПОРТСМЕНА")
    var row := HBoxContainer.new()
    row.add_theme_constant_override("separation",20)
    panel.add_child(row)
    for skill_name in ["Выносливость","Скорость","Точность"]:
        var column := VBoxContainer.new()
        row.add_child(column)
        var label := Label.new()
        label.text = skill_name
        label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        column.add_child(label)
        var level := Label.new()
        level.text = "Уровень %d"%int(skills[skill_name])
        column.add_child(level)
        var button := Button.new()
        button.text = "+1"
        button.pressed.connect(func():
            skills[skill_name] = int(skills[skill_name])+1
            level.text = "Уровень %d"%int(skills[skill_name])
        )
        column.add_child(button)
    _add_button(panel,"В главное меню",Callable(self,"_show_main_menu"))

func _quit_game() -> void:
    get_tree().quit()
