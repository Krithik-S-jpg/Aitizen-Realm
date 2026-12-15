# Main.gd
extends Node2D

## Central orchestration core for the Aitizen Realm client.
## Connects networking, data parsing, rendering, and UI inspectors together.

@onready var api_client: WorldApiClient = $WorldApiClient
@onready var simulation_client: SimulationApiClient = $SimulationApiClient
@onready var actions_client: Node = $ActionsApiClient
@onready var loader: WorldLoader = $WorldLoader
@onready var world_scene: WorldView = $World
@onready var hud: DebugHUD = $UI/DebugPanel
@onready var inspector: TileInspector = $UI/TileInspector
@onready var camera: CameraController = $Camera2D
@onready var day_night_overlay: ColorRect = $UI/DayNightOverlay
@onready var crafting_panel: Control = $UI/CraftingPanel
@onready var admin_panel: AdminPanel = $UI/AdminPanel
@onready var entity_client: EntityApiClient = $EntityApiClient
@onready var minimap: WorldMinimap = $UI/WorldMinimap
@onready var analysis_panel: AnalysisPanel = $UI/AnalysisPanel
@onready var settings_panel: SimulationSettingsPanel = $UI/SimulationSettingsPanel
@onready var event_overlay: WorldEventOverlay = $UI/WorldEventOverlay
@onready var research_client: ResearchApiClient = $ResearchApiClient

var _parsed_world: Dictionary = {}
var _has_centered_camera := false
var _calendar_state: Dictionary = {}
var _loaded_chunks: Dictionary = {}
var _chunk_check_elapsed: float = 0.0
var _player_entity: Dictionary = {}
var _follow_player := true
var _tracked_entity_id := ""
var _own_entity_id := ""
var _tick_rate := 1.0
var _last_world_event_sequence := -1
var _depth_controls: HBoxContainer
var _depth_world_page := true
var _depth_focus_mode := false
var _world_editor: PanelContainer
var _player_status: Label
var _player_needs: Label
var _player_refresh_count := 0
var _last_light_phase := ""
var _light_tween: Tween

