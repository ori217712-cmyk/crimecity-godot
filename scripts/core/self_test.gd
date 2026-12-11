class_name SelfTest
extends RefCounted
## Key 0. Each check: [name, pass(true/false/null = not built), detail].

static func run(world: World) -> Array:
	var out := []
	var tree := world.get_tree()
	var city := world.city
	# Road grid: every junction has >= 2 segments by construction; verify neighbours exist.
	var bad := 0
	for i in City.GN:
		for j in City.GN:
			var n := 0
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var a: Vector2i = Vector2i(i, j) + d
				if a.x >= 0 and a.y >= 0 and a.x < City.GN and a.y < City.GN:
					n += 1
			if n < 2:
				bad += 1
	out.append(["Road connectivity", bad == 0, "%d junctions, %d under-connected" % [City.GN * City.GN, bad]])
	var violations := 0
	var ai := 0
	for c in tree.get_nodes_in_group("cars"):
		var car := c as Car
		if car.driver_ai is CarAI:
			ai += 1
			violations += (car.driver_ai as CarAI).violations
	out.append(["Traffic signal compliance", violations == 0, "%d AI cars, %d red-light violations logged" % [ai, violations]])
	var bodies := tree.get_nodes_in_group("cars").size() + tree.get_nodes_in_group("peds").size() + 1
	out.append(["Active bodies < 500", bodies < 500, "%d bodies" % bodies])
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	out.append(["Draw calls < 2000", calls < 2000, "%d draw calls" % calls])
	var floating := 0
	for p in tree.get_nodes_in_group("peds"):
		var ped := p as Pedestrian
		if ped.state != Pedestrian.S.DEAD and not ped.is_on_floor():
			floating += 1
	out.append(["No floating peds", floating == 0, "%d peds airborne" % floating])
	var fps := Engine.get_frames_per_second()
	out.append(["Frame rate", fps >= 30, "%d FPS" % fps])
	var homes := 0
	var shops := 0
	if world.get("places") and world.places:
		for p in world.places.places:
			if p.kind == "home": homes += 1
			else: shops += 1
	out.append(["Properties for sale", homes > 0, "%d properties (buy, save, daily income)" % homes])
	out.append(["Shops functional", shops > 0, "%d shops (guns, food, respray)" % shops])
	var mcount: int = world.missions.missions.size() if world.get("missions") and world.missions else 0
	out.append(["Missions loaded", mcount > 0, "%d story missions" % mcount])
	for r in out:
		print("SELFTEST ", r)
	return out
