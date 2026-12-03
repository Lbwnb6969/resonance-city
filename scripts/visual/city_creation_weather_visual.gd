extends Node3D
const SafeInstances = preload("res://scripts/visual/city_creation_safe_instances.gd")
const Weather=preload("res://scripts/world/city_creation_microclimate.gd")
const AtmospherePresets=preload("res://scripts/visual/city_creation_atmosphere_presets.gd")
const ShaderSource=preload("res://scripts/visual/shaders/creation_microclimate.gdshader")
var demo
var particles:MultiMeshInstance3D
var material:ShaderMaterial
var _mode:="unbound"
var _renderer:=0
var _center:=Vector2.INF
var _material_key:Variant=null
var _revision:=-1
var moment:Node3D

func setup(owner)->void:
	demo=owner;name="RiverWeather";demo.add_child(self)
	particles=MultiMeshInstance3D.new();particles.name="SeasonalParticles";particles.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material=ShaderMaterial.new();material.shader=ShaderSource;particles.material_override=material;add_child(particles)
	moment=preload("res://scripts/visual/city_creation_season_moment.gd").new();add_child(moment);moment.setup(demo)

func update()->void:
	var mode:=str(demo.state.microclimate);var renderer:int=demo.town.get_instance_id()
	if demo.edit_pending():return
	var preset_id := AtmospherePresets.active_id(demo)
	var key:Array=[renderer,demo.town.ground_material,demo.town.water_material,demo.town.path_edge.material,demo.town.meadow.materials.values(),demo.town.foliage._materials.values(),int(demo.light_phase),preset_id]
	if mode!=_mode or renderer!=_renderer:
		_mode=mode;_renderer=renderer;_center=Vector2.INF
	if key!=_material_key or str(material.get_meta("mode",""))!=mode:
		_material_key=key;_apply_materials();material.set_meta("mode",mode)
	var at:=Vector2(demo.focus.x,demo.focus.z)
	var cid: int = demo.state.get_instance_id()
	if _center==Vector2.INF or _center.distance_squared_to(at)>36. or _revision!=cid:
		_center=at.snapped(Vector2.ONE*4.);_revision=cid;_prepare()
	particles.visible=mode in Weather.IDS
	particles.multimesh.visible_instance_count=64 if mode=="spring_breeze" else particles.multimesh.instance_count
	material.set_shader_parameter("music_clock",demo.music._playback_clock())
	moment.update(mode)

func restore_phase(phase:int)->void:
	# Opening a work restores its explicit view. Weather defaults apply only
	# to subsequent weather changes, not the first frame of this renderer.
	_mode=str(demo.state.microclimate);_renderer=demo.town.get_instance_id()
	_center=Vector2.INF;_material_key=null;_revision=-1
	demo._set_light_phase(phase)

func sync_mode_without_phase_override(mode:String)->void:
	_mode=mode;_material_key=null

func force_refresh_materials()->void:
	_material_key=null
	if demo!=null and demo.town!=null and demo.state!=null:
		_mode=str(demo.state.microclimate)
		_apply_materials()

func _prepare()->void:
	var multi:=MultiMesh.new();multi.transform_format=MultiMesh.TRANSFORM_3D;multi.use_custom_data=true
	var quad:=QuadMesh.new();quad.size=Vector2(.08,.13);multi.mesh=quad
	SafeInstances.initialize(multi,192)
	var rng:=RandomNumberGenerator.new();rng.seed=hash([_center,1949])
	var bounds:=AABB(Vector3(_center.x-19.,-5.,_center.y-19.),Vector3(38.,25.,38.))
	for i:int in range(192):
		var p:=_center+Vector2(rng.randf_range(-18.,18.),rng.randf_range(-18.,18.))
		var y:float=demo.state.ground_height(p)+rng.randf_range(.8,3.5)
		var basis:=Basis(Vector3.UP,rng.randf()*TAU)
		SafeInstances.append(multi,Transform3D(basis,Vector3(p.x,y,p.y)),Color.WHITE,Color(rng.randf(),0,0,1))
	multi.custom_aabb=bounds;particles.multimesh=multi

func _apply_materials()->void:
	var index:=Weather.IDS.find(_mode);material.set_shader_parameter("weather",maxi(0,index))
	var preset_id := AtmospherePresets.active_id(demo)
	var cfg: Dictionary = AtmospherePresets.spec(preset_id)
	var gold:=1. if _mode=="autumn_gold" or preset_id=="autumn_harvest" else 0.
	var alpine:=float(cfg.get("alpine_tint", 0.0))
	var warm_night:=float(cfg.get("warm_night", 0.0))
	var rain := 1. if _mode=="sun_shower" else 0.
	var haze := AtmospherePresets.valley_haze_for(preset_id, int(demo.light_phase), gold)
	var materials:Array=[demo.town.ground_material,demo.town.water_material,demo.town.path_edge.material]
	if demo.town.valley != null:
		if demo.town.valley.ground_material != null: materials.append(demo.town.valley.ground_material)
		if demo.town.valley.water_material != null: materials.append(demo.town.valley.water_material)
	for entry:Material in demo.town.meadow.materials.values():materials.append(entry)
	for entry:Material in materials:
		if entry is ShaderMaterial:
			entry.set_shader_parameter("season_gold",gold)
			entry.set_shader_parameter("alpine_tint",alpine)
	for entry:Material in demo.town.foliage._materials.values():
		if entry is ShaderMaterial:
			entry.set_shader_parameter("season_gold",gold)
			entry.set_shader_parameter("alpine_tint",alpine)
	if demo.town.valley != null and demo.town.valley.ground_material != null:
		demo.town.valley.ground_material.set_shader_parameter("valley_haze_color", Vector3(haze.r, haze.g, haze.b))
		var sky_hor: Color = demo.environment_rig.sky_material.sky_horizon_color if demo.environment_rig != null and demo.environment_rig.sky_material != null else haze
		if demo.town.valley.vista_layers != null and demo.town.valley.vista_layers.has_method("sync_atmosphere"):
			demo.town.valley.vista_layers.sync_atmosphere(haze, sky_hor, gold, alpine, int(demo.light_phase))
	for water_mat:ShaderMaterial in [demo.town.water_material, demo.town.valley.water_material if demo.town.valley != null else null]:
		if water_mat!=null:
			water_mat.set_shader_parameter("season_rain",rain)
			water_mat.set_shader_parameter("warm_night",warm_night)
	for road_mat:ShaderMaterial in [demo.town._shared_road_material(),demo.town.promenade.road_material()]:
		if road_mat!=null:road_mat.set_shader_parameter("season_rain",rain)