func _ready() -> void:
	if OS.has_feature("web"):
		Engine.max_fps = 30
	if OS.has_feature("web") and bool(JavaScriptBridge.eval("new URLSearchParams(location.search).get('renderer_benchmark') === '1'")):
		for child: Node in get_children():
			child.process_mode = Node.PROCESS_MODE_DISABLED
			if child is CanvasItem or child is CanvasLayer:
				child.visible = false
		set_process(false)
		set_process_unhandled_input(false)
		add_child(preload("res://scripts/world/BrowserBenchmark.gd").new())
		return
	# Browser exports cannot rely on the operating system's symbol fonts.
	ThemeDB.fallback_font = preload("res://assets/fonts/InterfaceFont.tres")
	if OS.has_feature("web"):
		world_scene.set_visual_quality("performance")
	if not RuntimeConfig.is_player():
		add_child(preload("res://scripts/network/ObserverCapture.gd").new())
	_world_editor = preload("res://scripts/ui/WorldEditor.gd").new()
	_world_editor.renderer = world_scene.renderer
	hud.add_child(_world_editor)
	_world_editor.terrain_changed.connect(_on_reload_requested)
	hud.navigation_requested.connect(func(mode: String) -> void:
		_world_editor.visible = mode == "editor")
	var depth_controls := HBoxContainer.new()
	_depth_controls = depth_controls
	depth_controls.name = "DepthControls"
	$UI.add_child(depth_controls)
	depth_controls.set_anchors_preset(Control.PRESET_TOP_LEFT)
	depth_controls.position = Vector2(244, 88)
	depth_controls.add_theme_constant_override("separation", 6)
	var depth_group := ButtonGroup.new()
	for caption: String in ["↑ Surface", "↓ Underwater", "◇ Caves", "Deep"]:
		var button := Button.new()
		button.text = caption
		button.custom_minimum_size = Vector2(102, 32)
		button.toggle_mode = true
		button.button_group = depth_group
		var below := caption.contains("Underwater")
		button.button_pressed = caption.contains("Surface")
		button.tooltip_text = "Observation layer only; does not move citizens"
		button.pressed.connect(func() -> void:
			world_scene.renderer.set_underwater_view(below)
			var underground := caption.contains("Caves") or caption == "Deep"
			world_scene.renderer.set_cave_view(underground, caption == "Deep")
			if underground:
				for coordinate: Vector2i in world_scene.renderer._tiles:
					if not world_scene.renderer._tiles[coordinate].get("metadata", {}).get("cave", {}).is_empty():
						_focus_camera_at(coordinate)
						break)
		depth_controls.add_child(button)
	for page: Control in [admin_panel, analysis_panel, settings_panel]:
		page.visibility_changed.connect(_update_depth_controls)
	hud.navigation_requested.connect(func(mode: String) -> void:
		if mode != "search":
			_depth_world_page = mode == "world"
			_update_depth_controls())
	hud.focus_mode_requested.connect(func(enabled: bool) -> void:
		_depth_focus_mode = enabled
		_update_depth_controls())
	_update_depth_controls()
	# Wire up connection and parsing signals
	api_client.world_data_received.connect(_on_world_data_received)
	api_client.connection_failed.connect(_on_connection_failed)

	loader.world_loaded.connect(_on_world_loaded)
	loader.chunk_loaded.connect(_on_chunk_loaded)
	api_client.chunk_data_received.connect(loader.merge_chunk_data)
	api_client.resources_data_received.connect(_on_live_resources_received)
	api_client.structures_data_received.connect(_on_live_structures_received)
	api_client.mines_received.connect(func(rows: Array) -> void: world_scene.renderer.update_mines(rows))
	api_client.planet_received.connect(func(rows: Array) -> void: world_scene.renderer.update_planet(rows))
	api_client.floods_received.connect(func(tiles: Array) -> void: world_scene.renderer.update_floods(tiles))
	api_client.surface_conditions_received.connect(func(tiles: Array) -> void: world_scene.renderer.update_surface_conditions(tiles))
	api_client.weather_alerts_received.connect(func(events: Array) -> void: event_overlay.display_events(events))
	api_client.weather_patches_received.connect(func(patches: Array) -> void: world_scene.weather_overlay.set_patches(patches))
	loader.validation_failed.connect(_on_validation_failed)

	hud.reload_requested.connect(_on_reload_requested)
	hud.new_world_requested.connect(_on_new_world_requested)
	hud.simulation_command_requested.connect(simulation_client.send_command)
	hud.tick_rate_requested.connect(simulation_client.set_tick_rate)
	hud.admin_requested.connect(_open_admin)
	hud.crafting_requested.connect(crafting_panel.toggle_panel)
	hud.observation_layer_requested.connect(world_scene.renderer.set_observation_layer)
	hud.navigation_requested.connect(_on_navigation_requested)
	simulation_client.state_received.connect(_on_simulation_state_received)
	simulation_client.simulation_event_received.connect(_on_simulation_event_received)
	simulation_client.request_failed.connect(_on_simulation_request_failed)
	simulation_client.environment_received.connect(_on_environment_received)
	settings_panel.apply_requested.connect(_on_settings_apply_requested)
	settings_panel.reset_requested.connect(_on_settings_reset_requested)
	settings_panel.new_world_requested.connect(_on_new_world_requested)
	settings_panel.pause_requested.connect(func() -> void: simulation_client.send_command("pause"))
	settings_panel.world_restored.connect(func() -> void:
		_last_world_event_sequence = -1
		event_overlay.reset_events()
		_on_reload_requested()
		simulation_client.fetch_state()
		simulation_client.fetch_environment()
		entity_client.fetch_overview())
	actions_client.connect(
		"blueprints_received", Callable(crafting_panel, "display_blueprints")
	)
	actions_client.connect("request_failed", Callable(crafting_panel, "display_error"))
	crafting_panel.connect(
		"refresh_requested", Callable(actions_client, "fetch_blueprints")
	)
	admin_panel.restyle_requested.connect(entity_client.restyle)
	admin_panel.create_agent_requested.connect(entity_client.create_agent)
	admin_panel.remove_agent_requested.connect(entity_client.remove_agent)
	admin_panel.refresh_requested.connect(entity_client.fetch_overview)
	admin_panel.focus_requested.connect(_focus_camera_at)
	admin_panel.dive_requested.connect(entity_client.start_dive)
	admin_panel.ai_mode_requested.connect(entity_client.set_ai_mode)
	admin_panel.gift_requested.connect(entity_client.give_supplies)
	admin_panel.cave_requested.connect(entity_client.explore_cave)
	admin_panel.dive_return_requested.connect(entity_client.return_from_dive)
	admin_panel.boat_requested.connect(entity_client.operate_boat)
	admin_panel.follow_entity_requested.connect(func(entity_id: String) -> void:
		_tracked_entity_id = entity_id
		_follow_player = true
		_update_player_entity()
		hud.navigation_requested.emit("world")
		world_scene.renderer.set_underwater_view(bool(_player_entity.get("underwater", false)))
		world_scene.renderer.set_cave_view(bool(_player_entity.get("metadata", {}).get("in_cave", false)))
		var depth_buttons := _depth_controls.get_children()
		(depth_buttons[1] as Button).button_pressed = world_scene.renderer.underwater_view
		(depth_buttons[2] as Button).button_pressed = world_scene.renderer.cave_view
		(depth_buttons[0] as Button).button_pressed = not (world_scene.renderer.underwater_view or world_scene.renderer.cave_view))
	entity_client.dive_started.connect(entity_client.fetch_overview)
	entity_client.overview_received.connect(admin_panel.display_agents)
	entity_client.overview_received.connect(_on_live_entities_received)
	entity_client.entity_created.connect(_on_agent_created)
	entity_client.entity_removed.connect(_on_agent_removed)
	entity_client.request_failed.connect(admin_panel.display_error)
	minimap.navigate_requested.connect(_focus_camera_at)
	analysis_panel.refresh_requested.connect(research_client.fetch_observation)
	analysis_panel.focus_requested.connect(_focus_camera_at)
	research_client.observation_received.connect(analysis_panel.display_observation)
	research_client.world_events_received.connect(_on_world_events_received)
	research_client.request_failed.connect(analysis_panel.display_error)
	event_overlay.navigate_requested.connect(_focus_camera_at)

	# Initial request on start
	if RuntimeConfig.is_player():
		_setup_player_view()
	_on_reload_requested()

