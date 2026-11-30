extends SceneTree
const C = preload("res://scripts/sector_catalog.gd")
const S = preload("res://scripts/streamed_galaxy.gd")
const O = preload("res://scripts/orbit_ephemeris.gd")
const T = preload("res://scripts/surface_terrain.gd")
const Flight = preload("res://scripts/flight_sim.gd")
const Fixture = preload("res://tests/flight_fixture.gd")
var checks := 0
var failures: Array[String] = []
func _initialize() -> void: call_deferred("run")
func expect(ok: bool, label: String) -> bool:
 checks += 1
 if not ok:failures.append(label);printerr(label)
 return ok
func run() -> void:
 expect(S.ROCKY_MOON_COUNT == 64 and C.FIRST_STREAMED_ROCKY_MOON_SITE == 1764889916 and C.FIRST_STREAMED_RED_FAMILY_SITE == 1764889980 and C.STREAMED_SYSTEM_LIMIT == 513933476 and C.GALAXY_SYSTEM_COUNT == 513937857,"The finite new family appends64 dense body IDs without changing a single star-system address or count")
 expect(not C.is_streamed_rocky_moon(C.LUNAR_OUTPOST_PORT) and C.site(C.LUNAR_OUTPOST_PORT).name == "Иней" and not C.is_site_id(C.SITE_ID_LIMIT) and S.rocky_moon_ordinal(-1) == -1 and S.rocky_moon_ordinal(64) == -1 and S.rocky_moon_index(37) == -1,"Historical outpost and invalid endpoints remain outside the new bank")
 for index in range(64):
  var ordinal := S.rocky_moon_ordinal(index)
  var system := C.SYSTEM_COUNT + ordinal
  var moon := C.FIRST_STREAMED_ROCKY_MOON_SITE + index
  var giant := C.gas_giant_for(system)
  var ice := int(C.system(system).gas_moon)
  var primary := C.star_for(system)
  var site := C.site(moon)
  expect(S.rocky_moon_index(ordinal) == index and C.system_of_site(moon) == system and C.targets_for(system).back() == moon and O.orbit_parent(moon) == giant and site.resource == "ore" and C.is_mine_site(moon) and moon in C.system(system).survey_sites and T.landable(moon,Vector3.BACK),"Each permanent rocky-moon ID is a landable mining/survey target of its own gas giant (%d)"%index)
  @warning_ignore("integer_division")
  var previous := S.build_system(ordinal,primary,C.FIRST_STREAMED_MOON_SITE+(ordinal-1)/3,-1,-1,-1,giant,ice)
  if system == C.LUNAR_OUTPOST_SYSTEM:C._append_lunar_outpost(previous)
  var preserved: bool = C.targets_for(system).slice(0,-1) == previous.system.targets
  for slot in range(previous.sites.size()):preserved = preserved and C.site(previous.system.targets[slot]) == previous.sites[slot]
  expect(preserved,"Appending the new moon preserves every previous target, body field and outpost address (%d)"%index)
  var path := O.extrema(moon)
  var icy := O.extrema(ice)
  var gas := O.extrema(giant)
  var gate := maxf(float(site.gate_offset),float(site.radius)*T.MAX_RADIUS_FACTOR)
  expect(absf(path.x-path.y)<0.025 and path.x-gate > icy.y+float(C.site(ice).gate_offset),"Both independent lunar orbital bands and their full approach gates remain disjoint at every phase (%d)"%index)
  var resident := maxf(C.SCOOP_OUTER,float(C.site(primary).gate_offset)+Flight.ARRIVAL_OFFSET)
  var clear := true
  for old:int in previous.system.targets:
   if old in [primary,giant,ice]:continue
   var body := C.site(old)
   var edge := maxf(float(body.gate_offset),float(body.radius)*T.MAX_RADIUS_FACTOR)
   if C.is_port(old):clear = clear and O.extrema(old).x-edge > gas.y+path.y+gate
   else:resident=maxf(resident,radial_outer(old,primary)+edge)
  expect(clear and gas.x-path.y-gate > resident,"The whole new orbital band clears all old surfaces, gates, stellar arrival and any exterior port for all independent phases (%d)"%index)
  var now := O.sample(moon,12345.0)
  var before:Vector3=O.sample(moon,12344.0).position
  var after:Vector3=O.sample(moon,12346.0).position
  var zero:Vector3=Vector3(O.sample(moon,0.0).position)-Vector3(O.sample(giant,0.0).position)
  var complete:Vector3=Vector3(O.sample(moon,O.period(moon)).position)-Vector3(O.sample(giant,O.period(moon)).position)
  expect(Vector3(now.velocity).is_finite() and not Vector3(now.velocity).is_zero_approx() and ((after-before)*0.5).distance_to(now.velocity)<0.004 and zero.distance_to(complete)<0.025 and O.orbit_points(moon).size()>3,"Nested world velocity and the charted parent-relative circle agree with the moving ephemeris (%d)"%index)
 var saved := C.site(C.FIRST_STREAMED_ROCKY_MOON_SITE)
 for ordinal in range(1000,1000+C.MAX_CACHED_STREAMED_SYSTEMS):C.system(C.SYSTEM_COUNT+ordinal)
 expect(C.site(C.FIRST_STREAMED_ROCKY_MOON_SITE)==saved,"Cache eviction preserves the same permanent rocky moon")
 voyage()
 print("Rocky gas-moon family: %d checks, %d failures"%[checks,failures.size()])
 quit(int(not failures.is_empty()))
func radial_outer(site:int,primary:int)->float:
 var extent:=0.0
 for depth in range(4):
  if site==primary:return extent
  extent+=O.extrema(site).y
  site=O.orbit_parent(site)
  if site<0:return extent
 return INF
func advance(sim:Flight,done:Callable,seconds:float)->bool:
 for tick in range(ceili(seconds/Fixture.STEP)):
  if done.call():return true
  sim.update(Fixture.STEP,Vector2.ZERO,0.0,false,false)
 return done.call()
func voyage()->void:
 var sim:=Flight.new()
 var system:=C.LUNAR_OUTPOST_SYSTEM
 var moon:=C.FIRST_STREAMED_ROCKY_MOON_SITE
 if not expect(sim.scan_galaxy() and sim.plan_jump(system) and Fixture.depart(sim),"Normal scanner and physical departure reach the new family's genuinely accessible system"):return
 sim.change_throttle(0.18)
 if not expect(advance(sim,func()->bool:return sim.jump_status(system).ok,25.0) and sim.start_jump() and advance(sim,func()->bool:return sim.system_id==system,8.0),"The default ship pays and completes an ordinary jump to the existing system"):return
 expect(sim.select_target(moon),"Ordinary target selection exposes the newly charted rocky satellite")
 sim.set_autopilot(true)
 if not expect(advance(sim,func()->bool:return not sim.autopilot,240.0) and sim.landed_site==moon and sim.ship.hull==100.0,"Existing autopilot physically approaches and lands on the new rocky moon intact"):return
 expect(sim.survey_action(moon) and sim.body_dossier(moon).data.orbit_parent==C.gas_giant_for(system),"Actual landed survey records the gas giant as the new moon's parent")
 var state:=JSON.parse_string(JSON.stringify(sim.snapshot())) as Dictionary
 var cold:=Flight.new()
 expect(cold.restore(state) and cold.landed_site==moon and cold.dock_action() and not cold.landed,"The new stable body ID survives a normal cold save and permits ordinary takeoff")
