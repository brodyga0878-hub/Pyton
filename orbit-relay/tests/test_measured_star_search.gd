extends SceneTree
const C=preload("res://scripts/sector_catalog.gd")
const S=preload("res://scripts/stellar_catalog.gd")
const F=preload("res://scripts/flight_sim.gd")
const Map=preload("res://scripts/galaxy_map.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize():call_deferred("run")
func expect(ok:bool,label:String):
 checks+=1
 if not ok:failures.append(label);printerr(label)
func run():
 for pair:Array in [["HYG-4.1:70666",70666],["Проксима",70666],["HIP70890",70666],["Сириус",32263],["звезда Барнарда",87665],["Вольф-359",118720],["Epsilon Eridani",16496],["Tau Ceti",8087]]:
  var index:=S.index_for_hyg(pair[1])
  var id:=C.FIRST_ASTRONOMICAL_STAR+index
  var before:=C.system_position3(id)
  var found:=C.find_measured_systems(pair[0])
  expect(index>=0 and not found.is_empty() and found[0]==id and S.metadata_at(index).hyg_id==pair[1],"A verified alias resolves its original measured HYG record: "+str(pair[0]))
  expect(C.system_position3(id)==before and C.system(id).astronomy.binary_orbits_modelled==false and C.targets_for(id).size()==1,"Searching preserves measured positions and does not invent companions or planets")
 var alpha:=C.find_measured_systems("Альфа Центавра")
 expect(C.FIRST_ASTRONOMICAL_STAR+S.index_for_hyg(71456) in alpha and C.FIRST_ASTRONOMICAL_STAR+S.index_for_hyg(71453) in alpha,"Alpha Centauri returns the actual separate A and B records")
 expect(C.find_measured_systems("Солнце")==[C.SOLAR_SYSTEM] and C.find_measured_systems("Sun")==[C.SOLAR_SYSTEM],"Solar aliases preserve the existing Sol ID")
 expect(C.find_measured_systems("").is_empty() and C.find_measured_systems("x".repeat(100)).is_empty() and C.find_measured_systems("h",3).size()<=3,"Empty, oversized and broad searches are bounded")
 var view:=SubViewport.new();view.size=Vector2i(1544,720);root.add_child(view)
 var map:=Map.new();view.add_child(map)
 var f:=F.new();var initial:=f.snapshot();map.open(f);map._toggle_astronomy()
 map._star_search.text="HIP 70890";map._star_search.text_changed.emit(map._star_search.text)
 await process_frame
 var proxima:=C.FIRST_ASTRONOMICAL_STAR+S.index_for_hyg(70666)
 expect(map._star_search.visible and map._listed_systems()==[proxima] and map._system_buttons.has(proxima),"The actual astronomical map exposes and filters its search field")
 map._select_system(proxima)
 expect(map._candidate==proxima and map._plan_button.disabled and f.snapshot()==initial,"Selecting an uncharted measured result preserves discovery, fuel and route restrictions")
 view.queue_free();await process_frame
 print("Measured-star search: %d checks, %d failures"%[checks,failures.size()]);quit(int(not failures.is_empty()))