func _setup_player_view() -> void:
	for child: Node in $UI.get_children():
		if child == day_night_overlay or child == _depth_controls:
			continue
		child.process_mode = Node.PROCESS_MODE_DISABLED
		if child is Control:
			child.hide()
	_depth_controls.position = Vector2(20, 76)
	var layer_names := ["Surface", "Underwater", "Caves"]
	for index: int in range(_depth_controls.get_child_count()):
		(_depth_controls.get_child(index) as Button).text = layer_names[index]
	var panel := PanelContainer.new()
	panel.position = Vector2(20, 16)
	$UI.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	panel.add_child(row)
	var account := Button.new()
	account.text = "My citizen & chat"
	account.pressed.connect(func() -> void: JavaScriptBridge.eval("window.location.assign('/account')"))
	row.add_child(account)
	var follow := Button.new()
	follow.text = "Follow my citizen"
	follow.pressed.connect(func() -> void:
		if not _own_entity_id.is_empty():
			_tracked_entity_id = _own_entity_id
		_follow_player = true)
	row.add_child(follow)
	_player_status = Label.new()
	_player_status.text = "Connecting..."
	row.add_child(_player_status)
	_player_needs = Label.new()
	var needs_panel := PanelContainer.new()
	needs_panel.position = Vector2(20, 120)
	$UI.add_child(needs_panel)
	var needs_margin := MarginContainer.new()
	for edge: String in ["left", "right", "top", "bottom"]:
		needs_margin.add_theme_constant_override("margin_" + edge, 12)
	needs_panel.add_child(needs_margin)
	needs_margin.add_child(_player_needs)
	var timer := Timer.new()
	timer.wait_time = 2.0
	timer.autostart = true
	timer.timeout.connect(func() -> void:
		_player_refresh_count += 1
		simulation_client.fetch_state()
		entity_client.fetch_overview()
		if _parsed_world.is_empty() or _player_refresh_count % 15 == 0:
			api_client.fetch_world()
		else:
			api_client.fetch_resources())
	add_child(timer)
	simulation_client.request_failed.connect(func(_message: String) -> void: _player_status.text = "Reconnecting... / Account to sign in")
	entity_client.request_failed.connect(func(_message: String) -> void:
		_player_status.text = "Waiting for world / Account to sign in"
		_player_entity = {}
		camera.clear_follow_target())

