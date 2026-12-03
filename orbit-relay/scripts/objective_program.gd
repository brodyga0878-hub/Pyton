extends RefCounted
## Bounded interpreter for this project's ORIGINAL declarative operations.
## Input is data only. No expressions, script names, paths, calls, executable
## bytecode, FFE mission formats or external content are accepted or executed.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const SCHEMA := 1
const MAX_NODES := 16
const MAX_ACTIONS := 32
const MAX_TEXT := 16384
const MAX_REWARD := 100000
const MAX_BALANCE := 1000000000
const FACTS := ["issue", "issue_unlocked", "survey", "free", "at_site", "buy_tool", "issue_tool", "can_disrupt",
	"issue_commissioned", "orbit_survey", "surface_proof", "issue_late", "accord_cooperate", "accord_supply",
	"accord_orbit", "accord_surface", "cargo"]
const COMMANDS := ["accept", "survey", "research", "safety", "report", "buy", "disable", "proof", "public", "licensed", "cooperate", "supply", "load", "deliver"]
const EFFECTS := ["record_observation", "install_disruptor", "record_disruption", "consume_cargo"]
const CONTACT_DESTROYED := "contact_destroyed"
const CAMPAIGN_CHECKPOINTS := {
	"meridian": {"survey":"survey_at", "proof":"proof_at"},
	"accord": {"cooperate":"chosen_at", "supply":"chosen_at", "survey":"orbit_at", "proof":"surface_at", "load":"loaded_at", "deliver":"delivered_at"},
}
const OBSERVATION_FACTS := {"survey":["survey", "orbit_survey", "accord_orbit"], "proof":["surface_proof", "accord_surface"]}

var _definition: Dictionary = {}
var _last_error := ""


func install(raw: Variant) -> bool:
	_last_error = ""
	if not _validate(raw):
		return false
	# A failed replacement preserves the previously installed valid program;
	# caller-owned dictionaries and returned views cannot mutate runtime data.
	_definition = raw.duplicate(true)
	return true


func error_message() -> String:
	return _last_error


func definition() -> Dictionary:
	return _definition.duplicate(true)


func presentation() -> Dictionary:
	if _definition.is_empty():
		return {}
	var nodes := {}
	var reward := 0
	for id: String in _definition.nodes:
		var source: Dictionary = _definition.nodes[id]
		var node := {"text": source.text}
		if source.has("site"):
			node["site"] = int(source.site)
		if source.has("event"):
			node["window"] = int(source.event.closes)
		if source.has("terms"):
			var terms: Dictionary = source.terms.duplicate(true)
			terms.sites = terms.sites.map(func(site: Variant) -> int: return int(site))
			node["terms"] = terms
		if source.has("actions"):
			var actions: Array = []
			for action: Dictionary in source.actions:
				# Legacy board shape only. Conditions and awards are interpreted
				# by plan(), rather than trusting this presentation field.
				actions.append([action.id, action.label, "declarative", action.next])
				reward = maxi(reward, int(action.get("credits", 0)))
			node["actions"] = actions
		nodes[id] = node
	return {"title": _definition.title, "issuer": int(_definition.issuer), "limit": float(_definition.limit),
		"reward": reward, "nodes": nodes}


func plan(stage: String, command: String, facts: Dictionary, balance: int) -> Dictionary:
	if _definition.is_empty() or balance < 0 or balance > MAX_BALANCE:
		return {}
	for fact: Variant in facts:
		if not fact is String or fact not in FACTS or not facts[fact] is bool:
			return {}
	var action := _action(stage, command)
	if action.is_empty():
		return {}
	for fact: String in action.when:
		if not bool(facts.get(fact, false)):
			return {}
	var award := _award(action)
	var cost := int(action.get("cost", 0))
	if balance < cost or balance > MAX_BALANCE - int(award.credits):
		return {}
	return {"action": command, "next": str(action.next), "credits": int(award.credits) - cost, "trust": award.trust,
		"setup": bool(action.get("setup", false)), "effects": Array(action.get("effects", [])).duplicate(true),
		"cargo": _cargo_requirement(action), "checkpoint": str(action.get("checkpoint", ""))}


