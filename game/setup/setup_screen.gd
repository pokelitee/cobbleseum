class_name SetupScreen
extends Control
## The setup screen (concepts_brief.md §17, M13), where a plain launch starts: the mode (watch,
## play, record), each side's fighter (SetupSide), singles or doubles (M17: two of each team
## out, teams of 2-6), the arena, weather and seed, and for record
## the clip's format and length. It builds battle flags (flags_for()) and SpecFlags turns them
## into the spec, exactly as on the command line; the command line it stands for shows at the
## bottom. Watch and play open the battle view with those flags; record runs tools/record.gd in
## the background. A launch with arguments goes straight to the battle view, as before.
## Tournament mode (M19) swaps the sides for SetupTournament and builds tournament flags
## (tournament_args()): it plays the bracket in the window (TournamentRun), or records it with
## tools/tournament.gd in the background. A launch with --tournament starts one directly.
##
## Keys: Tab moves between controls, Enter in a species search picks the first match, F5 or
## Ctrl+Enter starts, Esc quits.

const SCENE := "res://game/setup/setup_screen.tscn"
const VIEW_SCENE := "res://game/presentation/battle_view.tscn"
const RECORD_SCRIPT := "res://tools/record.gd"
const TOURNAMENT_SCRIPT := "res://tools/tournament.gd"
const MODES: Array[String] = ["watch", "play", "record", "tournament"]
const MODE_HINTS := {
	"watch": "Two AIs fight, with the planned camera, slow motion and replay.",
	"play": "You control side A against the AI.",
	"record": "Renders clips to recordings/ (needs ffmpeg; a few minutes).",
	"tournament": "A seeded bracket of AI battles, watched here or recorded as one video.",
}
const WEATHER_CHOICES := {"": "Arena's own", "none": "None", "rain": "Rain", "sun": "Sun", "sand": "Sand", "snow": "Snow"}
const FORMATS: Array[String] = ["vertical", "landscape", "both"]
const DEFAULT_FOE := "blastoise"
const DEFAULT_SPECIES := "garchomp"
const MARGIN := 28
## The most lines of the command line shown.
const COMMAND_LINES := 2
## The most lines of a problem or a recording's outcome shown; the terminal has a failure's whole log.
const STATUS_LINES := 2

## Whether the command line's arguments have been handed to the battle view, which happens
## only once: coming back to the menu shows the menu.
static var _arguments_used := false
## The last setup started, shown again when a battle returns to the menu.
static var _last := {}

var _data: BattleData
var _mode := "watch"
var _sides: Array[SetupSide] = []
## The two sides' row, which tournament mode swaps for its panel.
var _sides_row: Control
var _tournament_panel: SetupTournament
var _mode_buttons := {}
var _mode_hint: Label
var _arena: OptionButton
var _weather: OptionButton
## Singles ("") or doubles ("doubles").
var _battle: OptionButton
var _seed: LineEdit
var _record_options: Control
var _format: OptionButton
var _seconds: SpinBox
var _status: Label
var _command: Label
var _start: Button
var _open_folder: Button
var _recording: Thread
var _recorded_dir := ""


## The battle flags (SpecFlags) for a setup: {"mode", "sides": [SetupSide.member() for A, B],
## "arena", "weather", "seed", ...}, each "" for its default.
static func flags_for(setup: Dictionary) -> Dictionary:
	var sides: Array = setup.sides
	var playing: bool = setup.mode == "play"
	var flags := {("play" if playing else "watch"): sides[0].species, "vs": sides[1].species}
	flags.ai = sides[1].ai if playing else sides[0].ai
	if not playing:
		flags["vs-ai"] = sides[1].ai
	for key: String in ["seed", "arena", "weather"]:
		if not str(setup.get(key, "")).is_empty():
			flags[key] = str(setup[key])
	if sides.any(func(member: Dictionary) -> bool: return not str(member.get("shiny", "")).is_empty()):
		# A side left to the seed shows as not shiny once the other is set: --shiny names both.
		flags.shiny = SpecFlags.SHINY_SIDES.find_key(sides.map(func(member: Dictionary) -> bool: return member.get("shiny", "") == "yes"))
	if setup.get("doubles", false):
		flags.doubles = ""
	for side in 2:
		var prefix: String = ["", "vs-"][side]
		for key: String in ["form", "moves", "ability", "item"]:
			if not str(sides[side].get(key, "")).is_empty():
				flags[prefix + key] = str(sides[side][key])
		if not str(sides[side].get("trainer", "")).is_empty():
			flags[prefix + "trainer"] = str(sides[side].trainer)
		if not str(sides[side].get("bench", "")).is_empty():
			flags[prefix + "team"] = "%s,%s" % [sides[side].species, sides[side].bench]
	return flags