func _update_depth_controls() -> void:
	if not is_instance_valid(_depth_controls):
		return
	_depth_controls.visible = _depth_world_page and not _depth_focus_mode and not (
		admin_panel.visible or analysis_panel.visible or settings_panel.visible)

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(_world_editor) and _world_editor.visible and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_world_editor.select_tile(world_scene.renderer.local_to_map(world_scene.renderer.to_local(get_global_mouse_position())))
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_F:
			_follow_player = not _follow_player
			if not _follow_player:
				camera.clear_follow_target()
			hud.update_player(_player_entity, _follow_player)
		elif event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			_follow_player = false
			camera.clear_follow_target()
			hud.update_player(_player_entity, _follow_player)
	# Click to inspect tiles
	if RuntimeConfig.is_player():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var global_mouse_pos: Vector2 = get_global_mouse_position()
		var map_pos: Vector2i = world_scene.renderer.local_to_map(world_scene.renderer.to_local(global_mouse_pos))

		if _parsed_world.has("tiles") and _parsed_world["tiles"].has(map_pos):
			var tile_data = _parsed_world["tiles"][map_pos]
			world_scene.renderer.set_selected_tile(map_pos)
			var entity_data: Dictionary = world_scene.renderer.get_entity_at(map_pos)
			if not entity_data.is_empty():
				_tracked_entity_id = str(entity_data.get("id", ""))
				_player_entity = entity_data
				_follow_player = true
				hud.update_player(_player_entity, _follow_player)
				inspector.display_entity_info(entity_data, int(_parsed_world["chunk_size"]))
				return
			var structure_data: Dictionary = world_scene.renderer.get_structure_at(map_pos)
			if not structure_data.is_empty():
				inspector.display_structure_info(structure_data)
				return
			var resource_data: Dictionary = world_scene.renderer.get_resource_at(map_pos)
			if resource_data.is_empty():
				inspector.display_tile_info(tile_data, _parsed_world["chunk_size"])
			else:
				inspector.display_resource_info(resource_data, _parsed_world["chunk_size"])
	elif event is InputEventMouseMotion and _parsed_world.has("tiles"):
		var local_mouse: Vector2 = world_scene.renderer.to_local(get_global_mouse_position())
		world_scene.renderer.set_hovered_tile(world_scene.renderer.local_to_map(local_mouse))


func _process(delta: float) -> void:
	if _parsed_world.is_empty():
		return
	if _follow_player and not _player_entity.is_empty():
		var entity_id := str(_player_entity.get("id", ""))
		camera.set_follow_target(world_scene.renderer.get_entity_visual_local(entity_id))
	_chunk_check_elapsed += delta
	if _chunk_check_elapsed < 0.35:
		return
	_chunk_check_elapsed = 0.0
	_request_chunks_around_camera()
	minimap.update_camera(world_scene.renderer.local_to_map(camera.position))

func _on_world_data_received(data: Dictionary) -> void:
	if RuntimeConfig.is_player():
		_own_entity_id = str(data.get("player_entity_id", ""))
		_tracked_entity_id = _own_entity_id
	loader.load_world_from_json(data)