func requirements(stage: String, command: String) -> Dictionary:
	var action := _action(stage, command)
	return {"facts": Array(action.get("when", [])).duplicate(), "cargo": _cargo_requirement(action)}


func award_at(stage: String) -> Dictionary:
	return _award(_action(stage, "report"))


func _action(stage: String, command: String) -> Dictionary:
	var node: Dictionary = _definition.get("nodes", {}).get(stage, {})
	for action: Dictionary in node.get("actions", []):
		if action.id == command:
			return action
	return {}


static func _award(action: Dictionary) -> Dictionary:
	var trust := {}
	for faction: String in action.get("trust", {}):
		trust[int(faction)] = int(action.trust[faction])
	return {"credits": int(action.get("credits", 0)), "trust": trust}


static func _cargo_requirement(action: Dictionary) -> Dictionary:
	var cargo: Dictionary = action.get("cargo", {})
	return {} if cargo.is_empty() else {"id": str(cargo.id), "units": int(cargo.units)}


func event_window(stage: String) -> Vector2:
	var node: Dictionary = _definition.get("nodes", {}).get(stage, {})
	var event: Dictionary = node.get("event", {})
	return Vector2(float(event.opens), float(event.closes)) if not event.is_empty() else Vector2(-1.0, -1.0)


func event_target(stage: String, kind: String, elapsed: float) -> String:
	var node: Dictionary = _definition.get("nodes", {}).get(stage, {})
	var event: Dictionary = node.get("event", {})
	if event.is_empty() or event.id != kind or not is_finite(elapsed) or elapsed < float(event.opens) or elapsed >= float(event.closes):
		return ""
	return str(event.next)