## Why the flags can't start a battle with `data`, or "": the same checks as the command line.
static func problem_for(flags: Dictionary, data: BattleData) -> String:
	var spec := SpecFlags.to_spec(flags)
	if spec.has("error"):
		return spec.error
	var problem := Cli.check_spec(spec, data)
	return problem if not problem.is_empty() else Appearance.check(spec, data.roster)


## The tournament flags for a setup in tournament mode: its "tournament" (SetupTournament.choices())
## and the battle row's doubles, arena, weather and seed, each left out at its default. For the
## game (--tournament), or for tools/tournament.gd with --record and the format and length when
## it is recorded.
static func tournament_args(setup: Dictionary) -> PackedStringArray:
	var chosen: Dictionary = setup.tournament
	var args: PackedStringArray = ["--record"] if chosen.record else ["--tournament"]
	if setup.get("doubles", false):
		args.append("--doubles")
	var pool := str(chosen.pool)
	if pool == "top":
		var team := int(chosen.team_size) if not str(chosen.team_size).is_empty() else (Tournament.DEFAULT_DOUBLES_TEAM if setup.get("doubles", false) else 1)
		pool = str((int(chosen.size) if not str(chosen.size).is_empty() else Tournament.DEFAULT_SIZE) * team)
	var values := [["size", chosen.size], ["best-of", chosen.best_of], ["team-size", chosen.team_size],
		["ai", "" if chosen.ai == Controllers.DEFAULT_AI else chosen.ai], ["seed", setup.get("seed", "")], ["pool", pool],
		["arena", setup.get("arena", "")], ["weather", setup.get("weather", "")]]
	for pair: Array in values:
		if not str(pair[1]).is_empty():
			args.append("--%s=%s" % [pair[0], pair[1]])
	if chosen.record:
		args.append_array(["--format=%s" % setup.get("format", "vertical"), "--seconds=%d" % int(setup.get("seconds", 10))])
	return args


## Why a setup's tournament can't start, or "": the command line's checks of its options.
static func tournament_problem(setup: Dictionary) -> String:
	var parsed := Tournament.parse(tournament_args(setup))
	return parsed.get("error", "")


## The command line that runs the same battle: the game's, or `script`'s (tools/record.gd by
## default) with `record`.
static func command_line(args: PackedStringArray, record: bool, script := RECORD_SCRIPT) -> String:
	var quoted: PackedStringArray = []
	for arg in args:
		quoted.append("\"%s\"" % arg if arg.contains(" ") else arg)
	if record:
		return "godot --headless --path . --script %s -- %s" % [script, " ".join(quoted)]
	return "godot --path . -- " + " ".join(quoted)


func _ready() -> void:
	UiFonts.use_by_default()
	if not _arguments_used:
		_arguments_used = true
		var args := OS.get_cmdline_user_args()
		if Tournament.wanted(args):
			_launch_from_command_line.call_deferred(args)
			return
		if not args.is_empty():
			get_tree().change_scene_to_file.call_deferred(VIEW_SCENE)
			return
	theme = MenuTheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(MenuTheme.background())
	var loaded := BattleData.load_all()
	if loaded.has("error"):
		_show_error(loaded.error)
		return
	_data = loaded.data
	_build()
	_restore(_last if not _last.is_empty() else {"mode": "watch",
		"sides": [{"species": DEFAULT_SPECIES}, {"species": DEFAULT_FOE}]})
	_sides[0].focus_search()


## `godot --path . -- --tournament [options]`: --help prints the tournament options; otherwise
## the tournament plays, or the game quits with why it can't.
func _launch_from_command_line(args: PackedStringArray) -> void:
	if Cli.wants_help(args):
		print(Tournament.HELP)
		get_tree().quit(0)
		return
	var problem := TournamentRun.launch(get_tree(), args)
	if not problem.is_empty():
		printerr("error: " + problem)
		get_tree().quit(1)