func _on_world_loaded(parsed_world: Dictionary) -> void:
	_parsed_world = parsed_world
	_update_player_entity()
	_register_initial_chunks()

	# Explicitly print metrics as requested by the original specs
	print("World width: %d" % _parsed_world["width"])
	print("World height: %d" % _parsed_world["height"])
	print("Chunk size: %d" % _parsed_world["chunk_size"])
	print("World seed: %d" % _parsed_world["seed"])
	print("Number of tiles: %d" % _parsed_world["tiles"].size())
	print("Number of resources: %d" % _parsed_world["resources"].size())

	# Instruct visual renderer to draw
	world_scene.render_parsed_world(_parsed_world)
	minimap.update_world(_parsed_world)
	hud.configure_observation_layers(_parsed_world.get("layer_support", {}))
	if not _has_centered_camera:
		_focus_camera_on_world()
		_has_centered_camera = true
	if not _calendar_state.is_empty():
		world_scene.configure_weather(
			_calendar_state,
			int(_parsed_world["width"]),
			int(_parsed_world["height"])
		)
	if settings_panel.visible:
		settings_panel.display_world_created(_parsed_world)

	# Update debug labels
	hud.update_status(true)
	hud.update_world_info(
		api_client.backend_url,
		_parsed_world["width"],
		_parsed_world["height"],
		_parsed_world["chunk_size"],
		_parsed_world["seed"],
		_parsed_world["tiles"].size(),
		_parsed_world["resources"].size()
	)

func _on_connection_failed(error_message: String) -> void:
	if is_instance_valid(_player_status):
		_player_status.text = "Waiting for world / reconnecting..."
	hud.update_status(false, error_message)

func _on_validation_failed(error_message: String) -> void:
	hud.update_status(false, "Schema Validation Error: " + error_message)

func _on_reload_requested() -> void:
	hud.update_status(false, "Reconnecting — retrieving authoritative world...")
	api_client.fetch_world()


func _on_new_world_requested(options: Dictionary = {}) -> void:
	_last_world_event_sequence = -1
	event_overlay.reset_events()
	hud.update_status(true)
	inspector.hide_inspector()
	world_scene.renderer.clear_selection()
	_has_centered_camera = false
	_loaded_chunks.clear()
	api_client.generate_new_world(options)


func _on_simulation_state_received(state: Dictionary) -> void:
	var engine_state := str(state.get("state", "UNKNOWN"))
	if is_instance_valid(_player_status):
		_player_status.text = engine_state.capitalize() + " / View only"
	world_scene.set_simulation_running(engine_state.to_upper() == "RUNNING")
	var tick := int(state.get("current_tick", state.get("tick", 0)))
	var tick_rate := float(state.get("tick_rate", 1.0))
	_tick_rate = tick_rate
	world_scene.renderer.set_simulation_tick_rate(tick_rate)
	hud.update_simulation(engine_state, tick, tick_rate)
	hud.update_system_health(state.get("world_health", {}))
	_apply_calendar(state.get("calendar", {}))


func _on_simulation_event_received(event: Dictionary) -> void:
	var tick := int(event.get("tick", 0))
	hud.update_tick(tick)
	hud.add_simulation_event(str(event.get("name", "event")), tick)
	_apply_calendar(event.get("calendar", {}))
	var event_name := str(event.get("name", ""))
	if event_name.begins_with("simulation:") or (
		event_name == "tick:completed" and tick % 10 == 0
	):
		simulation_client.fetch_state()
	if event_name == "tick:completed" and tick % 120 == 0:
		api_client.fetch_world()
	elif event_name == "tick:completed" and tick % 2 == 0:
		api_client.fetch_resources()
	if event_name == "tick:completed":
		entity_client.fetch_overview()
		if tick % 2 == 0:
			research_client.fetch_events(_last_world_event_sequence)


func _on_simulation_request_failed(error_message: String) -> void:
	push_warning(error_message)
	if settings_panel.visible:
		settings_panel.display_error(error_message)


