extends SceneTree
## The collector needs real through-flow, even with no fuel in the main tank.

const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Game := preload("res://main.tscn")
const Star := Catalog.STAR_ID
const Giant := Catalog.GAS_GIANT_ID
const Step := Fixture.STEP

var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_limits(Star, Catalog.SCOOP_SPEED)
	_limits(Giant, Catalog.GAS_SCOOP_SPEED)
	_precision()
	_heat()
	_hot_giant_pass()
	await _controls()
	print("Collector flow and thermal limits: %d checks, %d failures" % [checks, failures.size()])
	for label: String in failures:
		printerr(label)
	quit(0 if failures.is_empty() else 1)


func _at(body: int) -> Flight:
	var pilot := Flight.new()
	Fixture.launch(pilot)
	pilot.select_target(body)
	pilot.position = pilot.target_contact(body)
	pilot.velocity = pilot.target_velocity(body)
	if body == Giant:
		pilot.velocity = pilot.atmosphere_status().drift
	return pilot


func _limits(body: int, maximum: float) -> void:
	var pilot := _at(body)
	var flow := pilot.velocity
	var minimum := Catalog.SCOOP_MIN_SPEED
	for speed: float in [0.0, minimum - 0.1, minimum, maximum, maximum + 0.1]:
		# The cloud belt rotates around Y, so changing Y alone preserves the drift.
		pilot.velocity = flow + Vector3.UP * speed
		var reading := pilot.scoop_status()
		var valid := speed >= minimum and speed <= maximum
		_check(reading.body == body and is_equal_approx(reading.relative_speed, speed)
			and reading.min_speed == minimum and reading.max_speed == maximum,
			"Velocity is measured in the medium, body %s at %s m/s" % [body, speed])
		_check(reading.ok == valid and pilot.scoop_action() == valid and pilot.scooping == valid,
			"Intake rate limits are inclusive, body %s at %s m/s" % [body, speed])
		if valid:
			pilot.scoop_action()
		else:
			var verb := "Ускорьтесь" if speed < minimum else "Замедлитесь"
			_check(verb in reading.reason and "6–%d" % maximum in reading.reason,
				"Blocked intake gives direction and both limits")
	pilot.velocity = flow + Vector3.UP * 14.0
	_check(pilot.scoop_action(), "Begin a controlled pass")
	pilot.update(0.1, Vector2.ZERO, 0.0, false, false)
	_check(pilot.scoop_status().progress > 0.0, "Intake progresses with moving gas")
	pilot.update(0.8, Vector2.ZERO, 0.0, false, true)
	_check(not pilot.scooping and pilot.scoop_status().progress == 0.0
		and pilot.mining.cargo_amount(Economy.HYDROGEN) == 0,
		"Braking below the minimum stops collection before a partial canister has value")


func _precision() -> void:
	var pilot := _at(Star)
	pilot.yaw = 0.0
	pilot.pitch = 0.0
	pilot.velocity = pilot.forward() * 6.1
	pilot.toggle_speed_hold()
	pilot.adjust_speed_hold(6.1)
	var before := pilot.ship.fuel
	_check(pilot.scoop_action(), "A fractional speed request just above the lower limit is valid")
	pilot.update(1.0, Vector2.ZERO, 0.0, false, false)
	_check(pilot.scooping and pilot.ship.fuel == before,
		"Float precision in a 6.1 m/s drift does not burn fuel on every tick")
	pilot.adjust_speed_hold(2.0)
	pilot.update(0.5, Vector2.ZERO, 0.0, false, false)
	_check(pilot.ship.fuel < before and pilot.scoop_status().relative_speed > 8.0,
		"A real correction still changes speed and consumes fuel")


