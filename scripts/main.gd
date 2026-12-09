extends Node3D

const ATHLETES = [
	{"country":"Норвегия", "name":"Стур Холм Легранд", "flag":"🇳🇴"},
	{"country":"Германия", "name":"Филипп Навер", "flag":"🇩🇪"},
	{"country":"Франция", "name":"Эрик Перрон", "flag":"🇫🇷"},
	{"country":"Швеция", "name":"Себастьян Самуэльсен", "flag":"🇸🇪"},
	{"country":"Италия", "name":"Николо Романини", "flag":"🇮🇹"},
	{"country":"Чехия", "name":"Витез Горник", "flag":"🇨🇿"},
	{"country":"Финляндия", "name":"Туомас Харью", "flag":"🇫🇮"},
	{"country":"США", "name":"Кэмпбелл Райтон", "flag":"🇺🇸"},
	{"country":"Швейцария", "name":"Никлас Хартман", "flag":"🇨🇭"},
	{"country":"Австрия", "name":"Доминик Унтерберг", "flag":"🇦🇹"},
	{"country":"Польша", "name":"Ян Гунек", "flag":"🇵🇱"},
	{"country":"Украина", "name":"Виталий Мандзин", "flag":"🇺🇦"},
	{"country":"Эстония", "name":"Марк-Маркус Кехвар", "flag":"🇪🇪"},
	{"country":"Латвия", "name":"Андрей Растор", "flag":"🇱🇻"},
	{"country":"Словения", "name":"Яков Факар", "flag":"🇸🇮"},
	{"country":"Бельгия", "name":"Тьерри Ланже", "flag":"🇧🇪"},
	{"country":"Болгария", "name":"Благой Тодеван", "flag":"🇧🇬"},
	{"country":"Словакия", "name":"Якуб Боргул", "flag":"🇸🇰"},
	{"country":"Литва", "name":"Витаутас Стролис", "flag":"🇱🇹"},
	{"country":"Казахстан", "name":"Владислав Киреев", "flag":"🇰🇿"},
	{"country":"Россия", "name":"Карим Халлин", "flag":"🇷🇺"}
]

var selected_athlete := 0
var race_type := "Спринт"
var event_type := "Тренировка"
var screen := "menu"
var stamina := 100.0
var speed_skill := 1
var stamina_skill := 1
var accuracy_skill := 1
var skill_points := 0
var race_time := 0.0
var race_started := false
var race_finished := false
var range_index := 0
var at_range := false
var shots_left := 5
var hits := 0
var misses := 0
var penalty_seconds := 0.0
var penalty_laps := 0
var distance_progress := 0.0
var lap_progress := 0.0
var is_prone := false
var is_aiming := false
var sprinting := false
var sound_on := true
var shooting_stand := 1
var bots: Array[Dictionary] = []
var save_path := "user://biathlon_save.json"

var world_root: Node3D
var player: CharacterBody3D
var camera_pivot: Node3D
var camera: Camera3D
var hud: CanvasLayer
var menu_panel: PanelContainer
var status_label: Label
var aim_label: Label
var stamina_bar: ProgressBar
var athlete_label: Label
var race_label: Label
var timer_label: Label
var targets: Array[MeshInstance3D] = []
var target_hits: Array[bool] = []
var ui_root: Control

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_world()
	_build_ui()
	_show_main_menu()
	_load_game()

func _process(delta: float) -> void:
	if race_started and not race_finished:
		race_time += delta
		_update_race(delta)
		_update_hud()
	if camera_pivot and player:
		camera_pivot.global_position = player.global_position + Vector3(0, 1.25, 0)