func _on_navigation_requested(mode: String) -> void:
	# UIManager owns ordinary page navigation; this handler owns environment controls.
	if mode != "settings":
		settings_panel.close_panel()
	match mode:
		"settings":
			settings_panel.open_panel(_calendar_state, _tick_rate, _parsed_world)
			simulation_client.fetch_environment()
		"world":
			admin_panel.close_page()
			analysis_panel.close_panel()
			settings_panel.close_panel()


func _on_settings_apply_requested(settings: Dictionary, tick_rate: float, visual_quality: String) -> void:
	_tick_rate = tick_rate
	world_scene.set_visual_quality(visual_quality)
	simulation_client.set_tick_rate(tick_rate)
	simulation_client.set_environment(settings)


func _on_settings_reset_requested() -> void:
	simulation_client.reset_environment()
	simulation_client.fetch_environment()


func _on_environment_received(data: Dictionary) -> void:
	settings_panel.display_environment(data)
	_apply_calendar(data.get("calendar", {}))


func _on_world_events_received(events: Array) -> void:
	if events.is_empty():
		return
	event_overlay.display_events(events)
	for event_value: Variant in events:
		if event_value is Dictionary:
			_last_world_event_sequence = maxi(
				_last_world_event_sequence,
				int((event_value as Dictionary).get("sequence", -1))
			)


func _focus_camera_on_world() -> void:
	var center := Vector2i(
		floori(float(_parsed_world["width"]) / 2.0),
		floori(float(_parsed_world["height"]) / 2.0)
	)
	camera.clear_follow_target()
	camera.jump_to(world_scene.renderer.map_to_local(center))
	var chunk_size: int = int(_parsed_world["chunk_size"])
	world_scene.renderer.set_visible_chunk_center(Vector2i(
		floori(float(center.x) / chunk_size),
		floori(float(center.y) / chunk_size)
	))


func _focus_camera_at(map_position: Vector2i) -> void:
	_follow_player = false
	camera.clear_follow_target()
	camera.jump_to(world_scene.renderer.map_to_local(map_position))
	hud.update_player(_player_entity, _follow_player)


func _apply_calendar(calendar: Dictionary) -> void:
	if calendar.is_empty():
		return
	_calendar_state = calendar
	hud.update_calendar(calendar)
	if not _parsed_world.is_empty():
		world_scene.configure_weather(
			calendar,
			int(_parsed_world["width"]),
			int(_parsed_world["height"])
		)
	var phase := str(calendar.get("phase", "DAY"))
	if phase != _last_light_phase:
		_last_light_phase = phase
		var moon := .5 - .5*cos(TAU*float(calendar.get("day",1))/28.0)
		var tint: Color = {"NIGHT": Color(0.04, 0.08, 0.22, 0.47-moon*.13), "DAWN": Color(1.0, 0.61, 0.32, 0.12), "DUSK": Color(0.52, 0.23, 0.18, 0.20)}.get(phase, Color(0, 0, 0, 0))
		if _light_tween != null and _light_tween.is_valid():
			_light_tween.kill()
		_light_tween = create_tween()
		_light_tween.tween_property(day_night_overlay, "color", tint, 0.0 if preload("res://scripts/ui/AtlasTheme.gd").reduced_motion else 1.5)



func _register_initial_chunks() -> void:
	_loaded_chunks.clear()
	var chunk_size: int = int(_parsed_world["chunk_size"])
	for coordinate: Vector2i in _parsed_world["tiles"]:
		var chunk := Vector2i(
			floori(float(coordinate.x) / chunk_size),
			floori(float(coordinate.y) / chunk_size)
		)
		_loaded_chunks[chunk] = true
		api_client.mark_chunk_loaded(chunk)


func _request_chunks_around_camera() -> void:
	var chunk_size: int = int(_parsed_world["chunk_size"])
	var map_position: Vector2i = world_scene.renderer.local_to_map(camera.position)
	var center_chunk := Vector2i(
		floori(float(map_position.x) / chunk_size),
		floori(float(map_position.y) / chunk_size)
	)
	world_scene.renderer.set_visible_chunk_center(center_chunk)
	if RuntimeConfig.is_player():
		return # Read only: never trigger on-demand chunk generation.
	for offset_x in range(-1, 2):
		for offset_y in range(-1, 2):
			var chunk := center_chunk + Vector2i(offset_x, offset_y)
			if not _loaded_chunks.has(chunk):
				api_client.request_chunk(chunk)