func _build() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top", "right", "bottom"]:
		root.set("offset_" + side, MARGIN if side in ["left", "top"] else -MARGIN)
	root.add_theme_constant_override("separation", 14)
	add_child(root)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root.add_child(header)
	header.add_child(MenuTheme.title("COBBLESEUM", 72, Hud.GOLD))
	_mode_hint = Label.new()
	_mode_hint.add_theme_color_override("font_color", MenuTheme.MUTED)
	_mode_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mode_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_mode_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(_mode_hint)
	var group := ButtonGroup.new()
	for mode in MODES:
		var button := Button.new()
		button.text = mode.capitalize()
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = Vector2(150, 64)
		button.add_theme_font_override("font", UiFonts.DISPLAY)
		button.add_theme_font_size_override("font_size", 32)
		button.toggled.connect(func(on: bool) -> void:
			if on:
				_set_mode(mode))
		header.add_child(button)
		_mode_buttons[mode] = button

	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 16)
	sides.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(sides)
	for side in 2:
		var panel := SetupSide.new(side, _data)
		panel.changed.connect(_on_side_changed.bind(side))
		_sides.append(panel)
		sides.add_child(panel)
		if side == 0:
			var vs := MenuTheme.title("VS", 72, Hud.GOLD)
			vs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sides.add_child(vs)
	_sides_row = sides
	_tournament_panel = SetupTournament.new()
	_tournament_panel.visible = false
	_tournament_panel.changed.connect(func() -> void: _set_mode(_mode))
	root.add_child(_tournament_panel)

	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel", MenuTheme.plate())
	root.add_child(footer)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	footer.add_child(rows)
	var battle_row := HBoxContainer.new()
	battle_row.add_theme_constant_override("separation", 9)
	rows.add_child(battle_row)
	_battle = _option(battle_row, "Battle", 160)
	_add(_battle, "Singles", "")
	_add(_battle, "Doubles", "doubles")
	_battle.tooltip_text = "Doubles puts two of each team out at once: each side needs 2-6 in its team slots"
	_arena = _option(battle_row, "Arena", 255)
	_add(_arena, "By type (seed)", "")
	for name in Arenas.names():
		_add(_arena, str(Arenas.preset(name).get("name", name)), name)
	_weather = _option(battle_row, "Weather", 210)
	for key: String in WEATHER_CHOICES:
		_add(_weather, WEATHER_CHOICES[key], key)
	battle_row.add_child(_caption("Seed"))
	_seed = LineEdit.new()
	_seed.placeholder_text = "Random"
	_seed.custom_minimum_size.x = 140
	_seed.text_changed.connect(func(_text: String) -> void: _refresh())
	_seed.text_submitted.connect(func(_text: String) -> void: _on_start())
	battle_row.add_child(_seed)
	var dice := Button.new()
	dice.text = "Roll"
	dice.tooltip_text = "Fill in a random seed, to repeat this battle later"
	dice.pressed.connect(func() -> void:
		_seed.text = str(randi() % 1000000)
		_refresh())
	battle_row.add_child(dice)
	var record_row := HBoxContainer.new()
	record_row.add_theme_constant_override("separation", 9)
	battle_row.add_child(record_row)
	_record_options = record_row
	_format = _option(record_row, "Format", 155)
	for format in FORMATS:
		_add(_format, format.capitalize(), format)
	record_row.add_child(_caption("Seconds"))
	_seconds = SpinBox.new()
	_seconds.min_value = 1
	_seconds.max_value = 60
	_seconds.value = 10
	_seconds.custom_minimum_size.x = 120
	_seconds.value_changed.connect(func(_value: float) -> void: _refresh())
	record_row.add_child(_seconds)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 14)
	rows.add_child(action_row)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 2)
	action_row.add_child(text)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.max_lines_visible = STATUS_LINES
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.add_child(_status)
	_command = Label.new()
	_command.add_theme_font_size_override("font_size", 18)
	_command.add_theme_color_override("font_color", MenuTheme.MUTED)
	_command.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# A long one (two full teams) is cut short, so it can't push Start off the screen; hovering shows it all.
	_command.max_lines_visible = COMMAND_LINES
	_command.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_command.mouse_filter = Control.MOUSE_FILTER_STOP
	text.add_child(_command)
	_open_folder = Button.new()
	_open_folder.text = "Open folder"
	_open_folder.visible = false
	_open_folder.pressed.connect(func() -> void: OS.shell_open(_recorded_dir))
	action_row.add_child(_open_folder)
	var quit := Button.new()
	quit.text = "Quit"
	quit.custom_minimum_size.x = 130
	quit.pressed.connect(func() -> void: get_tree().quit())
	action_row.add_child(quit)
	_start = Button.new()
	_start.custom_minimum_size = Vector2(240, 72)
	_start.add_theme_font_override("font", UiFonts.DISPLAY)
	_start.add_theme_font_size_override("font_size", 36)
	_start.add_theme_stylebox_override("normal", _start_style(Hud.GOLD.darkened(0.15)))
	_start.add_theme_stylebox_override("hover", _start_style(Hud.GOLD))
	_start.add_theme_stylebox_override("pressed", _start_style(Hud.GOLD.darkened(0.3)))
	_start.add_theme_stylebox_override("disabled", _start_style(MenuTheme.BUTTON.darkened(0.3)))
	_start.add_theme_color_override("font_color", Color(0.1, 0.08, 0.02))
	_start.add_theme_color_override("font_hover_color", Color(0.1, 0.08, 0.02))
	_start.add_theme_color_override("font_focus_color", Color(0.1, 0.08, 0.02))
	_start.tooltip_text = "F5 or Ctrl+Enter"
	_start.pressed.connect(_on_start)
	action_row.add_child(_start)
	for button: Button in [_open_folder, quit, _start]:
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for option: OptionButton in [_battle, _arena, _weather, _format]:
		option.item_selected.connect(func(_index: int) -> void: _refresh())


