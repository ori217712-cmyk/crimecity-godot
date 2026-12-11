class_name Places
extends Node3D
## Shops and properties along the sidewalks. Stand in the ring and press F/E.
##   gun:     ammo and body armour
##   food:    full health
##   spray:   drive in, pay to clear the wanted level and repair the car
##   home:    buy once; afterwards it is a save point and pays a daily income

var prompt := ""          # read by the HUD each frame
var places: Array = []

func setup() -> void:
	places = [
		{"kind": "gun", "name": "Harbor Arms", "pos": _front(3, 3, -14.0), "price": 600},
		{"kind": "gun", "name": "Eastside Guns", "pos": _front(7, 2, 8.0), "price": 600},
		{"kind": "food", "name": "Corner Deli", "pos": _front(4, 2, 20.0), "price": 120},
		{"kind": "food", "name": "Night Diner", "pos": _front(2, 5, -6.0), "price": 120},
		{"kind": "spray", "name": "Quick Respray", "pos": MissionManager.road_pos(6, 2, 10.0), "price": 800},
		{"kind": "spray", "name": "Westside Body Shop", "pos": MissionManager.road_pos(1, 5, -10.0), "price": 800},
		{"kind": "home", "id": "loft", "name": "Midtown Loft", "pos": _front(5, 4, 0.0), "price": 8000, "income": 300},
		{"kind": "home", "id": "house", "name": "Maple Street House", "pos": _front(3, 6, 14.0), "price": 15000, "income": 500},
		{"kind": "home", "id": "tower", "name": "Downtown Penthouse", "pos": _front(4, 3, -10.0), "price": 40000, "income": 1200},
	]
	for p in places:
		_marker(p)

static func _front(i: int, j: int, along: float) -> Vector3:
	## Sidewalk point close to the building line on the -x side of grid line i.
	return MissionManager.walk_pos(i, j, along) + Vector3(-1.2, 0, 0)

func _color(kind: String) -> Color:
	match kind:
		"gun": return Color(0.9, 0.25, 0.2)
		"food": return Color(0.3, 0.85, 0.35)
		"spray": return Color(0.3, 0.6, 1.0)
	return Color(1.0, 1.0, 1.0)

func _marker(p: Dictionary) -> void:
	var n := Node3D.new()
	add_child(n)
	n.global_position = p.pos
	var r := 3.5 if p.kind == "spray" else 1.0
	var ring := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r; cm.bottom_radius = r; cm.height = 0.6
	cm.cap_top = false; cm.cap_bottom = false
	ring.mesh = cm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var c := _color(p.kind)
	m.albedo_color = Color(c.r, c.g, c.b, 0.45)
	ring.material_override = m
	ring.position.y = 0.3
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(ring)
	var sign := Label3D.new()
	sign.text = p.name
	sign.font_size = 64
	sign.pixel_size = 0.006
	sign.outline_size = 12
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position.y = 3.2 if p.kind == "spray" else 2.4
	sign.modulate = c.lerp(Color.WHITE, 0.5)
	sign.visibility_range_end = 60.0
	n.add_child(sign)
	p.radius = r
	p.sign = sign
	_refresh_sign(p)

func _refresh_sign(p: Dictionary) -> void:
	if p.kind == "home":
		p.sign.text = "%s\n%s" % [p.name, "Owned" if Game.owns(p.id) else "For sale $%s" % _fmt(p.price)]

static func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out

func _process(_delta: float) -> void:
	prompt = ""
	var pl := Game.player as Player
	if pl == null or pl.dead or Game.paused:
		return
	var pos: Vector3 = pl.in_vehicle.global_position if pl.in_vehicle else pl.global_position
	for p in places:
		var d := Vector2(pos.x - p.pos.x, pos.z - p.pos.z).length()
		if d > p.radius:
			continue
		var in_car := pl.in_vehicle != null
		if (p.kind == "spray") != in_car:
			continue
		prompt = _prompt_for(p)
		if Input.is_action_just_pressed("interact") and prompt != "":
			_use(p, pl)
		return

func _prompt_for(p: Dictionary) -> String:
	match p.kind:
		"gun": return "F: buy 60 rounds and armour ($%d)" % p.price
		"food": return "F: eat ($%d)" % p.price
		"spray":
			return "F: respray and repair ($%d)" % p.price if Game.wanted > 0 or (Game.player.in_vehicle as Car).health < 100.0 else "Respray: car is clean"
		"home":
			return "F: save game" if Game.owns(p.id) else "F: buy %s ($%s)" % [p.name, _fmt(p.price)]
	return ""

func _use(p: Dictionary, pl: Player) -> void:
	if p.kind == "home" and Game.owns(p.id):
		Game.save_game()
		Game.message("Game saved")
		return
	if p.kind == "spray" and Game.wanted == 0 and (pl.in_vehicle as Car).health >= 100.0:
		return
	if Game.money < p.price:
		Game.message("Not enough money")
		return
	Game.add_money(-p.price)
	match p.kind:
		"gun":
			pl.ammo.pistol = int(pl.ammo.pistol) + 60
			pl.armor = 100.0
			pl.health_changed.emit(pl.health, pl.armor)
			pl._emit_weapon()
			Game.message("Bought ammo and armour")
		"food":
			pl.health = 100.0
			pl.health_changed.emit(pl.health, pl.armor)
			Game.message("Health restored")
		"spray":
			Game.set_wanted(0)
			(pl.in_vehicle as Car).repair()
			Game.message("Fresh paint. The cops lost you.")
		"home":
			Game.owned.append(p.id)
			Game.income_per_day += int(p.income)
			_refresh_sign(p)
			Game.save_game()
			Game.message("You bought %s. It pays $%d a day." % [p.name, p.income])
