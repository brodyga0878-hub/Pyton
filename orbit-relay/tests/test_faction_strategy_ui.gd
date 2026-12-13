extends SceneTree

const Board=preload("res://scripts/expansion_board.gd")
const Catalog=preload("res://scripts/sector_catalog.gd")
const Factions=preload("res://scripts/faction_fronts.gd")
var checks:=0
var failures:Array[String]=[]
var requested:Array[int]=[]

class StatusFlight extends "res://scripts/flight_sim.gd":
 var display_rows:Array[Dictionary]=[]
 func faction_strategy_status()->Array[Dictionary]:return display_rows.duplicate(true)

class BoardGame extends "res://scripts/main.gd":
 func _save(_keep_backup:bool=false)->void:pass

func _initialize()->void:run.call_deferred()
func expect(ok:bool,message:String)->bool:
 checks+=1
 if not ok:failures.append(message)
 return ok
func settled()->void:
 for tick in range(3):await process_frame
func touch(view:SubViewport,point:Vector2,pressed:bool)->void:
 var event:=InputEventScreenTouch.new();event.index=27;event.position=point;event.pressed=pressed;view.push_input(event,true)
func tap(view:SubViewport,button:Button,caption:String)->void:
 if not expect(button.is_visible_in_tree() and not button.disabled and view.get_visible_rect().encloses(button.get_global_rect()),"Visible reachable touch: "+caption):return
 touch(view,button.get_global_rect().get_center(),true);touch(view,button.get_global_rect().get_center(),false)
func rows()->Array[Dictionary]:
 var result:Array[Dictionary]=[]
 for id in range(2):
  result.append({"id":id,"name":Factions.faction_name(id),"credits":600+id*25,"stage":"scouting" if id==0 else "transit","stage_label":"Разведка" if id==0 else "Снабжение в пути","goal_system":Catalog.HEATHER_SYSTEM if id==0 else Catalog.VELAR_SYSTEM,"goal_port":-1,"scout_progress":1,"scout_total":2,"requirements":{"ore":4,"circuits":2},"delivered":{"ore":2},"shipment":{} if id==0 else {"goods":{"ice":6,"circuits":2}},"next_at":120.0+id*30,"eta":120.0+id*30,"completed_ports":[] if id==0 else [10],"can_route":id==1,"route_port":-1 if id==0 else 10})
 return result
func reveal(board:CanvasLayer,button:Button)->void:
 var clip:Rect2=board._strategy_scroll.get_global_rect()
 var rect:=button.get_global_rect()
 board._strategy_scroll.scroll_vertical+=ceili(rect.end.y-clip.end.y+8) if rect.end.y>clip.end.y else mini(0,floori(rect.position.y-clip.position.y-8))
 await settled()
