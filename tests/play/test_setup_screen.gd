extends TestCase
## The setup screen builds battles through the same flags as the command line (SetupScreen).

const SPECIES := {
	"squirtle": {"name": "Squirtle", "types": ["Water"], "baseStats": {"hp": 44, "atk": 48, "def": 65, "spa": 50, "spd": 64, "spe": 43}},
	"charmander": {"name": "Charmander", "types": ["Fire"], "baseStats": {"hp": 39, "atk": 52, "def": 43, "spa": 60, "spd": 50, "spe": 65}},
}
const MOVES := {
	"watergun": {"name": "Water Gun", "category": "Special", "type": "Water", "basePower": 40, "accuracy": 100, "pp": 25, "priority": 0, "flags": {}, "target": "normal"},
	"ember": {"name": "Ember", "category": "Special", "type": "Fire", "basePower": 40, "accuracy": 100, "pp": 25, "priority": 0, "flags": {}, "target": "normal"},
}


func _member(species: String, extra := {}) -> Dictionary:
	var member := SetupSide.DEFAULT_MEMBER.duplicate()
	member.species = species
	member.merge(extra, true)
	return member


func _setup(mode: String, a := {}, b := {}, battle := {}) -> Dictionary:
	var setup := {"mode": mode, "sides": [_member("squirtle", a), _member("charmander", b)], "arena": "", "weather": "", "seed": ""}
	setup.merge(battle, true)
	return setup


func test_defaults_build_the_plain_flags() -> void:
	assert_eq(SetupScreen.flags_for(_setup("watch")), {"watch": "squirtle", "vs": "charmander", "ai": "ranked", "vs-ai": "ranked"})
	assert_eq(SetupScreen.flags_for(_setup("play", {}, {"ai": "hard"})), {"play": "squirtle", "vs": "charmander", "ai": "hard"},
		"in play, --ai is the foe's")
	assert_eq(SetupScreen.flags_for(_setup("record", {"ai": "easy"})).get("ai"), "easy", "record is an AI battle")


func test_every_choice_reaches_the_spec() -> void:
	var setup := _setup("watch", {"ai": "hard", "form": "base", "shiny": "yes", "ability": "torrent", "item": "none", "moves": "Water Gun"},
		{"ai": "easy", "moves": "ember", "ability": "none"}, {"arena": "volcano", "weather": "rain", "seed": "42"})
	var spec := SpecFlags.to_spec(SetupScreen.flags_for(setup))
	assert_eq(spec, {"seed": 42, "arena": "volcano", "weather": "rain", "fighters": [
		{"species": "squirtle", "ai": "hard", "form": "", "shiny": true, "ability": "torrent", "item": "", "moves": ["watergun"]},
		{"species": "charmander", "ai": "easy", "shiny": false, "ability": "", "moves": ["ember"]},
	]})


func test_shiny_left_to_the_seed_on_both_sides_stays_rolled() -> void:
	assert_false(SetupScreen.flags_for(_setup("watch")).has("shiny"))
	assert_eq(SetupScreen.flags_for(_setup("watch", {}, {"shiny": "yes"})).shiny, "b")
	assert_eq(SetupScreen.flags_for(_setup("watch", {"shiny": "no"}, {"shiny": "no"})).shiny, "none")


func test_problems_are_the_command_line_s() -> void:
	var data := BattleData.new(SPECIES, MOVES, {})
	assert_eq(SetupScreen.problem_for(SetupScreen.flags_for(_setup("watch")), data), "")
	var problem := SetupScreen.problem_for(SetupScreen.flags_for(_setup("watch", {"moves": "watergn"})), data)
	assert_true(problem.contains("did you mean watergun"), problem)
	assert_true(SetupScreen.problem_for(SetupScreen.flags_for(_setup("watch", {}, {}, {"seed": "x"})), data).contains("--seed"))


func test_the_command_line_shown_runs_the_same_battle() -> void:
	var args := SpecFlags.to_args(SetupScreen.flags_for(_setup("watch", {"moves": "water gun"}, {}, {"seed": "3"})))
	assert_eq(SetupScreen.command_line(args, false),
		"godot --path . -- --watch=squirtle --vs=charmander --ai=ranked --vs-ai=ranked --seed=3 \"--moves=water gun\"")
	assert_true(SetupScreen.command_line(args, true).begins_with("godot --headless --path . --script res://tools/record.gd -- --watch="))
	assert_eq(SpecFlags.parse(args).flags, SetupScreen.flags_for(_setup("watch", {"moves": "water gun"}, {}, {"seed": "3"})),
		"the arguments the battle view gets parse back to the same flags")


func test_a_bench_becomes_the_team_flag() -> void:
	var flags := SetupScreen.flags_for(_setup("watch", {"bench": "charmander"}, {"bench": "squirtle,charmander"}))
	assert_eq(flags.team, "squirtle,charmander")
	assert_eq(flags["vs-team"], "charmander,squirtle,charmander")
	var spec := SpecFlags.to_spec(flags)
	assert_eq(Battle.members_of(spec.fighters[1]).size(), 3)


func test_doubles_becomes_the_doubles_flag() -> void:
	var flags := SetupScreen.flags_for(_setup("watch", {"bench": "charmander"}, {"bench": "squirtle"}, {"doubles": true}))
	assert_true(flags.has("doubles"))
	assert_true(SpecFlags.to_spec(flags).doubles)
	assert_false(SetupScreen.flags_for(_setup("watch")).has("doubles"))


func test_the_battle_modes_fit_the_window() -> void:
	var window := Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"), ProjectSettings.get_setting("display/window/size/viewport_height"))
	UiFonts.use_by_default()
	# Built without _ready(), which needs the asset cache, and laid out inside the tree, where
	# controls find their theme and fonts.
	var host := Control.new()
	host.theme = MenuTheme.build()
	(Engine.get_main_loop() as SceneTree).root.add_child(host)
	var screen := SetupScreen.new()
	screen._data = BattleData.new(SPECIES, MOVES, {}, {})
	screen._build()
	var content: Control = screen._sides_row.get_parent()
	screen.remove_child(content)
	host.add_child(content)
	# Not tournament mode, whose wrapped text has no height until it's laid out.
	for mode: String in ["watch", "play", "record"]:
		screen._record_options.visible = mode == "record"
		# More lines than either label shows.
		screen._status.text = "\n".join(["A", "B", "C"])
		screen._command.text = "\n".join(["A", "B", "C"])
		var needed := content.get_combined_minimum_size()
		var room := window - Vector2.ONE * 2.0 * SetupScreen.MARGIN
		assert_true(needed.y > 500.0, "%s is measured with its theme: %s" % [mode, needed])
		assert_true(needed.x <= room.x and needed.y <= room.y, "%s needs %s of %s" % [mode, needed, room])
	host.free()
	screen.free()
