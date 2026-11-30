extends SceneTree
const C=preload("res://scripts/sector_catalog.gd")
const S=preload("res://scripts/streamed_galaxy.gd")
const O=preload("res://scripts/orbit_ephemeris.gd")
const T=preload("res://scripts/surface_terrain.gd")
const F=preload("res://scripts/flight_sim.gd")
const Fix=preload("res://tests/flight_fixture.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize():call_deferred("run")
func expect(ok:bool,label:String)->bool:
 checks+=1
 if not ok:failures.append(label);printerr(label)
 return ok
func run():
 expect(S.RED_FAMILY_COUNT==32 and C.FIRST_STREAMED_RED_FAMILY_SITE==1764889980 and C.FIRST_RECURSIVE_MOON_SITE==1764890044 and C.GALAXY_SYSTEM_COUNT==513937857,"32 binary families append64 bodies without rebasing the existing galaxy")
 expect(not C.is_streamed_red_family(C.FIRST_STREAMED_RED_FAMILY_SITE-1) and not C.is_site_id(C.SITE_ID_LIMIT) and S.red_family_ordinal(32)==-1 and S.red_family_index(0)==-1,"New bank boundaries and outside ordinals remain strict")
 for i in range(32):
  var ordinal:=S.red_family_ordinal(i)
  var system:=C.SYSTEM_COUNT+ordinal
  var first:=C.DESTINATION_COUNT+ordinal*3
  var star:=C.FIRST_STREAMED_RED_FAMILY_SITE+i*2
  var planet:=star+1
  var old:=S.build_system(ordinal,first)
  var same:bool=C.targets_for(system).slice(0,5)==old.system.targets+[star,planet]
  for slot in range(3):same=same and C.site(first+slot)==old.sites[slot]
  expect(same and C.system_of_site(star)==system and C.system_of_site(planet)==system and C.stars_for(system)==[first,star],"Every original target and field remains unchanged in new family%d"%i)
  expect(O.orbit_parent(star)==first and O.orbit_parent(planet)==star and C.is_mine_site(planet) and T.landable(planet,Vector3.BACK),"The new rocky planet belongs to the moving secondary star, with ordinary landing and mining")
  var inner:=maxf(C.SCOOP_OUTER,float(C.site(first).gate_offset)+F.ARRIVAL_OFFSET)
  for target:int in old.system.targets:
   if target!=first:inner=maxf(inner,O.extrema(target).y+float(C.site(target).gate_offset))
  var local:=maxf(C.SCOOP_OUTER,O.extrema(planet).y+float(C.site(planet).gate_offset))
  expect(O.extrema(star).x-local>inner and O.extrema(planet).x-float(C.site(planet).gate_offset)>C.SCOOP_OUTER,"All independent orbital phases keep the secondary subsystem and its approaches outside every legacy envelope")
  var at:=O.sample(planet,12345.0)
  var before:Vector3=O.sample(planet,12344.0).position
  var after:Vector3=O.sample(planet,12346.0).position
  expect(((after-before)*0.5).distance_to(at.velocity)<0.004 and not Vector3(at.velocity).is_zero_approx() and O.orbit_points(planet).size()>3,"Parent-composed world velocity agrees with finite differences and the displayed orbit")
 var f:=F.new()
 var system:=C.SYSTEM_COUNT+S.red_family_ordinal(0)
 expect(f.scan_galaxy() and f.plan_jump(system) and Fix.depart(f),"The first binary family is reachable by the normal radio scan and physical departure")
 f.change_throttle(0.18)
 if expect(advance(f,func():return f.jump_status(system).ok,25.0) and f.start_jump() and advance(f,func():return f.system_id==system,8.0),"A real paid jump reaches the unchanged system address"):
  var planet:=C.FIRST_STREAMED_RED_FAMILY_SITE+1
  f.select_target(planet);f.set_autopilot(true)
  if expect(advance(f,func():return not f.autopilot,300.0) and f.landed_site==planet and f.ship.hull==100.0,"Existing autopilot safely lands on the planet orbiting the secondary"):
   expect(f.survey_action(planet) and f.body_dossier(planet).data.orbit_parent==planet-1,"Actual survey records the correct secondary parent")
   var cold:=F.new()
   expect(cold.restore(JSON.parse_string(JSON.stringify(f.snapshot()))) and cold.dock_action() and not cold.landed,"The stable new planetary ID cold-loads and permits ordinary takeoff")
 print("Red companion families: %d checks, %d failures"%[checks,failures.size()]);quit(int(not failures.is_empty()))
func advance(f:F,done:Callable,seconds:float)->bool:
 for tick in range(ceili(seconds/Fix.STEP)):
  if done.call():return true
  f.update(Fix.STEP,Vector2.ZERO,0.0,false,false)
 return done.call()