func _physics_process(delta: float) -> void:
	if not player or not race_started or race_finished:
		return
	var input_dir := Vector3.ZERO
	if not is_prone:
		if Input.is_key_pressed(KEY_W): input_dir.z -= 1
		if Input.is_key_pressed(KEY_S): input_dir.z += 1
		if Input.is_key_pressed(KEY_A): input_dir.x -= 1
		if Input.is_key_pressed(KEY_D): input_dir.x += 1
	input_dir = input_dir.normalized()
	var max_speed := 5.2 + float(speed_skill - 1) * 0.45
	if sprinting and stamina > 2.0 and not is_prone:
		max_speed *= 1.65
		stamina = maxf(0.0, stamina - 17.0 * delta)
	else:
		stamina = minf(100.0, stamina + (5.0 + float(stamina_skill)) * delta)
	if is_prone: max_speed *= 0.0
	var move := input_dir * max_speed
	player.velocity.x = move.x
	player.velocity.z = move.z
	player.move_and_slide()
	if input_dir.length() > 0.1:
		player.rotation.y = lerp_angle(player.rotation.y, atan2(-input_dir.x, -input_dir.z), delta * 9.0)
	if camera:
		var zoom_speed := 8.0
		if Input.is_key_pressed(KEY_CTRL): camera.position.z = lerpf(camera.position.z, 7.0, delta * zoom_speed)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_camera_zoom(-1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_camera_zoom(1.0)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			is_aiming = true
			_update_aim_ui()
		elif event.button_index == MOUSE_BUTTON_LEFT and race_started and not race_finished:
			_fire_shot()
	if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		is_aiming = false
		_update_aim_ui()
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE and race_started and not race_finished:
			is_prone = not is_prone
			_update_aim_ui()
		elif event.keycode == KEY_SHIFT:
			sprinting = true
	if event is InputEventKey and not event.pressed and event.keycode == KEY_SHIFT:
		sprinting = false

func _build_world() -> void:
	world_root = Node3D.new()
	world_root.name = "WinterWorld"
	add_child(world_root)
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.82, 0.92)
	environment.ambient_light_energy = 0.8
	env.environment = environment
	world_root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 1.3
	world_root.add_child(sun)
	_add_box(world_root, Vector3(0, -0.5, 0), Vector3(180, 1, 180), Color("e8f3fa"))
	_add_track()
	_add_trees()
	_add_range()
	player = CharacterBody3D.new()
	player.name = "PlayerSkier"
	player.position = Vector3(0, 0.15, 16)
	world_root.add_child(player)
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.38
	capsule.height = 1.65
	body.mesh = capsule
	body.position.y = 0.82
	body.material_override = _mat(Color("2366a8"))
	player.add_child(body)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.24
	head.mesh = sphere
	head.position = Vector3(0, 1.78, 0)
	head.material_override = _mat(Color("e2b995"))
	player.add_child(head)
	camera_pivot = Node3D.new()
	world_root.add_child(camera_pivot)
	camera = Camera3D.new()
	camera.position = Vector3(0, 4.5, 9.5)
	camera.rotation_degrees = Vector3(-17, 0, 0)
	camera.current = true
	camera_pivot.add_child(camera)

func _add_track() -> void:
	for i in range(32):
		var angle := TAU * float(i) / 32.0
		var p := Vector3(sin(angle) * 22.0, 0.015, cos(angle) * 22.0)
		_add_box(world_root, p, Vector3(4.5, 0.025, 5.5), Color("d5e6f0"))
	_add_box(world_root, Vector3(0, 0.03, 0), Vector3(14, 0.08, 12), Color("d9e8ef"))
	_add_box(world_root, Vector3(0, 0.08, -12), Vector3(18, 0.16, 5), Color("b9cbd5"))
	_add_text_3d("СТАРТ / ФИНИШ", Vector3(0, 0.4, -15), 1.0, Color("17344b"))

func _add_trees() -> void:
	for i in range(54):
		var angle := float(i) * 2.399
		var radius := 31.0 + float(i % 7) * 5.0
		var pos := Vector3(cos(angle) * radius, 0, sin(angle) * radius)
		var trunk := _add_box(world_root, pos + Vector3(0, 1.0, 0), Vector3(0.55, 2.0, 0.55), Color("705b48"))
		var crown := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.02
		cone.bottom_radius = 1.5
		cone.height = 3.8
		crown.mesh = cone
		crown.position = pos + Vector3(0, 3.4, 0)
		crown.material_override = _mat(Color("527d72"))
		world_root.add_child(crown)

func _add_range() -> void:
	for i in range(5):
		var target := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.48
		cylinder.bottom_radius = 0.48
		cylinder.height = 0.12
		target.mesh = cylinder
		target.rotation_degrees.x = 90
		target.position = Vector3(-4.2 + i * 2.1, 1.35, -8.0)
		target.material_override = _mat(Color("252e36"))
		world_root.add_child(target)
		targets.append(target)
		target_hits.append(false)
	_add_box(world_root, Vector3(0, 0.35, -9.0), Vector3(14, 0.7, 0.7), Color("b4c5ce"))
	_add_text_3d("ОГНЕВОЙ РУБЕЖ", Vector3(0, 2.5, -8), 0.75, Color("1b3548"))