func _validate(raw: Variant) -> bool:
	if not raw is Dictionary or not _keys(raw, ["schema", "id", "title", "issuer", "limit", "nodes"]):
		return _fail("Unsupported root fields")
	if not _integer(raw.schema, SCHEMA, SCHEMA):
		return _fail("Unsupported operation schema")
	if not _token(raw.id) or not _text(raw.title, 80) or not _integer(raw.issuer, 0, Catalog.SITE_ID_LIMIT - 1) \
			or not Catalog.is_port(int(raw.issuer)) or not _integer(raw.limit, 1, 86400):
		return _fail("Invalid operation identity, issuer or duration")
	if not raw.nodes is Dictionary or raw.nodes.is_empty() or raw.nodes.size() > MAX_NODES or not raw.nodes.has("offer"):
		return _fail("Invalid bounded objective graph")
	var action_count := 0
	var setup_count := 0
	var disruption_objective := false
	var equipped_admission := false
	var text_size: int = str(raw.title).length()
	for id: Variant in raw.nodes:
		if not _token(id) or id == "expired":
			return _fail("Invalid objective name")
		var node: Variant = raw.nodes[id]
		if not node is Dictionary or not _keys(node, ["text"], ["site", "terminal", "actions", "event", "terms"]) or not _text(node.text, 2048):
			return _fail("Unsupported objective fields")
		text_size += str(node.text).length()
		if node.has("site") and (not _integer(node.site, 0, Catalog.SITE_ID_LIMIT - 1) or Catalog.site(int(node.site)).is_empty()):
			return _fail("Unknown physical objective")
		if node.has("terminal") and not node.terminal is bool:
			return _fail("Terminal must be boolean")
		var terminal := bool(node.get("terminal", false))
		if terminal != str(id).begins_with("done") or (terminal and (node.has("actions") or node.has("event"))):
			return _fail("Terminal objectives cannot execute actions")
		if node.has("terms") and (not terminal or not _valid_terms(node.terms)):
			return _fail("Invalid terminal service terms")
		if terminal:
			continue
		if node.has("event"):
			var event: Variant = node.event
			if id == "offer" or node.has("actions") or not node.has("site") or not event is Dictionary \
					or not _keys(event, ["id", "opens", "closes", "next"]) or event.id != CONTACT_DESTROYED \
					or not _integer(event.opens, 0, int(raw.limit) - 1) or not _integer(event.closes, int(event.opens) + 1, int(raw.limit)) \
					or not _token(event.next) or not raw.nodes.get(event.next) is Dictionary or raw.nodes[event.next].has("terms"):
				return _fail("Invalid bounded physical event")
			action_count += 1
			continue
		if not node.get("actions") is Array or node.actions.is_empty() or node.actions.size() > 4:
			return _fail("Invalid bounded action list")
		var seen := {}
		for action: Variant in node.actions:
			if not action is Dictionary or not _keys(action, ["id", "label", "when", "next"], ["effects", "credits", "trust", "cost", "setup", "cargo", "checkpoint"]):
				return _fail("Unsupported action fields")
			if not action.id is String or action.id not in COMMANDS or seen.has(action.id) or not _text(action.label, 96) \
					or not _token(action.next) or not raw.nodes.has(action.next) or not raw.nodes[action.next] is Dictionary:
				return _fail("Invalid command or objective reference")
			seen[action.id] = true
			if not _names(action.when, FACTS, 1, FACTS.size()):
				return _fail("Unsupported condition")
			if action.has("effects") and not _names(action.effects, EFFECTS, 0, EFFECTS.size()):
				return _fail("Unsupported effect")
			if not _valid_campaign_context(str(raw.id), node, action):
				return false
			if "record_disruption" in action.get("effects", []):
				if action.id != "disable" or not "can_disrupt" in action.when or not node.has("site"):
					return _fail("Installation evidence requires a physical disruption condition")
				disruption_objective = true
			elif action.id == "disable":
				return _fail("Disabling requires explicit installation evidence")
			if id == "offer" and action.id == "accept" and "issue_tool" in action.when:
				equipped_admission = true
			if not _integer(action.get("credits", 0), 0, MAX_REWARD) or not _integer(action.get("cost", 0), 0, MAX_REWARD) \
					or not action.get("trust", {}) is Dictionary or not action.get("setup", false) is bool:
				return _fail("Unsupported reward")
			var trust: Dictionary = action.get("trust", {})
			for faction: Variant in trust:
				if not faction is String or faction not in ["0", "1"] or not _integer(trust[faction], -10, 10):
					return _fail("Unsupported faction reward")
			var setup := bool(action.get("setup", false))
			var installs: bool = "install_disruptor" in action.get("effects", [])
			if setup:
				# Only one idempotent equipment setup may remain at the offer.
				# Its host fact includes the persistent not-installed check.
				if id != "offer" or action.id != "buy" or action.next != "offer" or not "buy_tool" in action.when \
						or action.get("effects", []) != ["install_disruptor"] or int(action.get("cost", 0)) <= 0 \
						or int(action.get("credits", 0)) != 0 or not trust.is_empty():
					return _fail("Unsupported equipment setup")
				setup_count += 1
			elif installs or int(action.get("cost", 0)) != 0 or action.id == "buy":
				return _fail("Equipment effects and costs require guarded setup")
			if int(action.get("credits", 0)) > 0 or not trust.is_empty() or raw.nodes[action.next].has("terms"):
				if action.id != "report" or not "at_site" in action.when or not node.has("site") \
						or not Catalog.is_port(int(node.site)) or not raw.nodes[action.next].get("terminal", false):
					return _fail("Awards require a physical handover into a terminal objective")
			action_count += 1
			text_size += str(action.label).length()
	if action_count > MAX_ACTIONS or text_size > MAX_TEXT or setup_count > 1:
		return _fail("Program exceeds resource budget")
	if disruption_objective and not equipped_admission:
		return _fail("Installation objectives require equipped admission")
	var active := {}
	var visited := {}
	if not _visit_graph("offer", raw.nodes, active, visited) or visited.size() != raw.nodes.size():
		return _fail("Cycles or unreachable objectives are unsupported")
	return true