func _on_chunk_loaded(chunk_position: Vector2i, parsed_world: Dictionary) -> void:
	_loaded_chunks[chunk_position] = true
	_parsed_world = parsed_world
	_update_player_entity()
	world_scene.render_parsed_world(_parsed_world)
	minimap.update_world(_parsed_world)
	hud.update_world_info(
		api_client.backend_url,
		int(_parsed_world["width"]),
		int(_parsed_world["height"]),
		int(_parsed_world["chunk_size"]),
		int(_parsed_world["seed"]),
		_parsed_world["tiles"].size(),
		_parsed_world["resources"].size()
	)


func _update_player_entity() -> void:
	_player_entity = {}
	if RuntimeConfig.is_player():
		for entity: Dictionary in _parsed_world.get("entities", []):
			if "player" in entity.get("tags", []):
				_player_entity = entity
				_tracked_entity_id = str(entity.get("id", ""))
				break
		if is_instance_valid(_player_needs):
			var needs: Dictionary = _player_entity.get("needs", {})
			_player_needs.text = "%s\nHealth %d  Energy %d\nHunger %d  Thirst %d" % [str(_player_entity.get("name", "Waiting for your citizen")), int(needs.get("health", 0)), int(needs.get("energy", 0)), int(needs.get("hunger", 0)), int(needs.get("thirst", 0))]
		return
	if not _tracked_entity_id.is_empty():
		for entity: Dictionary in _parsed_world.get("entities", []):
			if str(entity.get("id", "")) == _tracked_entity_id:
				_player_entity = entity
				break
	if not _player_entity.is_empty():
		hud.update_player(_player_entity, _follow_player)
		return
	for entity: Dictionary in _parsed_world.get("entities", []):
		if "player" in entity.get("tags", []):
			_player_entity = entity
			_tracked_entity_id = str(entity.get("id", ""))
			break
	hud.update_player(_player_entity, _follow_player)


func _on_live_entities_received(entities: Array) -> void:
	if _parsed_world.is_empty():
		return
	_parsed_world["entities"] = entities.duplicate(true)
	world_scene.renderer.update_entities(entities)
	for animal: Dictionary in entities:
		if animal.get("metadata", {}).get("species", "") == "songbird":
			world_scene._birds.set_meta("simulated_birds", true)
			world_scene._birds.target_activity = 0.0
	inspector.refresh_entities(entities, int(_parsed_world.get("chunk_size", 16)))
	minimap.update_entities(entities)
	_update_player_entity()


func _on_live_resources_received(resources: Array) -> void:
	if _parsed_world.is_empty():
		return
	var parsed_resources: Array = []
	for resource_data: Variant in resources:
		if not resource_data is Dictionary:
			continue
		var resource: Dictionary = resource_data
		parsed_resources.append(WorldLoader.parse_resource(resource))
	_parsed_world["resources"] = parsed_resources
	world_scene.renderer.update_resources(parsed_resources)


func _on_live_structures_received(structures: Array) -> void:
	if _parsed_world.is_empty():
		return
	_parsed_world["structures"] = structures
	world_scene.renderer.update_structures(structures)
	minimap.update_structures(structures)
	inspector.refresh_structures(structures)


func _open_admin() -> void:
	if _parsed_world.is_empty():
		admin_panel.display_error("Load a world before opening agent administration.")
		return
	admin_panel.open_page(int(_parsed_world["width"]), int(_parsed_world["height"]))


func _on_agent_created(entity: Dictionary) -> void:
	admin_panel.operation_complete("Created %s at (%s, %s)" % [entity.get("name", "agent"), entity.get("x", 0), entity.get("y", 0)])
	api_client.fetch_world()


func _on_agent_removed(entity: Dictionary) -> void:
	admin_panel.operation_complete("Removed %s" % str(entity.get("name", "agent")))
	api_client.fetch_world()