func _add_box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	mesh_instance.position = pos
	mesh_instance.material_override = _mat(color)
	parent.add_child(mesh_instance)
	return mesh_instance

func _add_text_3d(value: String, pos: Vector3, scale_value: float, color: Color) -> void:
	var label := Label3D.new()
	label.text = value
	label.position = pos
	label.font_size = 48
	label.pixel_size = 0.006 * scale_value
	label.modulate = color
	world_root.add_child(label)

func _mat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material

func _build_ui() -> void:
	hud = CanvasLayer.new()
	add_child(hud)
	ui_root = Control.new()
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(ui_root)

func _clear_ui() -> void:
	for child in ui_root.get_children(): child.queue_free()

func _panel(title: String) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var heading := Label.new()
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 28)
	box.add_child(heading)
	return box

func _button(parent: VBoxContainer, text_value: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text_value
	b.custom_minimum_size.y = 42
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _show_main_menu() -> void:
	screen = "menu"
	race_started = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_clear_ui()
	var box := _panel("BIATHLON: WINTER CIRCUIT")
	var subtitle := Label.new()
	subtitle.text = "3D LOW POLY • КАРЬЕРА БИАТЛОНИСТА"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)
	_button(box, "Выбор спортсмена", _show_athlete_select)
	_button(box, "Начать игру", _show_mode_select)
	_button(box, "Прокачка спортсмена", _show_upgrades)
	_button(box, "Настройки звука: " + ("Вкл" if sound_on else "Выкл"), _toggle_sound)
	_button(box, "Сохранить прогресс", _save_game)
	_button(box, "Выход из меню", func(): get_tree().quit())
	var info := Label.new()
	info.text = "Выбран: %s — %s" % [ATHLETES[selected_athlete].country, ATHLETES[selected_athlete].name]
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(info)

func _show_athlete_select() -> void:
	screen = "athlete"
	_clear_ui()
	var box := _panel("ВЫБОР СПОРТСМЕНА")
	var list := OptionButton.new()
	list.custom_minimum_size.y = 42
	for a in ATHLETES: list.add_item("%s  |  %s" % [a.country, a.name])
	list.select(selected_athlete)
	box.add_child(list)
	_button(box, "Подтвердить выбор", func(): selected_athlete = list.selected; _show_main_menu())
	_button(box, "Назад", _show_main_menu)

func _show_mode_select() -> void:
	screen = "mode"
	_clear_ui()
	var box := _panel("ВЫБОР СОРЕВНОВАНИЯ")
	_button(box, "Тренировка", func(): event_type = "Тренировка"; race_type = "Спринт"; _show_race_select())
	_button(box, "Кубок мира", func(): event_type = "Кубок мира"; _show_race_select())
	_button(box, "Чемпионат мира", func(): event_type = "Чемпионат мира"; _show_race_select())
	_button(box, "Олимпийские игры", func(): event_type = "Олимпийские игры"; _show_race_select())
	_button(box, "Назад", _show_main_menu)

func _show_race_select() -> void:
	_clear_ui()
	var box := _panel(event_type.to_upper() + " — ВЫБОР ГОНКИ")
	_button(box, "Спринт • 2 рубежа • штрафной круг", func(): _start_race("Спринт"))
	_button(box, "Индивидуальная • 4 рубежа • +45 секунд", func(): _start_race("Индивидуальная гонка"))
	_button(box, "Масс-старт • 4 рубежа", func(): _start_race("Масс-старт"))
	_button(box, "Назад", _show_mode_select)

func _show_upgrades() -> void:
	_clear_ui()
	var box := _panel("РАЗВИТИЕ СПОРТСМЕНА")
	var stats := Label.new()
	stats.text = "Очки навыков: %d\nВыносливость: %d\nСкорость: %d\nТочность: %d" % [skill_points, stamina_skill, speed_skill, accuracy_skill]
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(stats)
	_button(box, "+ Выносливость (1 очко)", func(): _upgrade("stamina"))
	_button(box, "+ Скорость (1 очко)", func(): _upgrade("speed"))
	_button(box, "+ Точность стрельбы (1 очко)", func(): _upgrade("accuracy"))
	_button(box, "Назад", _show_main_menu)