func test_board(size:Vector2i)->void:
 var view:=SubViewport.new();view.size=size;root.add_child(view)
 var pilot:=StatusFlight.new();pilot.display_rows=rows()
 var board:=Board.new();view.add_child(board);board.open(pilot)
 board.strategy_route_requested.connect(func(id:int)->void:requested.append(id))
 var before:=pilot.snapshot()
 await settled();tap(view,board._strategy_tab,"Фракции");await settled()
 expect(board._strategy_scroll.visible and not board._fronts_content.visible and board._project_panel.visible,"Optional overview preserves the selected expedition page")
 expect(board._strategy_rows.size()==2 and board._strategy_rows[0].budget.text.contains("600") and board._strategy_rows[1].budget.text.contains("625"),"Two rows display the actual supplied faction budgets")
 expect(board._strategy_rows[0].goal.text.contains("неизвестная") and not board._strategy_rows[0].goal.text.contains(str(Catalog.system(Catalog.HEATHER_SYSTEM).name)),"Unknown strategy goals do not disclose unexplored system names")
 expect(board._strategy_rows[0].supplies.text.contains("2/4") and board._strategy_rows[1].supplies.text.contains("Груз в пути") and board._strategy_rows[1].supplies.text.contains("×6"),"Current deliveries and real shipment quantities are separate readable fields")
 expect(board._strategy_rows[0].schedule.text.contains("2:00") and board._strategy_rows[1].schedule.text.contains("Прибытие"),"Scheduled phase/arrival includes countdown and calendar")
 expect(not board._strategy_rows[0].policy.visible and not board._strategy_rows[1].supplier.visible,"No empty placeholders when older status objects omit optional procurement details")
 pilot.display_rows[0].policy_label="Приоритет · Добыча руды"
 pilot.display_rows[0].policy_result="Добыто 8 ед. · Израсходовано 12 микросхем"
 pilot.display_rows[1].shipment.merge({"reserve":true,"cost":289,"freight_fee":30,"source_port":1})
 board.refresh();await settled()
 expect(board._strategy_rows[0].policy.text==pilot.display_rows[0].policy_label and board._strategy_rows[0].outcome.text==pilot.display_rows[0].policy_result and board._strategy_rows[0].policy.visible,"Each faction shows both its current economic priority and its measured result")
 var source:Label=board._strategy_rows[1].supplier
 expect(source.visible and source.text.contains(pilot.target_name(1)) and source.text.contains("289") and source.text.contains("30") and source.text.contains("Резервная"),"Supplier, total paid and shipping fee refer to the current reserve shipment")
 expect(not board._strategy_rows[0].route.visible and board._strategy_rows[1].route.visible,"Only an existing known operational station exposes a route action")
 expect(pilot.snapshot()==before,"Opening and inspecting strategy leaves the complete voyage unchanged")
 var route:Button=board._strategy_rows[1].route
 if not board._strategy_scroll.get_global_rect().has_point(route.get_global_rect().get_center()):
  expect(board._button_at(route.get_global_rect().get_center())!=route,"A clipped strategy route is not a touch target outside its scroll pane")
 if board._strategy_scroll.get_v_scroll_bar().visible:
  board._strategy_scroll.scroll_vertical=0;await settled()
  var start:Vector2=board._strategy_scroll.get_global_rect().position+Vector2(35,40)
  touch(view,start,true)
  var drag:=InputEventScreenDrag.new();drag.index=27;drag.position=start-Vector2(0,90);drag.relative=Vector2(0,-90);view.push_input(drag,true);touch(view,drag.position,false)
  await settled();expect(board._strategy_scroll.scroll_vertical>0,"A real finger swipe scrolls the compact overview")
 await reveal(board,route)
 var count:=requested.size();tap(view,route,"К станции");await settled()
 expect(requested.size()==count+1 and requested.back()==1,"Actual route touch emits the displayed faction identity once")
 touch(view,route.get_global_rect().get_center(),true);pilot.display_rows[1].can_route=false;touch(view,route.get_global_rect().get_center(),false)
 expect(requested.size()==count+1,"A held route is revalidated against fresh status before release")
 pilot.display_rows[1].can_route=true;pilot.display_rows[1].route_port=Catalog.HEATHER_PORT;board.refresh();await settled()
 expect(not route.visible,"Even a stale eligibility flag cannot expose an unavailable construction site")
 tap(view,board._fronts_tab,"Контроль систем");await settled()
 board._request_strategy_route(1)
 expect(board._fronts_content.visible and not board._strategy_scroll.visible and requested.size()==count+1,"Returning to the original page hides strategy and suppresses hidden actions")
 tap(view,board._convoy_tab,"Заказы конвоев");await settled()
 expect(board._convoy_orders.visible and not board._project_panel.visible,"Previous left-hand pages still switch normally")
 board.close();board._request_strategy_route(1)
 expect(requested.size()==count+1 and pilot.snapshot()==before,"Closed overview cannot navigate or mutate the voyage")
 view.queue_free();await settled()
func test_second_wave()->void:
 var view:=SubViewport.new();view.size=Vector2i(854,480);root.add_child(view)
 var pilot:=preload("res://scripts/flight_sim.gd").new()
 pilot._advance_world_calendar(5000.0)
 var board:=Board.new();view.add_child(board);board.open(pilot)
 board.strategy_route_requested.connect(func(id:int)->void:requested.append(id))
 await settled();tap(view,board._strategy_tab,"Очереди строительства");await settled()
 expect(board._strategy_rows[1].goal.text.contains("Ожидание второй очереди"),"A sponsor waiting for the third station does not announce a final completion")
 pilot._advance_world_calendar(4000.0);board.refresh();await settled()
 for state:Dictionary in pilot.faction_strategy_status():
  var row:Dictionary=board._strategy_rows[state.id]
  expect(row.goal.text.contains("Вторая очередь") and row.goal.text.contains(Catalog.system(state.goal_system).name)
   and row.supplies.text.contains("Станки") and row.schedule.visible,"The active project shows its known system, industrial supplies and next decision")
 pilot._advance_world_calendar(5400.0);board.refresh();await settled()
 for state:Dictionary in pilot.faction_strategy_status():
  var row:Dictionary=board._strategy_rows[state.id]
  expect(row.station.text.contains(pilot.target_name(state.route_port)) and not row.schedule.visible,
   "Each sponsor shows its newly commissioned destination")
  await reveal(board,row.route)
  var count:=requested.size();tap(view,row.route,"К станции второй очереди");await settled()
  expect(requested.size()==count+1 and requested.back()==state.id,"The compact view scrolls to each newly commissioned route")
 view.queue_free();await settled()
