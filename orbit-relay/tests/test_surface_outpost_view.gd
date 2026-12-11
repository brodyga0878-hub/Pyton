extends SceneTree
const OutpostView=preload("res://scripts/surface_outpost_view.gd")
const OutpostPanel=preload("res://scripts/surface_outpost_panel.gd")
const Economy=preload("res://scripts/port_economy.gd")
var checks:=0
var failures:Array[String]=[]
var requests:Array[Array]=[]
class Pilot extends RefCounted:
 var state:Dictionary={}
 func surface_outpost_status()->Dictionary:return state.duplicate(true)
func _initialize()->void:run.call_deferred()
func expect(ok:bool,message:String)->void:
 checks+=1
 if not ok:failures.append(message)
func settled()->void:
 for tick in range(3):await process_frame
func touch(view:SubViewport,point:Vector2,pressed:bool)->void:
 var event:=InputEventScreenTouch.new();event.index=29;event.position=point;event.pressed=pressed;view.push_input(event,true)
func tap(view:SubViewport,button:Button)->void:
 expect(button.is_visible_in_tree() and not button.disabled and view.get_visible_rect().encloses(button.get_global_rect()),"An enabled outpost action is a visible reachable touch")
 touch(view,button.get_global_rect().get_center(),true);touch(view,button.get_global_rect().get_center(),false)
func geometry()->void:
 var view:=OutpostView.new();root.add_child(view)
 var axes:=Basis.from_euler(Vector3(.2,.3,-.4))
 var state:Dictionary={"stage":1,"position":Vector3(10,20,30),"basis":axes,"same_system":true,"capacity":96,"stored":48}
 var before:=state.duplicate(true)
 view.sync(state,0)
 expect(view.visible and view._beacon.visible and not view._warehouse.visible,"Beacon stage renders only the original beacon")
 expect(view.transform==Transform3D(axes,state.position) and view.basis.y==axes.y,"Canonical world Y-up terrain pose is used without a ship-height bias")
 state.stage=2
 for quality:int in [0,1,2,0]:
  view.sync(state,quality)
  var correct:=true
  for part:Node3D in view._details:correct=correct and part.visible==(quality>=int(part.get_meta("minimum_profile")))
  expect(correct and view._warehouse.visible and view.position==state.position,"Visual tier changes detail without moving the base or changing its stage")
 expect(view._warehouse.position==Vector3(1.60,1.55,0),"Warehouse stays within the3m footprint and raises the floor above admitted terrain variation")
 expect(is_equal_approx(view._gauge.scale.y,.54),"The visible warehouse gauge reflects actual half-full stock")
 var all_nodes:Array[Node]=[view]
 var colliders:=0;var lights:=0;var rendered:=0
 while not all_nodes.is_empty():
  var node:Node=all_nodes.pop_back();all_nodes.append_array(node.get_children())
  if node is CollisionObject3D:colliders+=1
  if node is Light3D:lights+=1
  if node is GeometryInstance3D:rendered+=1
 expect(colliders==0 and lights==0 and rendered<24,"Original outpost uses bounded shared visual geometry without new physics/light nodes")
 state.same_system=false;view.sync(state)
 expect(not view.visible,"Saved base is hidden outside its actual system")
 state.same_system=true;state.position=Vector3.INF;view.sync(state)
 expect(not view.visible,"Unavailable world pose cannot render invalid geometry")
 expect(before.stage==1 and before.stored==48,"View calls do not mutate the source stock snapshot")
 view.queue_free();await settled()