func _upgrade(stat: String) -> void:
	if skill_points <= 0: return
	skill_points -= 1
	match stat:
		"stamina": stamina_skill += 1
		"speed": speed_skill += 1
		"accuracy": accuracy_skill += 1
	_show_upgrades()

func _toggle_sound() -> void:
	sound_on = not sound_on
	_show_main_menu()

func _start_race(kind: String) -> void:
	race_type = kind
	screen = "race"
	race_started = true
	race_finished = false
	race_time = 0.0
	distance_progress = 0.0
	lap_progress = 0.0
	stamina = 100.0
	range_index = 0
	at_range = false
	shots_left = 5
	hits = 0
	misses = 0
	penalty_seconds = 0.0
	penalty_laps = 0
	is_prone = false
	is_aiming = false
	player.position = Vector3(0, 0.15, 16)
	player.velocity = Vector3.ZERO
	_build_bots()
	for i in range(5):
		target_hits[i] = false
		targets[i].visible = true
	_update_targets()
	_show_race_hud()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_bots() -> void:
	bots.clear()
	var indices: Array[int] = []
	for i in range(ATHLETES.size()):
		if i != selected_athlete: indices.append(i)
	indices.shuffle()
	for i in range(19):
		var idx := indices[i]
		bots.append({"athlete":idx, "progress":0.0, "pace":randf_range(0.82, 1.12), "time":0.0})

func _required_ranges() -> int:
	return 2 if race_type == "Спринт" else 4

func _update_race(delta: float) -> void:
	if is_prone and not is_aiming:
		pass
	if player:
		distance_progress += player.velocity.length() * delta
		lap_progress += player.velocity.length() * delta
	var distance_goal := 60.0 if event_type == "Тренировка" else 85.0
	if range_index < _required_ranges() and not at_range and distance_progress >= float(range_index + 1) * (distance_goal / float(_required_ranges() + 1)):
		_enter_range()
	for bot in bots:
		bot.progress += delta * bot.pace * 1.9
		bot.time += delta
	if distance_progress >= distance_goal and range_index >= _required_ranges():
		_finish_race()

func _enter_range() -> void:
	at_range = true
	distance_progress = float(range_index + 1) * (85.0 / float(_required_ranges() + 1))
	player.position = Vector3(0, 0.15, 11)
	player.velocity = Vector3.ZERO
	is_prone = true
	shots_left = 5
	for i in range(5): target_hits[i] = false
	_update_targets()
	_update_hud()

func _fire_shot() -> void:
	if shots_left <= 0: return
	if not is_aiming:
		status_label.text = "Сначала прицелься правой кнопкой мыши"
		return
	var chance := clampf(0.68 + float(accuracy_skill - 1) * 0.045 + (0.12 if is_prone else 0.0), 0.15, 0.97)
	var hit := randf() < chance
	var target_index := 5 - shots_left
	if hit:
		hits += 1
		target_hits[target_index] = true
		targets[target_index].material_override = _mat(Color("e9eef2"))
	else:
		misses += 1
		if race_type == "Индивидуальная гонка":
			penalty_seconds += 45.0
		else:
			penalty_laps += 1
	shots_left -= 1
	_update_targets()
	if shots_left == 0:
		at_range = false
		range_index += 1
		is_prone = false
		is_aiming = false
		player.position = Vector3(0, 0.15, 16)
		status_label.text = "Рубеж завершён: %d/5 попаданий" % int(target_hits.count(true))
		if range_index >= _required_ranges():
			status_label.text += " • Последний рубеж пройден"
	_update_hud()

func _update_targets() -> void:
	for i in range(5):
		if i < 5 - shots_left and not target_hits[i]:
			targets[i].material_override = _mat(Color("c64c45"))
		elif target_hits[i]:
			targets[i].material_override = _mat(Color("eef3f6"))
		else:
			targets[i].material_override = _mat(Color("252e36"))

