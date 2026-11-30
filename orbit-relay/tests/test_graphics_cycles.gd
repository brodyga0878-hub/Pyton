extends SceneTree
const View=preload("res://scripts/flight_view.gd")
const Body=preload("res://scripts/asteroid_view.gd")
const Catalog=preload("res://scripts/sector_catalog.gd")
const Ships=preload("res://scripts/ship_systems.gd")
const Terrain=preload("res://scripts/surface_terrain.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize()->void:run.call_deferred()
func expect(ok:bool,message:String)->void:
 checks+=1
 if not ok:failures.append(message)
func tiers(parent:Node3D,prefix:String,view:Node3D)->void:
 var groups:Array[Node3D]=[]
 for index in range(3):
  var group:Node3D=parent.get_node_or_null(prefix+str(index))
  expect(group!=null,"Representative model has grouped visual tier"+str(index))
  if group!=null:groups.append(group)
 if groups.size()!=3:return
 for quality:int in [0,1,2,0]:
  view.set_visual_profile(quality)
  expect(groups[0].visible and groups[1].visible==(quality>=1) and groups[2].visible==(quality>=2),"Representative model responds to economy/standard/high graphics")
 for group:Node3D in groups:
  for batch:MultiMeshInstance3D in group.get_children():
   expect(batch.multimesh.instance_count>0 and batch.multimesh.instance_count<=48 and batch.get_child_count()==0,"Bounded shared visual batch has no added collider")
func run()->void:
 var view:=View.new();root.add_child(view);view.build();view._load_sector(Catalog.HOME_SYSTEM)
 var hull_count:=0
 for hull:String in Ships.HULLS:
  view._build_ship_model(hull)
  tiers(view._ship,"HullServiceTier",view)
  expect(not view._ship_finishes.is_empty() and is_instance_valid(view._landing_gear),"Hull service details preserve the actual hull finishes and landing gear")
  hull_count+=1
  await process_frame
 expect(hull_count==11,"All11 current player hulls receive service hardware, not only the starter")
 var globe:Node3D=view._gas_giant_views[Catalog.GAS_GIANT_ID].planet
 var gas_mesh:SphereMesh=globe.get_child(0).mesh
 var gas_radius:=gas_mesh.radius
 view._atmosphere.setup(Catalog.HOME_SYSTEM)
 var atmosphere_mesh:SphereMesh=view._atmosphere._shell_meshes[Catalog.GAS_GIANT_ID]
 var shell_radius:=atmosphere_mesh.radius
 for quality:int in [0,1,2,0]:
  view.set_visual_profile(quality)
  expect(gas_mesh.radial_segments==[48,80,128][quality] and gas_mesh.rings==[24,40,64][quality],"Huge gas globe has the intended bounded geometry profile")
  expect(atmosphere_mesh.radial_segments==[32,56,96][quality] and atmosphere_mesh.rings==[18,30,50][quality],"Actual atmosphere shell follows its bounded geometry profile")
  expect(gas_mesh.radius==gas_radius and atmosphere_mesh.radius==shell_radius,"A profile changes fidelity without changing body or atmosphere radii")
 view._load_sector(Catalog.VELAR_SYSTEM)
 for id:int in [Catalog.GROUND_PAD,Catalog.GROUND_HANGAR]:
  tiers(view._stations[id],"GroundServiceTier",view)
 for id:int in [2,6,Catalog.TERRACE_ID,Catalog.FIRST_STREAMED_ROCKY_MOON_SITE]:
  var body:=Body.new();root.add_child(body);body.build(Catalog.site(id),id)
  var mesh:ArrayMesh=body.get_child(0).mesh
  var vertices:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
  var bytes:=vertices.to_byte_array()
  var point:=Terrain.point(id,Vector3(0.2,0.4,0.7).normalized())
  var limit:float=body._surface_paint.get_shader_parameter("micro_normal_limit")
  expect(limit>0 and limit<=0.12,"Real rock/ice detail bounds micro-normal tilt below shadow instability")
  expect(is_equal_approx(limit,0.08 if body._icy else 0.12),"Icy relief uses the gentler material slope policy")
  for quality:int in [0,1,2,0]:
   body.set_visual_profile(quality)
   var actual:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
   expect(body.get_child(0).mesh==mesh and actual.to_byte_array()==bytes and Terrain.point(id,Vector3(0.2,0.4,0.7).normalized())==point,"Material fidelity preserves every mesh vertex and canonical contact")
  body.queue_free();await process_frame
 view.queue_free();await process_frame
 for failure:String in failures:printerr(failure)
 print("Graphics comparable cycles: %d checks, %d failures"%[checks,failures.size()]);quit(int(not failures.is_empty()))