func _valid_campaign_context(program: String, node: Dictionary, action: Dictionary) -> bool:
	var name := str(action.id)
	var checkpoint: String = CAMPAIGN_CHECKPOINTS.get(program, {}).get(name, "")
	if action.has("checkpoint") != (not checkpoint.is_empty()) or action.get("checkpoint", "") != checkpoint:
		return _fail("Unsupported campaign checkpoint")
	var effects: Array = action.get("effects", [])
	if name in OBSERVATION_FACTS or "record_observation" in effects:
		var conditions: Array = OBSERVATION_FACTS.get(name, [])
		if not node.has("site") or not "record_observation" in effects or not conditions.any(func(fact: String) -> bool: return fact in action.when):
			return _fail("Observation effects require a physical survey condition")
	var needs_cargo := name in ["load", "deliver"]
	if needs_cargo != action.has("cargo") or needs_cargo != ("cargo" in action.when) \
			or (name == "deliver") != ("consume_cargo" in effects):
		return _fail("Unsupported cargo action or effect")
	if needs_cargo:
		var cargo: Variant = action.cargo
		if not node.has("site") or not Catalog.is_port(int(node.site)) or not "at_site" in action.when \
				or not cargo is Dictionary or not _keys(cargo, ["id", "units"]) or cargo.id not in Economy.GOODS \
				or not _integer(cargo.units, 1, 100):
			return _fail("Cargo requires a known good, positive quantity and physical port")
	return true


static func _valid_terms(terms: Variant) -> bool:
	if not terms is Dictionary or not _keys(terms, ["sites", "service", "discount", "text"]) \
			or terms.service not in ["repair", "fuel"] or not _integer(terms.discount, 1, 10) \
			or not _text(terms.text, 160) or not terms.sites is Array or terms.sites.is_empty() or terms.sites.size() > 4:
		return false
	var seen := {}
	for site: Variant in terms.sites:
		if not _integer(site, 0, Catalog.SITE_ID_LIMIT - 1) or not Catalog.is_port(int(site)) or seen.has(int(site)):
			return false
		seen[int(site)] = true
	return true


func _fail(message: String) -> bool:
	_last_error = message
	return false


static func _visit_graph(id: String, nodes: Dictionary, active: Dictionary, visited: Dictionary) -> bool:
	if active.has(id):
		return false
	if visited.has(id):
		return true
	active[id] = true
	var event: Dictionary = nodes[id].get("event", {})
	if not event.is_empty() and not _visit_graph(str(event.next), nodes, active, visited):
		return false
	for action: Dictionary in nodes[id].get("actions", []):
		if action.get("setup", false):
			continue
		if not _visit_graph(str(action.next), nodes, active, visited):
			return false
	active.erase(id)
	visited[id] = true
	return true


static func _keys(value: Dictionary, required: Array, optional: Array = []) -> bool:
	if not value.has_all(required):
		return false
	for key: Variant in value:
		if not key is String or (key not in required and key not in optional):
			return false
	return true


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and float(value) == floorf(float(value)) and value >= low and value <= high


static func _text(value: Variant, maximum: int) -> bool:
	return value is String and not value.is_empty() and value.length() <= maximum


static func _token(value: Variant) -> bool:
	if not _text(value, 32):
		return false
	for character: String in value:
		if character not in "abcdefghijklmnopqrstuvwxyz0123456789_":
			return false
	return true


static func _names(value: Variant, allowed: Array, minimum: int, maximum: int) -> bool:
	if not value is Array or value.size() < minimum or value.size() > maximum:
		return false
	var seen := {}
	for name: Variant in value:
		if not name is String or name not in allowed or seen.has(name):
			return false
		seen[name] = true
	return true
