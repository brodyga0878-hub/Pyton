extends SceneTree
const View=preload("res://scripts/flight_view.gd")
const Flight=preload("res://scripts/flight_sim.gd")
const Catalog=preload("res://scripts/sector_catalog.gd")
const Terrain=preload("res://scripts/surface_terrain.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void:run.call_deferred()
func expect(ok:bool,message:String)->void:
 checks+=1
 if not ok:failures.append(message)
func run()->void:
 var view:=View.new();root.add_child(view)
 var sim:=Flight.new();view.sync(sim,0.0)
 var original:=sim.snapshot()
 var contact:=Terrain.point(2,Vector3(0.2,0.4,0.7).normalized())
 var count:=0
 for station:Node3D in view._stations.values():
  var tiers:Array[Node3D]=[]
  for index in range(3):
   var tier:Node3D=station.get_node_or_null("StationStructureTier%d"%index)
   expect(tier!=null,"Orbital station has grouped original geometry tier%d"%index)
   if tier!=null:tiers.append(tier)
  if tiers.size()!=3:continue
  count+=1
  expect(tiers[0].get_child_count()==2 and tiers[1].get_child_count()==2 and tiers[2].get_child_count()==3,"Station additions use seven shared bounded batches")
  var members:Array[int]=[]
  for tier:Node3D in tiers:
   var instances:=0
   for item:MultiMeshInstance3D in tier.get_children():
    instances+=item.multimesh.instance_count
    expect(item.get_child_count()==0,"Pure visual batch carries no collider or child runtime")
   members.append(instances)
  expect(members==[9,16,96],"Each original station has fixed9/16/96 decorative pieces")
  for quality:int in [0,1,2,0]:
   view.set_visual_profile(quality)
   expect(tiers[0].visible and tiers[1].visible==(quality>=1) and tiers[2].visible==(quality>=2),"All three geometry profiles switch the intended tiers")
  if DisplayServer.get_name()!="headless":
   var lenses:MultiMesh=tiers[0].get_child(1).multimesh
   for index in range(lenses.instance_count):
    var at:=lenses.get_instance_transform(index).origin
    expect(Vector2(at.x,at.y).length()>6.5,"All beacon lenses leave the actual docking opening clear")
 expect(count==3,"Home orbital stations including ring variant receive the same profile policy")
 var giant:Dictionary=view._gas_giant_views[Catalog.GAS_GIANT_ID]
 var gas:ShaderMaterial=giant.material
 var radius:float=Catalog.site(Catalog.GAS_GIANT_ID).radius
 expect(is_equal_approx(float(gas.get_shader_parameter("cloud_radius")),radius),"Real giant cloud transition is scaled to its actual body radius")
 var gas_mesh:Mesh=giant.planet.get_child(0).mesh
 var gas_center:Vector3=giant.planet.position
 for quality:int in [0,1,2,0]:
  view.set_visual_profile(quality)
  expect(gas.get_shader_parameter("cloud_quality")==quality and giant.planet.get_child(0).mesh==gas_mesh,"Weather quality changes keep the identical physical globe mesh")
 view.set_visual_profile(2)
 view._sync_gas_lighting(giant,23.0)
 var phase:float=gas.get_shader_parameter("weather_phase")
 view._sync_gas_lighting(giant,23.01)
 expect(float(gas.get_shader_parameter("weather_phase"))>phase and giant.planet.position==gas_center,"A real fractional weather tick updates visual flow without moving the globe")
 expect(sim.snapshot()==original and Terrain.point(2,Vector3(0.2,0.4,0.7).normalized())==contact,"Station geometry leaves physics and canonical terrain unchanged")
 view.queue_free();await process_frame
 for message:String in failures:printerr(message)
 print("Graphics structure/weather: %d checks, %d failures"%[checks,failures.size()])
 quit(int(not failures.is_empty()))