func _heat() -> void:
	var star := _at(Star)
	var baseline := star._heat_target()
	star.velocity = Vector3.RIGHT * 8.0
	_check(star.scoop_action(), "Start a cool stellar pass")
	var ordinary := star._heat_target()
	star.velocity = Vector3.RIGHT * 36.0
	_check(star._heat_target() > ordinary and ordinary > baseline,
		"At a fixed radius the open inlet adds more thermal load at high speed")
	star.scoop_action()
	_check(is_equal_approx(star._heat_target(), baseline),
		"Closing the inlet removes its heat source without changing the radiation field")
	var giant := _at(Giant)
	giant.velocity += Vector3.UP * 32.0
	var air := giant.atmosphere_status()
	var idle := giant._entry_heat_target(air)
	_check(giant.scoop_action(), "Start atmospheric skimming")
	var loaded := giant._entry_heat_target(air)
	giant.ship.heat_shield = true
	_check(loaded > idle and is_equal_approx(giant._entry_heat_target(air), loaded * giant.ship.entry_heat_factor()),
		"The shield reduces the combined ram and collector load")
	giant.ship.heat_shield = false
	giant.entry_heat = Flight.HEAT_SCOOP_LIMIT
	giant._collect_fuel(Step)
	_check(not giant.scooping and not giant.scoop_action() and giant.mining.cargo_amount(Economy.HYDROGEN) == 0,
		"At the cutoff no extra hydrogen enters the hold")


func _hot_giant_pass() -> void:
	for shielded: bool in [false, true]:
		var pilot := _at(Giant)
		# Skim the dense edge at the same airspeed on both passes. Neither
		# altitude nor heat is forced after the approach begins.
		var distance := float(Catalog.site(Giant).radius) + Flight.GAS_SCOOP_MIN_ALTITUDE + 0.25
		pilot.position = pilot.target_position(Giant) + Vector3.BACK * distance + Vector3.RIGHT * 42.0
		pilot.yaw = PI * 0.5
		pilot.pitch = 0.0
		pilot.velocity = pilot.target_velocity(Giant) + pilot.forward() * 33.4
		pilot.speed_hold.set_speed(33.4)
		pilot.speed_hold.set_enabled(true)
		pilot.ship.heat_shield = shielded
		_check(pilot.scoop_action(), "Begin the low-altitude giant pass")
		var peak := 0.0
		for i in range(300):
			pilot.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
			peak = maxf(peak, pilot.entry_heat)
			if not pilot.scooping:
				break
		if shielded:
			_check(peak > 35.0 and peak < Flight.HEAT_SCOOP_SLOW and pilot.scooping
				and pilot.mining.cargo_amount(Economy.HYDROGEN) == 4,
				"Shielded collector completes four canisters in five seconds without throttling")
		else:
			_check(peak >= Flight.HEAT_SCOOP_LIMIT and not pilot.scooping and pilot.status_event == "scoop_stop"
				and "перегрет" in pilot.status_message and pilot.mining.cargo_amount(Economy.HYDROGEN) == 1,
				"At the same airspeed thermal protection shuts the bare collector, keeping the full canister")


func _controls() -> void:
	var game := Game.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var pilot := _at(Star)
	game.flight = pilot
	game._update_display(0.0)
	var hud: Node = game._hud
	hud.set_compact_mode(true)
	game._update_display(0.0)
	await process_frame
	_check(hud._actions["scoop"].disabled and hud._guidance.visible and "Ускорьтесь" in hud._guidance.text
		and "6–38" in hud._guidance.text, "Compact HUD explains why the stationary scoop is blocked")
	pilot.velocity = Vector3.RIGHT * 8.0
	game._update_display(0.0)
	_check(not hud._actions["scoop"].disabled and "6–38" in hud._guidance.text, "HUD and active speed band agree")
	game._handle_action("scoop")
	game._update_display(0.0)
	_check(pilot.scooping and hud._guidance.visible and "кан." in hud._guidance.text and "6–38" in hud._guidance.text,
		"Compact flight keeps cargo progress and speed limits visible during collection")
	game.queue_free()
	await process_frame


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