## The setup as chosen (see flags_for()), with the record options and the tournament panel's choices.
func _setup() -> Dictionary:
	return {"mode": _mode, "sides": _sides.map(func(side: SetupSide) -> Dictionary: return side.member()),
		"doubles": _value(_battle) == "doubles", "arena": _value(_arena), "weather": _value(_weather), "seed": _seed.text.strip_edges(),
		"format": _value(_format), "seconds": int(_seconds.value), "tournament": _tournament_panel.choices()}


func _restore(setup: Dictionary) -> void:
	for side in 2:
		_sides[side].set_member(setup.sides[side])
	_tournament_panel.set_choices(setup.get("tournament", {}))
	_choose(_battle, "doubles" if setup.get("doubles", false) else "")
	_choose(_arena, str(setup.get("arena", "")))
	_choose(_weather, str(setup.get("weather", "")))
	_choose(_format, str(setup.get("format", "vertical")))
	_seed.text = str(setup.get("seed", ""))
	_seconds.value = int(setup.get("seconds", 10))
	_mode_buttons[setup.get("mode", "watch")].button_pressed = true
	_set_mode(setup.get("mode", "watch"))


func _set_mode(mode: String) -> void:
	_mode = mode
	_mode_hint.text = MODE_HINTS[mode]
	_sides[0].set_player(mode == "play")
	_sides_row.visible = mode != "tournament"
	_tournament_panel.visible = mode == "tournament"
	_record_options.visible = _records()
	_start.text = {"watch": "Watch", "play": "Fight!", "record": "Record"}.get(mode, "Record" if _records() else "Start")
	_refresh()


## Whether starting renders a video: record mode, or a tournament set to record.
func _records() -> bool:
	return _mode == "record" or (_mode == "tournament" and _tournament_panel.choices().record)


## Keeps the two shiny choices consistent: once one side is set, the other can't stay rolled
## (the flags set both, see flags_for()).
func _on_side_changed(side: int) -> void:
	var members := _sides.map(func(panel: SetupSide) -> Dictionary: return panel.member())
	if not str(members[side].shiny).is_empty() and str(members[1 - side].shiny).is_empty():
		members[1 - side].shiny = "no"
		_sides[1 - side].set_member(members[1 - side])
	elif str(members[side].shiny).is_empty() and not str(members[1 - side].shiny).is_empty():
		members[1 - side].shiny = ""
		_sides[1 - side].set_member(members[1 - side])
	_refresh()


## Checks the setup and shows the command line it stands for.
func _refresh() -> void:
	if _sides.size() < 2 or _start == null:
		return
	var setup := _setup()
	var tournament := _mode == "tournament"
	var problem := tournament_problem(setup) if tournament else problem_for(flags_for(setup), _data)
	if _recording != null:
		return
	_status.text = problem if not problem.is_empty() else ""
	_status.add_theme_color_override("font_color", Hud.DANGER if not problem.is_empty() else Color.WHITE)
	_start.disabled = not problem.is_empty()
	_command.text = command_line(_arguments(setup), _records(), TOURNAMENT_SCRIPT if tournament else RECORD_SCRIPT)
	_command.tooltip_text = _command.text


## The command-line arguments for the setup: its battle flags, and the record options; or its
## tournament flags.
func _arguments(setup: Dictionary) -> PackedStringArray:
	if setup.mode == "tournament":
		return tournament_args(setup)
	var args := SpecFlags.to_args(flags_for(setup))
	if setup.mode == "record":
		args.append_array(["--format=%s" % setup.format, "--seconds=%d" % setup.seconds])
	return args