func _finish_race() -> void:
	race_finished = true
	race_started = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var award := 2 + hits / 3
	if event_type != "Тренировка": award += 2
	skill_points += award
	_clear_ui()
	var box := _panel("ФИНИШ!")
	var result := Label.new()
	result.text = "%s\n%s\nВремя: %s\nПопадания: %d / %d\nПромахи: %d\nШтрафное время: +%.0f сек.\nШтрафные круги: %d\nПолучено очков навыков: %d" % [event_type, race_type, _format_time(race_time + penalty_seconds + float(penalty_laps) * 5.0), hits, _required_ranges() * 5, misses, penalty_seconds, penalty_laps, award]
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(result)
	_button(box, "Прокачать спортсмена", _show_upgrades)
	_button(box, "Сохранить прогресс", _save_game)
	_button(box, "Главное меню", _show_main_menu)

func _show_race_hud() -> void:
	_clear_ui()
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 18
	top.offset_top = 12
	top.offset_right = -18
	top.offset_bottom = 95
	ui_root.add_child(top)
	var left := VBoxContainer.new()
	top.add_child(left)
	athlete_label = Label.new()
	athlete_label.text = "%s — %s" % [ATHLETES[selected_athlete].country, ATHLETES[selected_athlete].name]
	left.add_child(athlete_label)
	race_label = Label.new()
	race_label.text = "%s • %s • 20 участников" % [event_type, race_type]
	left.add_child(race_label)
	timer_label = Label.new()
	left.add_child(timer_label)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 5)
	top.add_child(right)
	stamina_bar = ProgressBar.new()
	stamina_bar.max_value = 100
	stamina_bar.value = stamina
	stamina_bar.custom_minimum_size = Vector2(250, 18)
	right.add_child(stamina_bar)
	status_label = Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_label.text = "WASD — движение • Shift — ускорение • ПКМ — прицел • ЛКМ — выстрел • Пробел — лечь/встать"
	right.add_child(status_label)
	aim_label = Label.new()
	aim_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	aim_label.position = Vector2(-210, -95)
	aim_label.size = Vector2(420, 40)
	aim_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ui_root.add_child(aim_label)
	_update_hud()

func _update_hud() -> void:
	if not timer_label: return
	timer_label.text = "Время: %s   •   Рубеж: %d/%d   •   Выстрелов: %d/5   •   Попаданий: %d" % [_format_time(race_time), mini(range_index + 1, _required_ranges()), _required_ranges(), shots_left, hits]
	stamina_bar.value = stamina
	if race_type == "Индивидуальная гонка":
		status_label.text = "Штрафное время: +%.0f сек.  |  WASD движение • Shift ускорение • ПКМ прицел • ЛКМ выстрел • Пробел лечь/встать" % penalty_seconds
	else:
		status_label.text = "Штрафные круги: %d (около 5 сек. каждый)  |  WASD движение • Shift ускорение • ПКМ прицел • ЛКМ выстрел • Пробел лечь/встать" % penalty_laps
	_update_aim_ui()

func _update_aim_ui() -> void:
	if not aim_label: return
	if is_aiming:
		aim_label.text = "ПРИЦЕЛИВАНИЕ • %s • ЛКМ — выстрел" % ("ЛЁЖА" if is_prone else "СТОЯ")
	else:
		aim_label.text = "ГОТОВ К СТРЕЛЬБЕ" if is_prone else ""

func _set_camera_zoom(amount: float) -> void:
	if camera:
		camera.position.z = clampf(camera.position.z + amount, 5.0, 15.0)

func _format_time(seconds: float) -> String:
	var total := int(seconds)
	return "%02d:%02d.%02d" % [total / 60, total % 60, int((seconds - float(total)) * 100.0)]

func _save_game() -> void:
	var data := {"athlete":selected_athlete, "stamina_skill":stamina_skill, "speed_skill":speed_skill, "accuracy_skill":accuracy_skill, "skill_points":skill_points, "sound_on":sound_on}
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data))
		file.close()
	if screen == "menu": _show_main_menu()

func _load_game() -> void:
	if not FileAccess.file_exists(save_path): return
	var file := FileAccess.open(save_path, FileAccess.READ)
	if not file: return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY: return
	selected_athlete = clampi(int(parsed.get("athlete", 0)), 0, ATHLETES.size() - 1)
	stamina_skill = int(parsed.get("stamina_skill", 1))
	speed_skill = int(parsed.get("speed_skill", 1))
	accuracy_skill = int(parsed.get("accuracy_skill", 1))
	skill_points = int(parsed.get("skill_points", 0))
	sound_on = bool(parsed.get("sound_on", true))
