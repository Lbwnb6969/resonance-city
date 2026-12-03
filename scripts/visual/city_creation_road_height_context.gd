extends RefCounted
## One synchronous immutable height-query scope. Public queries stay unchanged.
const Boats=preload("res://scripts/world/city_creation_boathouse_plan.gd")
const Decks=preload("res://scripts/world/city_creation_tea_deck_plan.gd")
var city:RefCounted
var boats:Array
var decks:Array
var prepared_water: RefCounted
func _init(source:RefCounted, freeze:bool=false)->void:
	city=source;boats=Boats.all(city);decks=Decks.all(city)
	var key:Array=[city.revision,city._wish_epoch,city._road_heights.get_instance_id()]
	if city._ground_revision!=city.revision and city.get_meta("street_profiles_key",[])!=key:
		city._prepare_raw_height();city._road_heights.prepare(city);city.set_meta("street_profiles_key",key)
	if city._street_marker_revision!=city.revision:city._street_markers=city.Roundabouts.all(city.roads);city._street_marker_revision=city.revision
	if freeze:
		# Worker callers have already prepared the protected ground and road grids.
		# Own the water-query index so the fallback also has no mutable calls.
		prepared_water=preload("res://scripts/world/city_creation_water_distance.gd").new()
		prepared_water.prepare(city.waters)
func height_at(at:Vector2,known_road_y:float=NAN)->float:
	for plan:Dictionary in boats:
		if Boats.contains(plan,at):return float(plan.top)
	for plan:Dictionary in decks:
		if Decks.contains(plan,at):return float(plan.top)
	for marker:Dictionary in city._street_markers:
		if at.distance_to(marker.center)<=marker.radius:return city._ground_terrain.raw_height_at(marker.center)+.075
	var road_y:float=known_road_y if not is_nan(known_road_y) else city._road_heights.height_at(at,NAN)
	if not is_nan(road_y):return road_y
	if prepared_water==null:return float(city.street_height(at))
	var river:=absf(at.x-float(city.river_x(at.y)))-float(city.RIVER_HALF_WIDTH)
	var legacy:=.055+.185*(1.-smoothstep(-.05,.65,prepared_water.distance(at,river)))
	var terrain:float=city._ground_terrain.height_at(at)+.075
	return terrain if city.TerrainPolicy.enabled(city) else maxf(terrain,legacy)
