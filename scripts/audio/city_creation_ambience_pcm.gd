extends RefCounted
## Original deterministic wind, bird, rain and insect beds; no musical notes/tracks.
## Sculpted for warm, organic listening comfort (multi-pole smoothed breeze, gentle
## irregular rain droplets, double-syllable woodland birdsong, soft summer night crickets).
const RATE := 22050
const SECONDS := 12.0

static func render(include_water: bool=false) -> Dictionary:
	var streams: Dictionary = {}
	var peaks: Dictionary = {}
	var layers: Dictionary = {}
	var layers_r: Dictionary = {}
	var kinds: Array = ["wind","birds","insects","rain"]
	if include_water: kinds.append("water")
	for kind: String in kinds:
		var n_frames := int(RATE*SECONDS)
		var samples := PackedFloat32Array()
		var samples_r := PackedFloat32Array()
		samples.resize(n_frames)
		samples_r.resize(n_frames)
		var rng := RandomNumberGenerator.new()
		rng.seed=261016+kind.hash()
		var rng_r := RandomNumberGenerator.new()
		rng_r.seed=261117+kind.hash()
		var low := 0.0; var mid := 0.0; var sub := 0.0
		var low_r := 0.0; var mid_r := 0.0; var sub_r := 0.0
		var rain_drop_env := 0.0; var rain_drop_hz := 900.0; var rain_drop_phase := 0.0
		var rain_drop_env_r := 0.0; var rain_drop_hz_r := 940.0; var rain_drop_phase_r := 0.0
		for index in range(n_frames):
			var t := float(index)/RATE
			var value := 0.0
			var value_r := 0.0
			if kind=="water":
				var n:=rng.randf_range(-1.0,1.0)
				low=lerpf(low,n,0.14)
				mid=lerpf(mid,low,0.22)
				value=(mid*0.72+low*0.28)*(0.66+0.12*sin(TAU*t/3.0)+0.08*cos(TAU*t/5.0))
				value_r=value
			elif kind=="wind":
				# Layered 3-pole foliage breeze with gentle stereo decorrelation across 12s loop
				var n:=rng.randf_range(-1.0,1.0)
				low=lerpf(low,n,0.036)
				mid=lerpf(mid,low,0.085)
				sub=lerpf(sub,mid,0.16)
				var nr:=rng_r.randf_range(-1.0,1.0)
				low_r=lerpf(low_r,nr,0.036)
				mid_r=lerpf(mid_r,low_r,0.085)
				sub_r=lerpf(sub_r,mid_r,0.16)
				var swell := 0.56+0.24*sin(TAU*t/12.0-0.6)+0.13*sin(TAU*t/6.0+1.1)+0.07*cos(TAU*t/4.0)
				var swell_r := 0.56+0.24*sin(TAU*t/12.0-0.35)+0.13*sin(TAU*t/6.0+1.35)+0.07*cos(TAU*t/4.0+0.25)
				var l_raw := (sub*0.74+mid*0.26)*swell
				var r_raw := (sub_r*0.74+mid_r*0.26)*swell_r
				value = l_raw*0.85 + r_raw*0.15
				value_r = r_raw*0.85 + l_raw*0.15
			elif kind=="rain":
				# Warm soft drizzle bed + sporadic delicate stereo-offset water-droplet taps
				var n:=rng.randf_range(-1.0,1.0)
				low=lerpf(low,n,0.17)
				mid=lerpf(mid,low,0.34)
				var nr:=rng_r.randf_range(-1.0,1.0)
				low_r=lerpf(low_r,nr,0.17)
				mid_r=lerpf(mid_r,low_r,0.34)
				var hush := 0.72+0.16*sin(TAU*t/6.0)+0.10*cos(TAU*t/4.0+0.8)
				if rain_drop_env < 0.008 and rng.randf() < 0.0014:
					rain_drop_env = rng.randf_range(0.18, 0.36)
					rain_drop_hz = rng.randf_range(680.0, 1280.0)
					rain_drop_phase = 0.0
				rain_drop_phase += TAU * rain_drop_hz / RATE
				rain_drop_hz *= 0.9996
				var drop_l := sin(rain_drop_phase) * rain_drop_env * 0.22
				rain_drop_env *= 0.986
				if rain_drop_env_r < 0.008 and rng_r.randf() < 0.0014:
					rain_drop_env_r = rng_r.randf_range(0.18, 0.36)
					rain_drop_hz_r = rng_r.randf_range(710.0, 1320.0)
					rain_drop_phase_r = 0.0
				rain_drop_phase_r += TAU * rain_drop_hz_r / RATE
				rain_drop_hz_r *= 0.9996
				var drop_r := sin(rain_drop_phase_r) * rain_drop_env_r * 0.22
				rain_drop_env_r *= 0.986
				var rl := (mid*0.68 + low*0.26 + n*0.035)*hush + drop_l
				var rr := (mid_r*0.68 + low_r*0.26 + nr*0.035)*hush + drop_r
				value = rl*0.84 + rr*0.16
				value_r = rr*0.84 + rl*0.16
			elif kind=="insects":
				# Soft stereo summer-meadow cricket chorus (A slightly left, B slightly right)
				var phrase_a := pow(maxf(0.0, sin(TAU*t/3.0 + 0.2)), 1.6)
				var chirp_a := pow(maxf(0.0, sin(TAU*6.0*t)), 5.0)
				var carrier_a := sin(TAU*(3420.0 + 38.0*sin(TAU*18.0*t))*t) * 0.65
				var voice_a := carrier_a * chirp_a * phrase_a
				var phrase_b := pow(maxf(0.0, sin(TAU*t/4.0 + 2.1)), 2.2)
				var chirp_b := pow(maxf(0.0, sin(TAU*4.5*t + 0.9)), 6.0)
				var carrier_b := sin(TAU*(3880.0 + 24.0*sin(TAU*14.0*t))*t) * 0.42
				var voice_b := carrier_b * chirp_b * phrase_b
				var raw_l := voice_a * 0.84 + voice_b * 0.46
				var raw_r := voice_a * 0.44 + voice_b * 0.88
				low = lerpf(low, raw_l, 0.55)
				low_r = lerpf(low_r, raw_r, 0.55)
				var mod := 0.58 + 0.14*sin(TAU*t/6.0)
				value = low * mod
				value_r = low_r * mod
			# Every loop has a short quiet seam with no hard sample jump.
			var edge := minf(1.0,minf(t,SECONDS-t)/0.10)
			var eg := maxf(0.0,edge)
			samples[index]=value*eg
			samples_r[index]=value_r*eg
		if kind=="birds":
			# Gentle stereo-panned woodland calls & soft distant warbles (organic, never piercing)
			var calls := [
				{"t": 0.65, "len": 0.26, "f0": 1820.0, "df": 360.0, "amp": 0.72, "double": true, "pan": -0.52},
				{"t": 2.35, "len": 0.30, "f0": 2340.0, "df": -290.0, "amp": 0.58, "double": false, "pan": 0.48},
				{"t": 4.20, "len": 0.24, "f0": 1980.0, "df": 420.0, "amp": 0.68, "double": true, "pan": 0.28},
				{"t": 6.45, "len": 0.34, "f0": 2520.0, "df": -380.0, "amp": 0.52, "double": false, "pan": -0.44},
				{"t": 8.15, "len": 0.25, "f0": 1760.0, "df": 310.0, "amp": 0.66, "double": true, "pan": 0.56},
				{"t": 10.10, "len": 0.28, "f0": 2180.0, "df": 260.0, "amp": 0.56, "double": false, "pan": -0.26},
			]
			for call_row: Dictionary in calls:
				var repeats := 2 if bool(call_row.double) else 1
				var pan := clampf(float(call_row.get("pan", 0.0)), -0.65, 0.65)
				var pan_ang := (pan + 1.0) * PI * 0.25
				var g_l := cos(pan_ang)
				var g_r := sin(pan_ang)
				for rep in range(repeats):
					var start := float(call_row.t) + float(rep) * (float(call_row.len) + 0.09)
					var length := float(call_row.len) * (0.86 if rep == 1 else 1.0)
					var f0 := float(call_row.f0) * (1.07 if rep == 1 else 1.0)
					var df := float(call_row.df)
					var amp := float(call_row.amp) * (0.78 if rep == 1 else 1.0)
					var ph := 0.0
					var count := int(length * RATE)
					var base_idx := int(start * RATE)
					for idx in range(count):
						var pos := base_idx + idx
						if pos < 0 or pos >= samples.size():
							continue
						var u := float(idx) / float(maxi(1, count))
						var hz := f0 + df * sin(PI * u) + 28.0 * sin(TAU * 16.0 * u)
						ph += TAU * hz / RATE
						var env := pow(sin(PI * u), 1.85) * exp(-u * 0.55)
						var s := (sin(ph) * 0.88 + sin(ph * 2.0) * 0.08) * env * amp
						samples[pos] += s * g_l
						samples_r[pos] += s * g_r
		var peak := 0.0
		for index in range(n_frames):
			peak = maxf(peak, maxf(absf(samples[index]), absf(samples_r[index])))
		var bytes := PackedByteArray()
		bytes.resize(n_frames*2)
		# A fixed normalized PCM peak across both L/R channels keeps runtime layer caps easy to audit.
		var gain := 0.82/maxf(peak,0.000001)
		for index in range(n_frames):
			samples[index]*=gain
			samples_r[index]*=gain
			bytes.encode_s16(index*2,int(clampf((samples[index]+samples_r[index])*0.5,-1.0,1.0)*32767.0))
		layers[kind]=samples
		layers_r[kind]=samples_r
		var stream := AudioStreamWAV.new()
		stream.format=AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate=RATE
		stream.stereo=false
		stream.data=bytes
		stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin=0
		stream.loop_end=n_frames
		streams[kind]=stream
		peaks[kind]=0.82
	return {"streams":streams,"samples":layers,"samples_r":layers_r,"peaks":peaks,"rate":RATE,"seconds":SECONDS,"bytes":kinds.size()*int(RATE*SECONDS)*10,"source":"original_procedural_environment"}
