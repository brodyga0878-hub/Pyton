extends SceneTree
const C=preload("res://scripts/sector_catalog.gd")
const S=preload("res://scripts/streamed_galaxy.gd")
const D=preload("res://scripts/system_dossier.gd")
const N=preload("res://scripts/named_systems.gd")
const F=preload("res://scripts/flight_sim.gd")
var checks:=0
var failures:Array[String]=[]
func _initialize():
 var f:=F.new()
 var family:=C.SYSTEM_COUNT+S.red_family_ordinal(0)
 expect(not D.read(f,family).has("archive"),"Hidden generated worlds expose no new descriptions")
 expect(f.scan_galaxy(),"Descriptions unlock through ordinary radio discovery")
 var old:=f.snapshot()
 var dossier:=D.read(f,family)
 var text:="\n".join(dossier.archive)
 var star:=int(C.system(family).red_companion)
 var planet:=int(C.system(family).companion_planet)
 expect("Звёзд: 2" in text and "каменистых планет: 2" in text and "лун: 0" in text,"Readable counts derive from actual new binary-family objects")
 expect(C.site(planet).name+" → "+C.site(star).name in text and "период модели" in text,"The description identifies the actual secondary parent and game-clock orbit period")
 expect("не запись наблюдательного" in text and "Действующих портов нет" in text and "обратный прыжок" in text,"Generated prose separates game units from astronomy and provides useful navigation context")
 expect(D.read(f,C.HOME_SYSTEM).archive==N.ARCHIVE[C.HOME_SYSTEM] and f.snapshot()==old,"Authored archives and the live simulation remain unchanged")
 var gas_text:="\n".join(N.generated_archive(C.LUNAR_OUTPOST_SYSTEM,[]))
 expect("газовых гигантов: 1" in gas_text and "нет твёрдой посадочной поверхности" in gas_text,"Gas-system advice agrees with the actual no-landing rule")
 var open_text:="\n".join(N.generated_archive(C.LUNAR_OUTPOST_SYSTEM,[C.LUNAR_OUTPOST_PORT]))
 expect("Действующие порты: Иней" in open_text and not "Действующих портов нет" in open_text,"Commissioned-port descriptions use operational facilities supplied by the actual dossier")
 print("Generated descriptions: %d checks, %d failures"%[checks,failures.size()]);quit(int(not failures.is_empty()))
func expect(ok:bool,label:String):
 checks+=1
 if not ok:failures.append(label);printerr(label)