func test_main()->void:
 var view:=SubViewport.new();view.size=Vector2i(1280,720);view.own_world_3d=true;root.add_child(view)
 var game:=BoardGame.new();game.show_voyage_menu_on_launch=true;view.add_child(game);game.set_process(false);game.set_physics_process(false);game._flight_active=true;game._voyages.close();game._hud.set_input_enabled(true);game._update_display(0.0)
 await settled();var before:Dictionary=game.flight.snapshot()
 tap(view,game._hud._actions["frontier"],"Освоение");await settled()
 tap(view,game._frontier._strategy_tab,"Фракции в реальном Main");await settled()
 expect(game._frontier.is_open() and not game._hud._input_enabled and game._frontier._strategy_rows[0].budget.text.contains("600"),"Actual Main opens production strategy without affecting flight controls")
 expect(game.flight.snapshot()==before,"Production strategy presentation is read-only")
 tap(view,game._frontier._close_button,"Закрыть");await settled()
 expect(not game._frontier.is_open() and game._hud._input_enabled,"Closing the optional overview restores normal flight input")
 game.flight._advance_world_calendar(3600.0)
 game._update_display(0.0);tap(view,game._hud._actions["frontier"],"Фракции после часа");await settled()
 if not game._frontier._strategy_scroll.visible:tap(view,game._frontier._strategy_tab,"Стратегия через час");await settled()
 for state:Dictionary in game.flight.faction_strategy_status():
  var entry:Dictionary=game._frontier._strategy_rows[int(state.id)]
  expect(not entry.policy.text.is_empty() and entry.policy.text==state.get("policy_label","") and not entry.outcome.text.is_empty() and entry.outcome.text==state.get("policy_result",""),"Hourly economic decisions on the board agree with the live simulation")
 tap(view,game._frontier._close_button,"Закрыть после часа");await settled()
 var destination:Dictionary={}
 for attempt in range(24):
  for row:Dictionary in game.flight.faction_strategy_status():
   if row.can_route:destination=row;break
  if not destination.is_empty():break
  if not game.flight.wait_on_calendar(game.flight.orbit_time+1200.0):break
  game.flight.update(0.5,Vector2.ZERO,0.0,false,false)
 expect(not destination.is_empty(),"Ordinary parked calendar waiting naturally commissions an available faction station")
 if not destination.is_empty():
  game._update_display(0.0);tap(view,game._hud._actions["frontier"],"Освоение после ввода станции");await settled()
  if not game._frontier._strategy_scroll.visible:tap(view,game._frontier._strategy_tab,"Фракции после ввода станции");await settled()
  var route:Button=game._frontier._strategy_rows[int(destination.id)].route
  await reveal(game._frontier,route)
  var credits:int=game.flight.credits
  tap(view,route,"Штатный маршрут к введённой станции");await settled()
  var port:=int(destination.route_port)
  expect(not game._frontier.is_open() and game._hud._input_enabled and game.flight.jump_seconds_left<=0.0,"Actual Main route handler closes the board and plans without starting a jump")
  expect(game.flight.credits==credits and (game.flight.jump_target>=0 or game.flight.planned_target==port or game.flight.target==port),"Strategy route uses ordinary navigation without buying or moving the player")
 view.queue_free();await settled()
func run()->void:
 await test_board(Vector2i(1280,720))
 await test_board(Vector2i(960,540))
 await test_board(Vector2i(854,480))
 await test_second_wave()
 await test_main()
 for failure:String in failures:printerr(failure)
 print("Faction strategy interface: %d checks, %d failures"%[checks,failures.size()]);quit(int(not failures.is_empty()))