func interface(size:Vector2i)->void:
 var viewport:=SubViewport.new();viewport.size=size;root.add_child(viewport)
 var pilot:=Pilot.new();pilot.state={"available":true,"stage":0,"site_name":"Ледяная луна","cargo":{"ore":14,"circuits":6},"stock":{},"can_build_beacon":true,"can_build_warehouse":false,"can_transfer":false,"stored":0,"capacity":0,"reason":"Можно установить маяк"}
 var panel:=OutpostPanel.new();viewport.add_child(panel);panel.action_requested.connect(func(action:String,good:String,count:int)->void:requests.append([action,good,count]));panel.open(pilot);await settled()
 expect(viewport.get_visible_rect().encloses(panel._panel.get_global_rect()),"Compact construction sheet fits viewport%s"%size)
 expect(panel._cost.text.contains("14/4") and panel._cost.text.contains("6/2"),"Construction shows real available material counts against beacon costs")
 var count:=requests.size();tap(viewport,panel._build_button);await settled()
 expect(requests.size()==count+1 and requests.back()==["beacon","",1],"Actual touch requests the beacon action once")
 touch(viewport,panel._build_button.get_global_rect().get_center(),true);pilot.state.can_build_beacon=false;touch(viewport,panel._build_button.get_global_rect().get_center(),false)
 expect(requests.size()==count+1,"A held build gesture is rechecked when materials or permissions change")
 pilot.state.stage=1;pilot.state.can_build_warehouse=true;panel.refresh();await settled()
 expect(panel._build_button.text.contains("склад") and panel._cost.text.contains("14/8"),"Warehouse upgrade has a separate clear material quote")
 tap(viewport,panel._build_button);await settled();expect(requests.back()==["warehouse","",1],"Upgrade uses the actual warehouse action key")
 pilot.state.stage=2;pilot.state.capacity=96;pilot.state.stored=2;pilot.state.stock={"ore":2};pilot.state.can_transfer=true;pilot.state.cargo_free=2;pilot.state.cargo={}
 for good:String in Economy.GOODS:pilot.state.cargo[good]=3
 panel.refresh();await settled()
 expect(viewport.get_visible_rect().encloses(panel._panel.get_global_rect()) and panel._scroll.get_v_scroll_bar().visible,"Full stock list stays inside the device and scrolls")
 var store:Button=panel._rows.ore.store;var withdraw:Button=panel._rows.ore.withdraw
 expect(panel._rows.ore.amount.text=="3 / 2","Available pilot cargo and persistent local stock are distinct")
 count=requests.size();tap(viewport,store);await settled();expect(requests.size()==count+1 and requests.back()==["store","ore",1],"Deposit requests exactly one named cargo unit")
 var start:=store.get_global_rect().get_center();touch(viewport,start,true)
 var drag:=InputEventScreenDrag.new();drag.index=29;drag.position=start-Vector2(0,90);drag.relative=Vector2(0,-90);viewport.push_input(drag,true);touch(viewport,drag.position,false);await settled()
 expect(panel._scroll.scroll_vertical>0 and requests.size()==count+1,"Swiping from a cargo button scrolls without transferring goods")
 expect(panel._button_at(store.get_global_rect().get_center())!=store,"Scrolled-out cargo controls are clipped from touch hit testing")
 panel._scroll.scroll_vertical=0;await settled();count=requests.size();tap(viewport,withdraw);await settled();expect(requests.size()==count+1 and requests.back()==["withdraw","ore",1],"Withdrawal requests exactly one stored unit")
 pilot.state.cargo_free=0;panel.refresh();await settled();expect(withdraw.disabled,"Full pilot cargo disables warehouse withdrawal")
 pilot.state.cargo_free=2;pilot.state.available=false;panel.refresh();await settled();expect(store.disabled and withdraw.disabled,"Leaving EVA access disables all stock actions")
 count=requests.size();panel._request("store","ore");panel.close();panel._request("beacon","")
 expect(requests.size()==count and not panel.is_open(),"Unavailable and closed panels cannot issue actions")
 viewport.queue_free();await settled()
func run()->void:
 await geometry()
 await interface(Vector2i(1280,720))
 await interface(Vector2i(854,480))
 for failure:String in failures:printerr(failure)
 print("Surface outpost view/interface: %d checks, %d failures"%[checks,failures.size()]);quit(int(not failures.is_empty()))