func _on_start() -> void:
	if _start.disabled or _recording != null:
		return
	var setup := _setup()
	_last = setup
	if _records():
		_start_recording(_arguments(setup), TOURNAMENT_SCRIPT if _mode == "tournament" else RECORD_SCRIPT)
		return
	if _mode == "tournament":
		_status.remove_theme_color_override("font_color")
		_status.text = "Playing the bracket…"
		_start.disabled = true
		_start_tournament.call_deferred(_arguments(setup))
		return
	BattleView.launch_args = _arguments(setup)
	get_tree().change_scene_to_file(VIEW_SCENE)


## Plays the bracket (a second or so, longer for big brackets of teams) and shows its first card.
func _start_tournament(args: PackedStringArray) -> void:
	# Let the "Playing the bracket…" line draw before the work starts.
	await get_tree().process_frame
	await get_tree().process_frame
	var problem := TournamentRun.launch(get_tree(), args)
	if not problem.is_empty():
		_status.text = problem
		_status.add_theme_color_override("font_color", Hud.DANGER)
		_start.disabled = false


func _start_recording(args: PackedStringArray, script: String) -> void:
	_recording = Thread.new()
	_recording.start(_record.bind(script, args))
	_start.disabled = true
	_open_folder.visible = false
	_status.remove_theme_color_override("font_color")
	_status.text = "Recording… a render window opens for each format; this takes a few minutes."


## Runs `script` (tools/record.gd or tools/tournament.gd) in its own process (on the recording
## thread).
static func _record(script: String, args: PackedStringArray) -> Dictionary:
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", script, "--"] + Array(args), output, true)
	return {"code": code, "log": "".join(output)}


func _process(_delta: float) -> void:
	if _recording == null or _recording.is_alive():
		return
	var result: Dictionary = _recording.wait_to_finish()
	_recording = null
	_refresh()
	var log: String = result.log
	for line in log.split("\n"):
		if line.begins_with("wrote "):
			_recorded_dir = line.trim_prefix("wrote ").strip_edges()
	if result.code == 0:
		_status.text = "Saved to %s" % _recorded_dir
		_open_folder.visible = not _recorded_dir.is_empty()
	else:
		var errors := Array(log.strip_edges().split("\n")).filter(func(line: String) -> bool: return line.begins_with("error:"))
		_status.text = "Recording failed: " + (errors.back().trim_prefix("error: ") if not errors.is_empty() else log.strip_edges().right(300))
		_status.add_theme_color_override("font_color", Hud.DANGER)
		printerr(log)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key := event as InputEventKey
	if key.keycode == KEY_F5 or (key.keycode in [KEY_ENTER, KEY_KP_ENTER] and key.ctrl_pressed):
		_on_start()
		accept_event()
	elif key.keycode == KEY_ESCAPE and _recording == null:
		get_tree().quit()


func _exit_tree() -> void:
	if _recording != null:
		_recording.wait_to_finish()


## The screen when the battle data can't load: the reason and how to fix it.
func _show_error(message: String) -> void:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 20)
	add_child(box)
	box.add_child(MenuTheme.title("COBBLESEUM", 72, Hud.GOLD))
	var label := Label.new()
	label.text = message
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 1200
	box.add_child(label)
	var quit := Button.new()
	quit.text = "Quit"
	quit.pressed.connect(func() -> void: get_tree().quit(1))
	box.add_child(quit)
	box.position -= box.get_combined_minimum_size() * 0.5
	quit.grab_focus()
	printerr("error: " + message)


func _option(row: HBoxContainer, caption: String, width: float) -> OptionButton:
	row.add_child(_caption(caption))
	var option := OptionButton.new()
	option.custom_minimum_size.x = width
	option.fit_to_longest_item = false
	option.clip_text = true
	row.add_child(option)
	return option


func _caption(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", MenuTheme.MUTED)
	return label


func _add(option: OptionButton, text: String, value: String) -> void:
	option.add_item(text)
	option.set_item_metadata(option.item_count - 1, value)


func _choose(option: OptionButton, value: String) -> void:
	for index in option.item_count:
		if str(option.get_item_metadata(index)) == value:
			option.select(index)
			return
	option.select(0)


static func _value(option: OptionButton) -> String:
	return str(option.get_item_metadata(option.selected)) if option.selected >= 0 else ""


static func _start_style(colour: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(16)
	box.content_margin_left = 20
	box.content_margin_right = 20
	return box
