"""Compose original SFZ interactive suites & re-sculpt separated Lyria stems into city_sparse_music_v2 bundles.

Suites produced in 数据/音乐资产/游戏音乐包/20261121_crafted_suites/:
  1. first_eave_breeze  (初檐微风 · D Lydian/Major, 58 BPM 4/4, Cello drone + sparse Folk Harp + Felt Piano + Harp/Vibe + Flute)
  2. starlit_bridge     (星河桥影 · F Major/D Minor, 54 BPM 3/4, Felt Piano + Quiet Cello + Harp/Vibe + Clarinet/Marimba)
  3. breezy_reprise     (河湾牧笛 · Decomposed & warm-sculpted stems from breezy_instrumental_pastoral_composition)
"""
import hashlib
import json
import math
from pathlib import Path
import struct
import subprocess
import sys
import wave
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
RATE = 44100
TICKS = 480
SAMPLES = ROOT / "数据/音乐资产/开放音源_20261101"
RENDERER = SAMPLES / "制作工具/sfizz-1.2.3-win64/bin/Release/sfizz_render.exe"
OUT_ROOT = ROOT / "数据/音乐资产/游戏音乐包/20261121_crafted_suites"


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def res_path(path: Path) -> str:
    return "res://" + path.resolve().relative_to(ROOT.resolve()).as_posix()


def delta_ticks(value: int) -> bytes:
    value = max(0, int(value))
    blocks = [value & 127]
    while value := value >> 7:
        blocks.insert(0, (value & 127) | 128)
    return bytes(blocks)


def write_midi(path: Path, notes: list, total_beats: float, bpm: int, beats_per_bar: int) -> None:
    tempo = round(60_000_000 / bpm)
    payload = (
        b"\x00\xff\x51\x03"
        + tempo.to_bytes(3, "big")
        + bytes((0x00, 0xFF, 0x58, 0x04, beats_per_bar, 2, 24, 8))
    )
    events = []
    for beat, duration, pitch, velocity in notes:
        events.append((round(TICKS * beat), 0x90, int(pitch), max(1, min(127, int(velocity)))))
        events.append((round(TICKS * (beat + duration)), 0x80, int(pitch), 0))
    cursor = 0
    for tick, status, pitch, value in sorted(events):
        payload += delta_ticks(tick - cursor) + bytes((status, pitch, value))
        cursor = tick
    end_tick = max(cursor + TICKS, round(total_beats * TICKS))
    payload += delta_ticks(end_tick - cursor) + b"\xff\x2f\x00"
    path.write_bytes(
        b"MThd" + struct.pack(">IHHH", 6, 0, 1, TICKS) + b"MTrk" + struct.pack(">I", len(payload)) + payload
    )


def render_sfz(sfz_rel: str, midi_path: Path, work_dir: Path) -> np.ndarray:
    import shutil
    sfz_path = SAMPLES / "音源" / sfz_rel
    wav_out = work_dir / "render.wav"
    if not wav_out.exists():
        if work_dir.exists():
            shutil.rmtree(work_dir)
        work_dir.parent.mkdir(parents=True, exist_ok=True)
        with (work_dir.parent / (work_dir.name + ".log")).open("wb") as log:
            subprocess.run(
                [
                    sys.executable,
                    "-X",
                    "utf8",
                    str(ROOT / "tools/render_open_sample_midi.py"),
                    "--renderer",
                    str(RENDERER),
                    "--sfz",
                    str(sfz_path),
                    "--midi",
                    str(midi_path),
                    "--out-dir",
                    str(work_dir),
                    "--sample-rate",
                    str(RATE),
                ],
                check=True,
                stdout=log,
                stderr=subprocess.STDOUT,
            )
    return read_wav_stereo(wav_out)


def read_wav_stereo(path: Path) -> np.ndarray:
    with wave.open(str(path), "rb") as w:
        assert w.getframerate() == RATE and w.getnchannels() == 2 and w.getsampwidth() == 2
        raw = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").reshape(-1, 2)
        return raw.astype(np.float32) / 32768.0


def write_wav_stereo(path: Path, data: np.ndarray) -> dict:
    clipped = np.clip(np.rint(data * 32768.0), -32767, 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setparams((2, 2, RATE, len(clipped), "NONE", "not compressed"))
        w.writeframes(clipped.tobytes())
    return {"path": res_path(path), "sha256": sha256_file(path)}


def one_pole_lowpass(x: np.ndarray, cutoff_hz: float) -> np.ndarray:
    """Smooth zero-ringing warm analog-style low-pass filter using FFT roll-off."""
    n = len(x)
    if n == 0:
        return x
    fft_n = 1 << (n - 1).bit_length()
    freqs = np.fft.rfftfreq(fft_n, 1.0 / RATE)
    # Gentle 2nd-order Butterworth-like smooth magnitude rolloff for organic felt warmth
    resp = 1.0 / np.sqrt(1.0 + (freqs / cutoff_hz) ** 4)
    # Subtle warm low-mid bloom around 260 Hz (+1.2 dB)
    bloom = 1.0 + 0.14 * np.exp(-0.5 * ((freqs - 260.0) / 140.0) ** 2)
    h = (resp * bloom).astype(np.float32)
    out = np.empty_like(x)
    for ch in range(2):
        spec = np.fft.rfft(x[:, ch], n=fft_n)
        out[:, ch] = np.fft.irfft(spec * h, n=fft_n)[:n]
    return out


def velvet_room_reverb(x: np.ndarray, wet: float = 0.24, decay_s: float = 1.85, predelay_ms: float = 18.0) -> np.ndarray:
    """Lush stereo intimate chamber room impulse via FFT convolution."""
    if wet <= 0.001 or len(x) == 0:
        return x
    ir_len = int(RATE * (decay_s + 0.2))
    rng = np.random.default_rng(20261121)
    t = np.arange(ir_len, dtype=np.float32) / RATE
    env = np.exp(-t * (6.2 / decay_s))
    # Smooth onset ramp (avoid harsh initial slap)
    onset = np.clip((t - predelay_ms / 1000.0) / 0.035, 0.0, 1.0)
    env = env * onset
    # Decorrelated stereo warm velvet noise
    ir = np.zeros((ir_len, 2), dtype=np.float32)
    for ch in range(2):
        noise = rng.standard_normal(ir_len).astype(np.float32)
        ir[:, ch] = noise * env
    # Darken reverb tail warmly (~2.6 kHz) so room air feels like wood & stone, never metallic
    ir = one_pole_lowpass(ir, 2600.0)
    # Add subtle early wooden chamber reflections
    for delay_ms, gain_l, gain_r in [(21, 0.32, 0.18), (34, 0.16, 0.28), (52, 0.20, 0.14), (71, 0.12, 0.17)]:
        idx = int(RATE * delay_ms / 1000.0)
        if idx < ir_len:
            ir[idx, 0] += gain_l
            ir[idx, 1] += gain_r
    ir /= max(float(np.sqrt(np.sum(ir ** 2) / 2.0)), 1e-6)
    n_out = len(x) + ir_len
    fft_n = 1 << (n_out - 1).bit_length()
    wet_sig = np.empty((len(x), 2), dtype=np.float32)
    for ch in range(2):
        sx = np.fft.rfft(x[:, ch], n=fft_n)
        sh = np.fft.rfft(ir[:, ch], n=fft_n)
        wet_sig[:, ch] = np.fft.irfft(sx * sh, n=fft_n)[: len(x)]
    return x * (1.0 - wet * 0.35) + wet_sig * wet


def smooth_edges(x: np.ndarray, fade_in_s: float = 0.25, fade_out_s: float = 1.6) -> np.ndarray:
    out = x.copy()
    fi = min(len(out), int(RATE * fade_in_s))
    if fi > 0:
        curve = 0.5 - 0.5 * np.cos(np.linspace(0.0, math.pi, fi, dtype=np.float32))
        out[:fi] *= curve[:, None]
    fo = min(len(out), int(RATE * fade_out_s))
    if fo > 0:
        curve = 0.5 + 0.5 * np.cos(np.linspace(0.0, math.pi, fo, dtype=np.float32))
        out[-fo:] *= curve[:, None]
    return out


def authored_harmony_bars(source_id: str, form: list, voicings: dict, bpm: int, beats_per_bar: int, frames: int) -> dict:
    bars = []
    for idx, chord in enumerate(form, 1):
        end = round(idx * beats_per_bar * 60.0 * RATE / bpm)
        pcs = sorted({int(n) % 12 for n in voicings[chord]})
        bars.append({"end_frame": min(end, frames), "pitch_classes": pcs})
        if end >= frames:
            break
    return {"schema": "authored_bar_chords_v1", "source_id": source_id, "bars": bars}


def finalize_bundle(
    out_dir: Path,
    title: str,
    era: str,
    stems: dict,
    layer_specs: list,
    target_bg_rms: float,
    harmony_args: dict | None = None,
    extra_meta: dict | None = None,
) -> dict:
    out_dir.mkdir(parents=True, exist_ok=True)
    frames = max(len(v) for v in stems.values())
    aligned = {}
    for key, arr in stems.items():
        if len(arr) < frames:
            arr = np.pad(arr, ((0, frames - len(arr)), (0, 0)))
        aligned[key] = arr[:frames]
    # Trim dead tail beyond 0.4s after last audible sample
    last = 0
    for arr in aligned.values():
        nz = np.flatnonzero(np.max(np.abs(arr), axis=1) > 1e-4)
        if len(nz):
            last = max(last, int(nz[-1]))
    frames = min(frames, last + int(RATE * 0.45))
    aligned = {k: smooth_edges(v[:frames], 0.12, 0.85) for k, v in aligned.items()}

    # Compute common gain so background has gentle cozy loudness and ALL sums stay < 0.66 peak
    bg_slice = aligned["background"][: min(frames, RATE * 16)]
    bg_rms = max(float(np.sqrt(np.mean(bg_slice ** 2))), 1e-5)
    worst_peak = max(float(np.max(sum(np.abs(v) for v in aligned.values()))), 1e-5)
    gain = min(target_bg_rms / bg_rms, 0.65 / worst_peak)
    scaled = {k: v * gain for k, v in aligned.items()}
    master = sum(scaled.values())
    actual_bound = float(np.max(sum(np.abs(v) for v in scaled.values())))
    assert actual_bound < 0.68, f"Peak bound too high: {actual_bound}"

    master_row = write_wav_stereo(out_dir / "master.wav", master)
    source_id = master_row["sha256"]
    layers = []
    for spec in layer_specs:
        sid = spec["id"]
        wrow = write_wav_stereo(out_dir / f"{sid}.wav", scaled[sid])
        entry = {
            **wrow,
            "id": sid,
            "source_id": source_id,
            "role": spec["role"],
            "layer": spec["layer"],
            "control": spec["control"],
            "automatic_max": spec["automatic_max"],
        }
        if "label" in spec:
            entry["label"] = spec["label"]
        layers.append(entry)

    manifest = {
        "schema": "city_sparse_music_v2",
        "kind": "music",
        "era": era,
        "name": title,
        "source_id": source_id,
        "frames": frames,
        "sample_rate": RATE,
        "channels": 2,
        "common_gain": gain,
        "operations": {"loop_enabled": False, "same_source_only": True},
        "full_mix": master_row,
        "layers": layers,
        "automatic_candidate": True,
        "runtime_ready": False,
        "listening_approved": False,
        "sparse_background_fit_confirmed": False,
        "evidence": {
            "full_endpoint_max_error": 0.0,
            "all_gain_combinations_peak_bound": actual_bound,
            "background_rms": float(np.sqrt(np.mean(scaled["background"] ** 2))),
        },
    }
    if harmony_args:
        manifest["authored_harmony"] = authored_harmony_bars(
            source_id,
            harmony_args["form"],
            harmony_args["voicings"],
            harmony_args["bpm"],
            harmony_args["beats_per_bar"],
            frames,
        )
    if extra_meta:
        manifest.update(extra_meta)
    bundle_path = out_dir / "bundle.json"
    bundle_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"[OK] {title}: {frames/RATE:.2f}s | bg_rms={manifest['evidence']['background_rms']:.4f} | peak_bound={actual_bound:.4f}")
    return {
        "kind": "music",
        "name": title,
        "era": era,
        "source_id": source_id,
        "manifest": res_path(bundle_path),
        "manifest_sha256": sha256_file(bundle_path),
        "automatic_candidate": True,
    }


def build_first_eave_breeze() -> dict:
    """Suite 1: 初檐微风 — D Lydian/Major, 58 BPM 4/4, ultra-light cello drone + occasional harp pluck + spatial layers."""
    out = OUT_ROOT / "first_eave_breeze"
    bpm, bpb = 58, 4
    voicings = {
        "Dmaj7": (38, 45, 50, 57, 61, 66),
        "Bm9":   (35, 42, 47, 54, 61, 62),
        "Gmaj7": (43, 50, 55, 59, 62, 66),
        "A6sus": (45, 52, 57, 62, 64, 66),
        "F#m7":  (42, 49, 54, 57, 61, 64),
        "Em9":   (40, 47, 52, 55, 59, 66),
        "Dadd9": (38, 45, 50, 54, 57, 64),
        "G6":    (43, 50, 55, 59, 64, 67),
    }
    form = [
        "Dmaj7", "Dadd9", "Bm9", "Gmaj7",   "Dmaj7", "Em9", "A6sus", "Dadd9",
        "Bm9",   "G6",    "Dmaj7", "A6sus", "F#m7",  "Gmaj7", "Em9", "A6sus",
        "Gmaj7", "Dadd9", "F#m7",  "Bm9",   "Em9",   "G6",   "A6sus", "Dmaj7",
        "Dadd9", "Gmaj7", "Bm9",   "A6sus", "Em9",   "A6sus", "Dadd9", "Dmaj7",
    ]
    total_beats = len(form) * bpb + 8
    drone_ev, harp_ev, piano_ev, motion_ev, flute_ev = [], [], [], [], []

    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # 1a. Ultra-soft breathing cello open-fifth drone (rests gently on phrase turnarounds)
        if bar not in (7, 15, 23):
            drone_ev.append((b0 + 0.08, 3.72, bass, 30))
            if bar % 2 == 0:
                drone_ev.append((b0 + 0.25, 3.45, fifth, 26))
        else:
            drone_ev.append((b0 + 0.12, 2.8, bass, 26))

        # 1b. Occasional unhurried Folk Harp single plucks (plenty of breathing space!)
        if bar % 2 == 0:
            harp_ev.append((b0 + 0.15, 2.4, root, 44))
            harp_ev.append((b0 + 2.50, 1.8, high, 38))
        else:
            harp_ev.append((b0 + 1.25, 2.2, inner, 40))
            if bar in (3, 9, 13, 19, 25, 29):
                harp_ev.append((b0 + 3.10, 1.5, color, 35))

        # 2. Courtyard warmth: Felt Salamander Piano singing inner chords
        if bar >= 1 and bar not in (7, 15, 31):
            piano_ev.append((b0 + 0.04, 3.4, root, 38))
            piano_ev.append((b0 + 0.55, 2.6, inner, 35))
            if bar % 2 == 1:
                piano_ev.append((b0 + 1.80, 1.9, high, 37))
                piano_ev.append((b0 + 2.90, 1.4, color, 33))
            else:
                piano_ev.append((b0 + 2.20, 1.7, color, 34))
        elif bar in (7, 15, 31):
            piano_ev.append((b0 + 0.10, 3.5, root, 36))
            piano_ev.append((b0 + 0.70, 2.9, high, 33))

        # 3. Waterfront & hills motion: Shimmering Concert Harp + Vibraphone droplets
        if bar in (2, 3, 5, 6, 9, 10, 13, 14, 16, 17, 20, 21, 25, 26, 28, 29):
            motion_ev.append((b0 + 0.50, 1.6, inner + 12, 34))
            motion_ev.append((b0 + 1.50, 1.5, high + 12, 31))
            motion_ev.append((b0 + 2.50, 1.6, color + 12, 29))
            if bar % 4 in (2, 3):
                motion_ev.append((b0 + 3.25, 1.2, high + 12, 28))

        # 4. Civic / Landmark detail: Distant breathy Flute response phrases (>65% silent)
        if bar in (4, 8, 12, 17, 22, 27, 30):
            flute_ev.append((b0 + 1.00, 1.6, color + 12, 34))
            flute_ev.append((b0 + 2.65, 1.25, high + 12, 30))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("drone", drone_ev), ("harp", harp_ev), ("piano", piano_ev), ("motion", motion_ev), ("flute", flute_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    drone_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "drone.mid", out / "work_drone")
    harp_raw = render_sfz("VCSL/Chordophones/Composite Chordophones/Folk Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    piano_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    vibe_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Soft Mallets.sfz", midi_dir / "motion.mid", out / "work_motion")
    flute_raw = render_sfz("VSCO-2-CE/FluteSusNV.sfz", midi_dir / "flute.mid", out / "work_flute")

    # Warm felt-room mastering
    n_bg = max(len(drone_raw), len(harp_raw))
    d_pad = np.pad(drone_raw, ((0, n_bg - len(drone_raw)), (0, 0)))
    h_pad = np.pad(harp_raw, ((0, n_bg - len(harp_raw)), (0, 0)))
    # Soften cello drone warmly + float sparse harp plucks over it in lush room air
    bg_mix = one_pole_lowpass(d_pad, 1750.0) * 0.42 + one_pole_lowpass(h_pad, 3600.0) * 0.68
    bg_mix = velvet_room_reverb(bg_mix, wet=0.28, decay_s=2.1)

    body_mix = velvet_room_reverb(one_pole_lowpass(piano_raw, 2350.0) * 0.86, wet=0.26, decay_s=1.9)
    motion_mix = velvet_room_reverb(one_pole_lowpass(vibe_raw, 4200.0) * 0.62, wet=0.34, decay_s=2.4)
    detail_mix = velvet_room_reverb(one_pole_lowpass(flute_raw, 3400.0) * 0.58, wet=0.38, decay_s=2.5)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "底音与拨弦"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.48, "label": "庭院毡琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "水岸柔钟"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "前场长笛"},
    ]
    return finalize_bundle(
        out,
        "初檐微风 · 轻底音与拨弦",
        "pastoral",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.028,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "meadow", "authored_by": "original_sfz_suite"},
    )


def build_starlit_bridge() -> dict:
    """Suite 2: 星河桥影 — F Major / D Minor, 54 BPM 3/4 twilight waltz nocturne."""
    out = OUT_ROOT / "starlit_bridge"
    bpm, bpb = 54, 3
    voicings = {
        "Fmaj9":  (41, 48, 53, 57, 64, 67),
        "Dm9":    (38, 45, 50, 57, 60, 64),
        "Bbmaj7": (34, 41, 46, 53, 57, 62),
        "C6sus":  (36, 43, 48, 55, 57, 62),
        "Am7":    (45, 52, 57, 60, 64, 67),
        "Gm9":    (43, 50, 55, 58, 62, 69),
        "Fadd9":  (41, 48, 53, 57, 60, 67),
    }
    form = [
        "Fmaj9", "Dm9", "Bbmaj7", "C6sus",  "Fadd9", "Am7", "Gm9", "C6sus",
        "Dm9",   "Bbmaj7", "Fmaj9", "C6sus", "Gm9", "Am7", "Bbmaj7", "C6sus",
        "Fmaj9", "Am7", "Dm9", "Bbmaj7",    "Gm9", "C6sus", "Fadd9", "Fmaj9",
        "Bbmaj7", "Fmaj9", "Gm9", "C6sus",  "Dm9", "Bbmaj7", "C6sus", "Fadd9",
    ]
    total_beats = len(form) * bpb + 8
    piano_ev, cello_ev, harp_ev, clar_ev = [], [], [], []

    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # 1. Felt Nocturne Piano (ultra-sparse 3/4 waltz pulse)
        piano_ev.append((b0 + 0.05, 2.75, bass, 34))
        piano_ev.append((b0 + 0.65, 2.15, fifth, 31))
        if bar % 2 == 0:
            piano_ev.append((b0 + 1.85, 1.55, high, 36))
        elif bar in (3, 7, 11, 15, 19, 23, 27, 31):
            piano_ev.append((b0 + 1.40, 1.80, color, 33))

        # 2. Quiet Cello Ensemble singing tender nocturnal arcs
        if bar not in (0, 7, 15, 23, 31):
            cello_ev.append((b0 + 0.20, 2.65, root, 36))
            if bar % 3 == 1:
                cello_ev.append((b0 + 1.50, 1.40, inner, 33))

        # 3. Shimmering Concert Harp river reflections
        if bar in (1, 2, 5, 6, 9, 10, 13, 14, 17, 18, 21, 22, 25, 26, 29, 30):
            harp_ev.append((b0 + 0.50, 1.6, high, 35))
            harp_ev.append((b0 + 1.50, 1.5, color, 32))
            harp_ev.append((b0 + 2.25, 1.2, root + 12, 30))

        # 4. Warm Clarinet gentle workshop/bridge replies
        if bar in (3, 9, 14, 19, 25, 29):
            clar_ev.append((b0 + 0.85, 1.55, high, 34))
            clar_ev.append((b0 + 2.45, 0.95, color, 30))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("piano", piano_ev), ("cello", cello_ev), ("harp", harp_ev), ("clar", clar_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    p_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    c_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    h_raw = render_sfz("VSCO-2-CE/Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    cl_raw = render_sfz("VSCO-2-CE/ClarinetSus.sfz", midi_dir / "clar.mid", out / "work_clar")

    bg_mix = velvet_room_reverb(one_pole_lowpass(p_raw, 2100.0) * 0.82, wet=0.30, decay_s=2.3)
    body_mix = velvet_room_reverb(one_pole_lowpass(c_raw, 2000.0) * 0.65, wet=0.28, decay_s=2.2)
    motion_mix = velvet_room_reverb(one_pole_lowpass(h_raw, 3900.0) * 0.72, wet=0.32, decay_s=2.4)
    detail_mix = velvet_room_reverb(one_pole_lowpass(cl_raw, 2800.0) * 0.56, wet=0.34, decay_s=2.3)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "夜色毡琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.45, "label": "暖弦大提琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "星河竖琴"},
        {"id": "detail", "role": "response", "layer": 2, "control": "craft", "automatic_max": 0.30, "label": "街巷单簧管"},
    ]
    return finalize_bundle(
        out,
        "星河桥影 · 暮夜小圆舞曲",
        "renaissance",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.026,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "river", "authored_by": "original_sfz_suite"},
    )


def build_breezy_reprise() -> dict:
    """Suite 3: 河湾牧笛 — Decompose & warmly re-sculpt existing separated Lyria stems into a light 3-layer spatial suite."""
    out = OUT_ROOT / "breezy_reprise"
    stem_dir = ROOT / "数据/音乐资产/制作批次/lyria_evening_20261103_v1/breezy_instrumental_pastoral_composition/stems"
    guitar = read_wav_stereo(stem_dir / "coarse_six_guitar.wav")
    piano = read_wav_stereo(stem_dir / "coarse_six_piano.wav")
    other = read_wav_stereo(stem_dir / "coarse_six_other.wav")

    # Select a musical 120s window with clean organic breathing fade-in/out
    n = min(len(guitar), len(piano), len(other), RATE * 120)
    g = smooth_edges(guitar[:n], 1.5, 3.0)
    p = smooth_edges(piano[:n], 1.5, 3.0)
    o = smooth_edges(other[:n], 2.0, 3.5)

    # Decompose & sculpt:
    # - background: airy plucked guitar + whisper-soft warm low-passed piano halo (never dense!)
    bg_mix = velvet_room_reverb(one_pole_lowpass(g, 3600.0) * 1.15 + one_pole_lowpass(p, 1450.0) * 0.28, wet=0.22, decay_s=1.8)
    # - body (courtyard enclosure): warm felt-sculpted piano body
    body_mix = velvet_room_reverb(one_pole_lowpass(p, 2600.0) * 0.90, wet=0.24, decay_s=1.9)
    # - motion (waterfront/hills): warm pastoral strings & winds from `other`, softened @ 3.2 kHz
    motion_mix = velvet_room_reverb(one_pole_lowpass(o, 3200.0) * 0.65, wet=0.26, decay_s=2.0)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "清风吉他"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "庭院钢琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.38, "label": "原野弦风"},
    ]
    return finalize_bundle(
        out,
        "河湾牧笛 · 拆轨重编版",
        "modern_eco",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix},
        specs,
        target_bg_rms=0.028,
        harmony_args=None,
        extra_meta={"scene": "first_home", "authored_by": "rearranged_lyria_stems"},
    )


def build_clockwork_conservatory() -> dict:
    """Suite 4: 发条花房 — A minor / C major, 76 BPM 6/8 warm wooden marimba + cello pizz + felt piano + clarinet."""
    out = OUT_ROOT / "clockwork_conservatory"
    bpm, bpb = 76, 6  # compound 6/8 feel (eighth-note pulse = 2 dotted-quarter beats per bar)
    voicings = {
        "Am9":   (45, 52, 57, 60, 64, 71),
        "Fmaj7": (41, 48, 53, 57, 60, 64),
        "Cmaj9": (36, 43, 48, 55, 62, 64),
        "G6":    (43, 50, 55, 59, 64, 67),
        "Dm9":   (38, 45, 50, 57, 60, 64),
        "Em7":   (40, 47, 52, 55, 59, 62),
        "E7sus": (40, 47, 52, 57, 59, 64),
    }
    form = [
        "Am9", "Fmaj7", "Cmaj9", "G6",    "Am9", "Dm9", "E7sus", "Am9",
        "Fmaj7", "Cmaj9", "Dm9", "G6",    "Cmaj9", "Em7", "Dm9", "E7sus",
        "Am9", "G6", "Fmaj7", "Cmaj9",    "Dm9", "Am9", "E7sus", "Am9",
        "Fmaj7", "G6", "Cmaj9", "Em7",    "Dm9", "E7sus", "Am9", "Am9",
    ]
    total_beats = len(form) * bpb + 8
    marimba_ev, pizz_ev, piano_ev, vibe_ev, clar_ev = [], [], [], [], []

    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # 1a. Gentle wooden marimba clockwork pulse (sparse, airy — never frantic!)
        marimba_ev.append((b0 + 0.05, 0.9, root, 40))
        marimba_ev.append((b0 + 2.05, 0.85, high, 34))
        if bar % 2 == 0:
            marimba_ev.append((b0 + 3.05, 0.95, inner, 37))
            marimba_ev.append((b0 + 5.05, 0.75, high, 31))
        else:
            marimba_ev.append((b0 + 4.05, 0.9, color, 33))

        # 1b. Soft cello pizzicato warm heartbeat on beat 1 & 4
        pizz_ev.append((b0 + 0.04, 1.4, bass, 42))
        if bar % 2 == 1 and bar not in (7, 15, 23, 31):
            pizz_ev.append((b0 + 3.04, 1.2, fifth, 36))

        # 2. Enclosed glasshouse courtyard: Warm felt Salamander piano waltz chords
        if bar >= 1 and bar not in (7, 15, 31):
            piano_ev.append((b0 + 0.06, 2.7, root, 37))
            piano_ev.append((b0 + 1.50, 1.8, inner, 33))
            piano_ev.append((b0 + 3.06, 2.5, high, 35))

        # 3. Sunlit glasshouse motion: Soft Vibraphone glistening 6/8 shimmer
        if bar in (2, 3, 6, 9, 10, 13, 14, 17, 18, 21, 22, 25, 26, 29, 30):
            vibe_ev.append((b0 + 0.50, 2.2, high + 12, 30))
            vibe_ev.append((b0 + 3.50, 2.2, color, 28))

        # 4. Artisan/Clocktower detail: Warm playful Clarinet replies
        if bar in (4, 8, 12, 16, 20, 24, 28):
            clar_ev.append((b0 + 1.00, 1.8, high, 35))
            clar_ev.append((b0 + 3.00, 1.6, color, 32))
            clar_ev.append((b0 + 4.75, 1.1, high, 29))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("marimba", marimba_ev), ("pizz", pizz_ev), ("piano", piano_ev), ("vibe", vibe_ev), ("clar", clar_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    m_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Marimba.sfz", midi_dir / "marimba.mid", out / "work_marimba")
    pz_raw = render_sfz("VSCO-2-CE/CelloEnsPizz.sfz", midi_dir / "pizz.mid", out / "work_pizz")
    p_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    v_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Soft Mallets.sfz", midi_dir / "vibe.mid", out / "work_vibe")
    cl_raw = render_sfz("VSCO-2-CE/ClarinetSus.sfz", midi_dir / "clar.mid", out / "work_clar")

    n_bg = max(len(m_raw), len(pz_raw))
    m_pad = np.pad(m_raw, ((0, n_bg - len(m_raw)), (0, 0)))
    pz_pad = np.pad(pz_raw, ((0, n_bg - len(pz_raw)), (0, 0)))
    bg_mix = velvet_room_reverb(one_pole_lowpass(m_pad, 2900.0) * 0.65 + one_pole_lowpass(pz_pad, 2000.0) * 0.58, wet=0.26, decay_s=1.9)
    body_mix = velvet_room_reverb(one_pole_lowpass(p_raw, 2300.0) * 0.84, wet=0.26, decay_s=2.0)
    motion_mix = velvet_room_reverb(one_pole_lowpass(v_raw, 3600.0) * 0.58, wet=0.34, decay_s=2.3)
    detail_mix = velvet_room_reverb(one_pole_lowpass(cl_raw, 2750.0) * 0.56, wet=0.34, decay_s=2.2)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "木琴与拨弦"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "花房毡琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.35, "label": "玻璃光钟"},
        {"id": "detail", "role": "response", "layer": 2, "control": "craft", "automatic_max": 0.30, "label": "工坊单簧管"},
    ]
    return finalize_bundle(
        out,
        "发条花房 · 轻木琴圆舞",
        "clockwork",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.027,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "clockwork", "authored_by": "original_sfz_suite"},
    )


def build_sylvan_strings() -> dict:
    """Suite 5: 林泉弦语 — Decompose & warmly re-sculpt existing chamber_trio_for_strings stems."""
    out = OUT_ROOT / "sylvan_strings"
    stem_dir = ROOT / "数据/音乐资产/制作批次/lyria_evening_20261103_v1/chamber_trio_for_strings/stems"
    guitar = read_wav_stereo(stem_dir / "coarse_six_guitar.wav")
    other = read_wav_stereo(stem_dir / "coarse_six_other.wav")

    n = min(len(guitar), len(other), RATE * 124)
    g = smooth_edges(guitar[:n], 1.8, 3.2)
    o = smooth_edges(other[:n], 2.2, 3.6)

    # Background: airy softened plucked chamber guitar/strings foundation
    bg_mix = velvet_room_reverb(one_pole_lowpass(g, 2900.0) * 0.85, wet=0.28, decay_s=2.1)
    # Body (courtyard enclosure): lush velvety chamber strings
    body_mix = velvet_room_reverb(one_pole_lowpass(o, 2700.0) * 0.82, wet=0.30, decay_s=2.2)
    # Motion (waterfront/hills): crystalline upper shimmer from guitar + strings breath
    motion_mix = velvet_room_reverb(one_pole_lowpass(g * 0.40 + o * 0.35, 3800.0), wet=0.34, decay_s=2.4)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "清泉拨弦"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.45, "label": "室内弦乐"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.35, "label": "林间余韵"},
    ]
    return finalize_bundle(
        out,
        "林泉弦语 · 室内三重奏",
        "modern_eco",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix},
        specs,
        target_bg_rms=0.027,
        harmony_args=None,
        extra_meta={"scene": "river", "authored_by": "rearranged_lyria_stems"},
    )


def build_sunlit_canopy() -> dict:
    """Suite 6: 晴窗绿荫 — Modern Eco original in G Lydian (64 BPM 4/4): warm cello fifths + folk harp + felt piano + vibraphone + breathy flute."""
    out = OUT_ROOT / "sunlit_canopy"
    bpm, bpb = 64, 4
    voicings = {
        "Gmaj9":  (43, 50, 55, 59, 62, 66),  # G2 D3 G3 B3 D4 F#4
        "A6/G":   (43, 50, 57, 61, 64, 66),  # G2 D3 A3 C#4 E4 F#4 (Lydian shimmer!)
        "Em9":    (40, 47, 52, 55, 59, 66),  # E2 B2 E3 G3 B3 F#4
        "Cmaj7#11": (36, 43, 48, 55, 59, 66),# C2 G2 C3 G3 B3 F#4
        "D6sus4": (38, 45, 50, 55, 57, 62),  # D2 A2 D3 G3 A3 D4
        "Bm7":    (35, 42, 47, 54, 57, 62),  # B1 F#2 B2 F#3 A3 D4
    }
    form = [
        "Gmaj9", "A6/G", "Em9", "D6sus4",        "Cmaj7#11", "Gmaj9", "A6/G", "D6sus4",
        "Gmaj9", "Bm7", "Cmaj7#11", "A6/G",      "Em9", "D6sus4", "Gmaj9", "Gmaj9",
        "Cmaj7#11", "A6/G", "Bm7", "Em9",        "Cmaj7#11", "D6sus4", "Gmaj9", "A6/G",
        "Em9", "Cmaj7#11", "D6sus4", "Bm7",      "Cmaj7#11", "D6sus4", "Gmaj9", "Gmaj9",
    ]
    total_beats = len(form) * bpb + 6
    cello_ev, harp_ev, piano_ev, vibe_ev, flute_ev = [], [], [], [], []

    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # 1a. Warm quiet cello harmonic fifth bed (open, airy, slow breathing)
        cello_ev.append((b0 + 0.04, 3.85, bass, 34))
        if bar % 2 == 0:
            cello_ev.append((b0 + 0.12, 3.70, fifth, 28))

        # 1b. Flowing organic folk harp (sunlight through leaves — gentle 2-3 sparse plucks per bar)
        harp_ev.append((b0 + 0.06, 2.2, root, 38))
        harp_ev.append((b0 + 1.54, 2.0, inner, 33))
        if bar % 2 == 0:
            harp_ev.append((b0 + 2.54, 2.1, high, 35))
            if bar % 4 == 0:
                harp_ev.append((b0 + 3.52, 1.8, color, 29))
        else:
            harp_ev.append((b0 + 3.04, 2.0, color, 31))

        # 2. Enclosed green courtyard: Sunlit felt Salamander piano voicings
        if bar >= 1 and bar not in (7, 15, 31):
            piano_ev.append((b0 + 0.05, 3.2, root, 35))
            piano_ev.append((b0 + 0.10, 3.1, high, 31))
            if bar % 2 == 1:
                piano_ev.append((b0 + 2.06, 2.0, color, 29))

        # 3. Waterfront & eco-canal motion: Soft Vibraphone dewdrop harmonics
        if bar in (2, 3, 5, 6, 10, 11, 14, 17, 18, 21, 22, 25, 26, 29, 30):
            vibe_ev.append((b0 + 1.00, 2.5, color + 12 if color <= 64 else color, 28))
            vibe_ev.append((b0 + 3.00, 2.3, high + 12 if high <= 62 else high, 26))

        # 4. Timber/Glass pavilion detail: Breathy airy Concert Flute phrases (wide breathing rests)
        if bar in (4, 8, 12, 16, 20, 24, 28):
            flute_ev.append((b0 + 0.50, 1.8, high + 12 if high <= 62 else high, 33))
            flute_ev.append((b0 + 2.40, 1.5, color + 12 if color <= 64 else color, 30))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("cello", cello_ev), ("harp", harp_ev), ("piano", piano_ev), ("vibe", vibe_ev), ("flute", flute_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    c_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    h_raw = render_sfz("VCSL/Chordophones/Composite Chordophones/Folk Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    p_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    v_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Soft Mallets.sfz", midi_dir / "vibe.mid", out / "work_vibe")
    f_raw = render_sfz("VSCO-2-CE/FluteSusNV.sfz", midi_dir / "flute.mid", out / "work_flute")

    n_bg = max(len(c_raw), len(h_raw))
    c_pad = np.pad(c_raw, ((0, n_bg - len(c_raw)), (0, 0)))
    h_pad = np.pad(h_raw, ((0, n_bg - len(h_raw)), (0, 0)))
    bg_mix = velvet_room_reverb(one_pole_lowpass(c_pad, 1550.0) * 0.48 + one_pole_lowpass(h_pad, 3300.0) * 0.72, wet=0.30, decay_s=2.2)
    body_mix = velvet_room_reverb(one_pole_lowpass(p_raw, 2350.0) * 0.85, wet=0.28, decay_s=2.1)
    motion_mix = velvet_room_reverb(one_pole_lowpass(v_raw, 3800.0) * 0.56, wet=0.36, decay_s=2.5)
    detail_mix = velvet_room_reverb(one_pole_lowpass(f_raw, 3100.0) * 0.52, wet=0.38, decay_s=2.4)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "绿荫竖琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "晴窗毡琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "晨露柔钟"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "木亭柔笛"},
    ]
    return finalize_bundle(
        out,
        "晴窗绿荫 · 生态竖琴与柔笛",
        "modern_eco",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.027,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "eco_canopy", "authored_by": "original_sfz_suite"},
    )


def build_rainy_alley_tea() -> dict:
    """Suite 7: 雨巷茶烟 — Intimate rainy twilight & cozy alley chamber nocturne in G Minor / Bb Major (52 BPM 4/4)."""
    out = OUT_ROOT / "rainy_alley_tea"
    bpm, bpb = 52, 4
    voicings = {
        "Gm9":     (43, 50, 55, 58, 62, 69),  # G2 D3 G3 Bb3 D4 A4
        "Ebmaj9":  (39, 46, 51, 55, 58, 65),  # Eb2 Bb2 Eb3 G3 Bb3 F4
        "Cm9":     (36, 43, 48, 51, 55, 62),  # C2 G2 C3 Eb3 G3 D4
        "F13sus4": (41, 48, 53, 58, 62, 64),  # F2 C3 F3 Bb3 D4 E4
        "Bbmaj9":  (34, 41, 46, 50, 53, 60),  # Bb1 F2 Bb2 D3 F3 C4
        "Dm7":     (38, 45, 50, 53, 57, 60),  # D2 A2 D3 F3 A3 C4
        "C6/G":    (43, 48, 55, 57, 60, 64),  # G2 C3 G3 A3 C4 E4 (warm Dorian ray)
    }
    form = [
        "Gm9", "Ebmaj9", "Cm9", "F13sus4",       "Bbmaj9", "Dm7", "Cm9", "Gm9",
        "Gm9", "C6/G", "Ebmaj9", "F13sus4",      "Bbmaj9", "Cm9", "Dm7", "Gm9",
        "Ebmaj9", "F13sus4", "Dm7", "Gm9",       "Cm9", "F13sus4", "Bbmaj9", "Dm7",
        "Cm9", "C6/G", "Ebmaj9", "Dm7",          "Cm9", "F13sus4", "Gm9", "Gm9",
    ]
    total_beats = len(form) * bpb + 6
    cello_ev, piano_ev, harp_ev, vibe_ev, clar_ev = [], [], [], [], []

    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # 1a. Warm quiet bowed cello rain-bed
        cello_ev.append((b0 + 0.06, 3.82, bass, 33))
        if bar % 2 == 1:
            cello_ev.append((b0 + 0.14, 3.65, fifth, 26))

        # 1b. Soft felt Salamander piano slow twilight drops (spacious & warm)
        piano_ev.append((b0 + 0.04, 3.50, root, 36))
        piano_ev.append((b0 + 0.08, 3.40, inner, 32))
        if bar % 2 == 0:
            piano_ev.append((b0 + 1.54, 2.20, high, 31))
            piano_ev.append((b0 + 3.04, 1.80, color, 28))
        else:
            piano_ev.append((b0 + 2.04, 2.00, color, 30))

        # 2. Enclosed courtyard/alley: Intimate Folk Harp rain-patter arpeggio
        if bar >= 1 and bar not in (7, 15, 23, 31):
            harp_ev.append((b0 + 0.52, 2.0, inner, 34))
            harp_ev.append((b0 + 1.52, 2.0, high, 31))
            if bar % 3 != 0:
                harp_ev.append((b0 + 2.52, 2.0, color, 32))

        # 3. Waterfront & rain ripples: Soft Vibraphone crystalline drops
        if bar in (2, 3, 6, 9, 10, 13, 14, 17, 18, 21, 22, 26, 27, 29, 30):
            vibe_ev.append((b0 + 1.00, 2.6, high + 12 if high <= 62 else high, 27))
            vibe_ev.append((b0 + 3.00, 2.4, color + 12 if color <= 64 else color, 24))

        # 4. Craft & tea-house warmth: Velvety low-register Clarinet sigh phrases
        if bar in (4, 8, 12, 16, 20, 24, 28):
            clar_ev.append((b0 + 0.50, 1.9, high, 32))
            clar_ev.append((b0 + 2.50, 1.5, inner, 28))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("cello", cello_ev), ("piano", piano_ev), ("harp", harp_ev), ("vibe", vibe_ev), ("clar", clar_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    c_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    p_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    h_raw = render_sfz("VCSL/Chordophones/Composite Chordophones/Folk Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    v_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Soft Mallets.sfz", midi_dir / "vibe.mid", out / "work_vibe")
    cl_raw = render_sfz("VSCO-2-CE/ClarinetSus.sfz", midi_dir / "clar.mid", out / "work_clar")

    n_bg = max(len(c_raw), len(p_raw))
    c_pad = np.pad(c_raw, ((0, n_bg - len(c_raw)), (0, 0)))
    p_pad = np.pad(p_raw, ((0, n_bg - len(p_raw)), (0, 0)))
    bg_mix = velvet_room_reverb(one_pole_lowpass(c_pad, 1350.0) * 0.44 + one_pole_lowpass(p_pad, 1950.0) * 0.78, wet=0.34, decay_s=2.4)
    body_mix = velvet_room_reverb(one_pole_lowpass(h_raw, 2900.0) * 0.80, wet=0.30, decay_s=2.2)
    motion_mix = velvet_room_reverb(one_pole_lowpass(v_raw, 3400.0) * 0.54, wet=0.38, decay_s=2.6)
    detail_mix = velvet_room_reverb(one_pole_lowpass(cl_raw, 2400.0) * 0.52, wet=0.36, decay_s=2.3)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "细雨毡琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.48, "label": "茶馆竖琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "檐下雨钟"},
        {"id": "detail", "role": "response", "layer": 2, "control": "craft", "automatic_max": 0.30, "label": "巷尾单簧管"},
    ]
    return finalize_bundle(
        out,
        "雨巷茶烟 · 细雨暖灯夜曲",
        "renaissance",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.026,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "rain", "authored_by": "original_sfz_suite"},
    )


def build_dawn_carillon_plaza() -> dict:
    """Suite 8: 晨钟广场 — Radiant morning civic & landmark sarabande in C Lydian / G Major (62 BPM 3/4)."""
    out = OUT_ROOT / "dawn_carillon_plaza"
    bpm, bpb = 62, 3
    voicings = {
        "Cmaj9":  (36, 43, 48, 55, 59, 62),  # C2 G2 C3 G3 B3 D4
        "D6/C":   (36, 45, 50, 54, 57, 64),  # C2 A2 D3 F#3 A3 E4 (Lydian sunrise!)
        "Em9":    (40, 47, 52, 55, 59, 66),  # E2 B2 E3 G3 B3 F#4
        "Gmaj9":  (43, 50, 55, 59, 62, 66),  # G2 D3 G3 B3 D4 F#4
        "Am9":    (45, 52, 57, 60, 64, 67),  # A2 E3 A3 C4 E4 G4
        "Bm7":    (35, 42, 47, 54, 57, 62),  # B1 F#2 B2 F#3 A3 D4
        "D9sus4": (38, 45, 50, 55, 57, 64),  # D2 A2 D3 G3 A3 E4
    }
    form = [
        "Cmaj9", "D6/C", "Em9", "Gmaj9",         "Am9", "Bm7", "Cmaj9", "D9sus4",
        "Gmaj9", "D6/C", "Em9", "Bm7",           "Cmaj9", "Am9", "D9sus4", "Gmaj9",
        "Cmaj9", "Em9", "D6/C", "Gmaj9",         "Am9", "Cmaj9", "Bm7", "D9sus4",
        "Em9", "Cmaj9", "Am9", "D9sus4",         "Cmaj9", "D6/C", "Gmaj9", "Gmaj9",
    ]
    total_beats = len(form) * bpb + 6
    cello_ev, harp_ev, piano_ev, flute_ev, vibe_ev = [], [], [], [], []

    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # 1a. Warm sunlit cello pedal foundation
        cello_ev.append((b0 + 0.04, 2.86, bass, 34))
        if bar % 2 == 0:
            cello_ev.append((b0 + 0.10, 2.75, fifth, 27))

        # 1b. Airy 3/4 morning Folk Harp arpeggio
        harp_ev.append((b0 + 0.04, 2.0, root, 38))
        harp_ev.append((b0 + 1.04, 1.8, inner, 34))
        if bar % 2 == 0:
            harp_ev.append((b0 + 2.04, 1.8, high, 36))
        else:
            harp_ev.append((b0 + 2.04, 1.8, color, 32))

        # 2. Courtyard & Square body: Sunlit felt Salamander Piano harmonies
        if bar >= 1 and bar not in (7, 15, 23, 31):
            piano_ev.append((b0 + 0.05, 2.4, root, 35))
            piano_ev.append((b0 + 0.10, 2.3, high, 31))
            if bar % 2 == 1:
                piano_ev.append((b0 + 1.54, 1.4, color, 28))

        # 3. River breeze & hilltop motion: Singing airy Concert Flute
        if bar in (2, 3, 6, 10, 11, 14, 18, 19, 22, 26, 27, 30):
            flute_ev.append((b0 + 0.06, 1.8, high + 12 if high <= 62 else high, 33))
            flute_ev.append((b0 + 2.00, 1.0, color + 12 if color <= 64 else color, 29))

        # 4. Grand landmarks & civic forecourt detail: Crystalline Vibraphone carillon chimes
        if bar in (0, 4, 8, 12, 16, 20, 24, 28):
            vibe_ev.append((b0 + 0.04, 2.6, color + 12 if color <= 64 else color, 32))
            vibe_ev.append((b0 + 1.52, 2.2, high + 12 if high <= 62 else high, 28))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("cello", cello_ev), ("harp", harp_ev), ("piano", piano_ev), ("flute", flute_ev), ("vibe", vibe_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    c_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    h_raw = render_sfz("VCSL/Chordophones/Composite Chordophones/Folk Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    p_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    f_raw = render_sfz("VSCO-2-CE/FluteSusNV.sfz", midi_dir / "flute.mid", out / "work_flute")
    v_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Soft Mallets.sfz", midi_dir / "vibe.mid", out / "work_vibe")

    n_bg = max(len(c_raw), len(h_raw))
    c_pad = np.pad(c_raw, ((0, n_bg - len(c_raw)), (0, 0)))
    h_pad = np.pad(h_raw, ((0, n_bg - len(h_raw)), (0, 0)))
    bg_mix = velvet_room_reverb(one_pole_lowpass(c_pad, 1550.0) * 0.46 + one_pole_lowpass(h_pad, 3400.0) * 0.74, wet=0.30, decay_s=2.2)
    body_mix = velvet_room_reverb(one_pole_lowpass(p_raw, 2400.0) * 0.84, wet=0.28, decay_s=2.1)
    motion_mix = velvet_room_reverb(one_pole_lowpass(f_raw, 3150.0) * 0.54, wet=0.36, decay_s=2.4)
    detail_mix = velvet_room_reverb(one_pole_lowpass(v_raw, 4000.0) * 0.58, wet=0.38, decay_s=2.6)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "晨光竖琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "广场毡琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "长笛微风"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.34, "label": "钟楼柔钟"},
    ]
    return finalize_bundle(
        out,
        "晨钟广场 · 礼乐晨光序曲",
        "pastoral",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.027,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "civic", "authored_by": "original_sfz_suite"},
    )


def build_autumn_amber_chimes() -> dict:
    """Suite 9: 秋林晚钟 — Dedicated autumn_gold chamber waltz in A Minor / C Major (56 BPM 3/4): warm cello + mellow marimba/harp + felt piano + nostalgic flute."""
    out = OUT_ROOT / "autumn_amber_chimes"
    bpm, bpb = 56, 3
    voicings = {
        "Am9":     (45, 52, 57, 60, 64, 71),  # A2 E3 A3 C4 E4 B4
        "Fmaj9":   (41, 48, 53, 57, 60, 67),  # F2 C3 F3 A3 C4 G4
        "Dm9":     (38, 45, 50, 53, 57, 64),  # D2 A2 D3 F3 A3 E4
        "Cmaj9":   (36, 43, 48, 55, 59, 62),  # C2 G2 C3 G3 B3 D4
        "G6sus4":  (43, 50, 55, 57, 60, 64),  # G2 D3 G3 A3 C4 E4
        "Em7":     (40, 47, 52, 55, 59, 62),  # E2 B2 E3 G3 B3 D4
        "E7sus4":  (40, 47, 52, 57, 59, 62),  # E2 B2 E3 A3 B3 D4
    }
    form = [
        "Am9", "Fmaj9", "Cmaj9", "G6sus4",       "Dm9", "Am9", "Em7", "Am9",
        "Am9", "Dm9", "Fmaj9", "Cmaj9",          "G6sus4", "Em7", "E7sus4", "Am9",
        "Fmaj9", "G6sus4", "Cmaj9", "Am9",       "Dm9", "Em7", "Fmaj9", "G6sus4",
        "Dm9", "Fmaj9", "Cmaj9", "Em7",          "Dm9", "E7sus4", "Am9", "Am9",
    ]
    total_beats = len(form) * bpb + 6
    cello_ev, harp_ev, marimba_ev, piano_ev, flute_ev = [], [], [], [], []

    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # 1a. Warm bowed cello golden autumn pedal
        cello_ev.append((b0 + 0.05, 2.86, bass, 34))
        if bar % 2 == 0:
            cello_ev.append((b0 + 0.12, 2.74, fifth, 26))

        # 1b. Gentle 3/4 Folk Harp falling-leaf arpeggios + whisper marimba leaf pulse
        harp_ev.append((b0 + 0.04, 2.0, root, 37))
        harp_ev.append((b0 + 1.04, 1.8, inner, 33))
        if bar % 2 == 0:
            harp_ev.append((b0 + 2.04, 1.8, high, 34))
        else:
            harp_ev.append((b0 + 2.04, 1.8, color if color <= 67 else high, 31))

        # 2. Enclosed courtyard body: Warm felt Salamander Grand Piano autumn chords
        if bar >= 1 and bar not in (7, 15, 23, 31):
            piano_ev.append((b0 + 0.06, 2.4, root, 35))
            piano_ev.append((b0 + 0.12, 2.3, high, 30))
            if bar % 2 == 1:
                piano_ev.append((b0 + 1.54, 1.4, inner, 28))

        # 3. Waterfront / hillside breeze motion: Mellow wooden Marimba amber chimes
        if bar in (2, 3, 5, 6, 10, 11, 14, 17, 18, 21, 22, 25, 26, 29, 30):
            marimba_ev.append((b0 + 0.52, 1.4, high, 32))
            marimba_ev.append((b0 + 2.02, 1.2, inner, 28))

        # 4. Craft & twilight detail: Nostalgic Concert Flute autumn sighs (generous rests)
        if bar in (4, 8, 12, 16, 20, 24, 28):
            flute_ev.append((b0 + 0.08, 1.8, high + 12 if high <= 62 else high, 32))
            flute_ev.append((b0 + 2.00, 0.95, inner + 12 if inner <= 60 else inner, 28))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("cello", cello_ev), ("harp", harp_ev), ("marimba", marimba_ev), ("piano", piano_ev), ("flute", flute_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    c_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    h_raw = render_sfz("VCSL/Chordophones/Composite Chordophones/Folk Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    p_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    m_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Marimba.sfz", midi_dir / "marimba.mid", out / "work_marimba")
    f_raw = render_sfz("VSCO-2-CE/FluteSusNV.sfz", midi_dir / "flute.mid", out / "work_flute")

    n_bg = max(len(c_raw), len(h_raw))
    c_pad = np.pad(c_raw, ((0, n_bg - len(c_raw)), (0, 0)))
    h_pad = np.pad(h_raw, ((0, n_bg - len(h_raw)), (0, 0)))
    bg_mix = velvet_room_reverb(one_pole_lowpass(c_pad, 1450.0) * 0.48 + one_pole_lowpass(h_pad, 3100.0) * 0.72, wet=0.31, decay_s=2.3)
    body_mix = velvet_room_reverb(one_pole_lowpass(p_raw, 2200.0) * 0.84, wet=0.29, decay_s=2.2)
    motion_mix = velvet_room_reverb(one_pole_lowpass(m_raw, 2900.0) * 0.62, wet=0.33, decay_s=2.2)
    detail_mix = velvet_room_reverb(one_pole_lowpass(f_raw, 2950.0) * 0.52, wet=0.38, decay_s=2.5)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "金风竖琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "暖窗毡琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "秋叶木琴"},
        {"id": "detail", "role": "response", "layer": 2, "control": "craft", "automatic_max": 0.30, "label": "晚风长笛"},
    ]
    return finalize_bundle(
        out,
        "秋林晚钟 · 暮秋枫叶室内乐",
        "pastoral",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.026,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "autumn", "authored_by": "original_sfz_suite"},
    )


def build_river_barcarolle() -> dict:
    """Suite 10: 河畔船歌 — Gentle 6/8 river-skiff barcarolle in Eb Major / C Minor (54 BPM 6/8): rocking cello & harp + piano ripples + vibraphone + warm clarinet."""
    out = OUT_ROOT / "river_barcarolle"
    bpm, bpb = 54, 6  # compound gentle 6-beat swaying barcarolle (expressed as 6 eighth-steps at dotted-quarter feel)
    # Use 68 BPM with 6 beats/bar (each beat = flowing eighth note, ~5.3s per bar -> graceful slow 6/8 boat sway!)
    bpm, bpb = 68, 6
    voicings = {
        "Ebmaj9":  (39, 46, 51, 55, 58, 65),  # Eb2 Bb2 Eb3 G3 Bb3 F4
        "Cm9":     (36, 43, 48, 51, 55, 62),  # C2 G2 C3 Eb3 G3 D4
        "Abmaj9":  (44, 51, 56, 60, 63, 67),  # Ab2 Eb3 Ab3 C4 Eb4 G4
        "Bb9sus4": (34, 41, 46, 51, 53, 60),  # Bb1 F2 Bb2 Eb3 F3 C4
        "Gm7":     (43, 50, 55, 58, 62, 65),  # G2 D3 G3 Bb3 D4 F4
        "Fm9":     (41, 48, 53, 56, 60, 67),  # F2 C3 F3 Ab3 C4 G4
    }
    form = [
        "Ebmaj9", "Cm9", "Abmaj9", "Bb9sus4",    "Ebmaj9", "Gm7", "Fm9", "Bb9sus4",
        "Abmaj9", "Gm7", "Fm9", "Ebmaj9",        "Cm9", "Fm9", "Bb9sus4", "Ebmaj9",
        "Abmaj9", "Bb9sus4", "Gm7", "Cm9",       "Fm9", "Bb9sus4", "Ebmaj9", "Ebmaj9",
    ]
    total_beats = len(form) * bpb + 6
    cello_ev, harp_ev, piano_ev, vibe_ev, clar_ev = [], [], [], [], []

    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # 1a. Gentle rocking boat cello pedal (beats 0 & 3)
        cello_ev.append((b0 + 0.05, 5.70, bass, 34))
        if bar % 2 == 0:
            cello_ev.append((b0 + 3.05, 2.75, fifth, 26))

        # 1b. Classic 6/8 barcarolle harp sway (beats 0, 2, 3, 5 -> lilting boat rhythm)
        harp_ev.append((b0 + 0.04, 2.8, root, 37))
        harp_ev.append((b0 + 2.04, 2.2, inner, 32))
        harp_ev.append((b0 + 3.04, 2.6, high, 35))
        if bar % 2 == 0:
            harp_ev.append((b0 + 5.04, 1.8, color if color <= 67 else inner, 29))

        # 2. Riverside houses / courtyard body: Luminous felt piano swells
        if bar >= 1 and bar not in (7, 15, 23):
            piano_ev.append((b0 + 0.06, 4.2, root, 34))
            piano_ev.append((b0 + 0.12, 4.0, high, 30))
            if bar % 2 == 1:
                piano_ev.append((b0 + 3.08, 2.5, color, 28))

        # 3. Waterfront / bridge motion: Shimmering Vibraphone water sparkles
        if bar in (1, 2, 4, 5, 8, 9, 12, 13, 16, 17, 20, 21):
            vibe_ev.append((b0 + 0.06, 3.2, high + 12 if high <= 62 else high, 27))
            vibe_ev.append((b0 + 3.06, 2.8, color + 12 if color <= 64 else color, 25))

        # 4. Pier / lantern detail: Warm Clarinet evening boat song
        if bar in (3, 6, 10, 14, 18, 21):
            clar_ev.append((b0 + 0.08, 2.8, high, 32))
            clar_ev.append((b0 + 3.10, 2.2, inner, 28))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("cello", cello_ev), ("harp", harp_ev), ("piano", piano_ev), ("vibe", vibe_ev), ("clar", clar_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    c_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    h_raw = render_sfz("VCSL/Chordophones/Composite Chordophones/Folk Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    p_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    v_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Soft Mallets.sfz", midi_dir / "vibe.mid", out / "work_vibe")
    cl_raw = render_sfz("VSCO-2-CE/ClarinetSus.sfz", midi_dir / "clar.mid", out / "work_clar")

    n_bg = max(len(c_raw), len(h_raw))
    c_pad = np.pad(c_raw, ((0, n_bg - len(c_raw)), (0, 0)))
    h_pad = np.pad(h_raw, ((0, n_bg - len(h_raw)), (0, 0)))
    bg_mix = velvet_room_reverb(one_pole_lowpass(c_pad, 1450.0) * 0.46 + one_pole_lowpass(h_pad, 3200.0) * 0.74, wet=0.33, decay_s=2.4)
    body_mix = velvet_room_reverb(one_pole_lowpass(p_raw, 2250.0) * 0.84, wet=0.30, decay_s=2.3)
    motion_mix = velvet_room_reverb(one_pole_lowpass(v_raw, 3700.0) * 0.56, wet=0.38, decay_s=2.6)
    detail_mix = velvet_room_reverb(one_pole_lowpass(cl_raw, 2500.0) * 0.52, wet=0.36, decay_s=2.4)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "扁舟竖琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "水畔毡琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.38, "label": "波光柔钟"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "码头单簧管"},
    ]
    return finalize_bundle(
        out,
        "河畔船歌 · 晨雾扁舟摇篮曲",
        "modern_eco",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.026,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "river", "authored_by": "original_sfz_suite"},
    )


def build_misty_willow_brook() -> dict:
    """Suite 11: 烟柳听溪 — Morning mist & lotus-pond pastoral miniature in C Major / Lydian (58 BPM 4/4)."""
    out = OUT_ROOT / "misty_willow_brook"
    bpm, bpb = 58, 4
    voicings = {
        "Cmaj9":   (36, 43, 48, 52, 55, 62),  # C2 G2 C3 E3 G3 D4
        "Fmaj9":   (41, 48, 53, 57, 60, 64),  # F2 C3 F3 A3 C4 E4
        "Am9":     (45, 52, 57, 60, 64, 71),  # A2 E3 A3 C4 E4 B4
        "Em7":     (40, 47, 52, 55, 59, 62),  # E2 B2 E3 G3 B3 D4
        "Dm9":     (38, 45, 50, 53, 57, 64),  # D2 A2 D3 F3 A3 E4
        "G6sus4":  (43, 50, 55, 60, 62, 64),  # G2 D3 G3 C4 D4 E4
    }
    form = [
        "Cmaj9", "Fmaj9", "Am9", "Em7",        "Fmaj9", "Dm9", "G6sus4", "Cmaj9",
        "Cmaj9", "Em7", "Fmaj9", "G6sus4",     "Am9", "Dm9", "G6sus4", "Cmaj9",
        "Fmaj9", "Em7", "Dm9", "Cmaj9",        "Fmaj9", "Am9", "Dm9", "G6sus4",
        "Am9", "Fmaj9", "Dm9", "G6sus4",       "Fmaj9", "G6sus4", "Cmaj9", "Cmaj9",
    ]
    total_beats = len(form) * bpb + 6
    harp_ev, pizz_ev, flute_ev, vibe_ev = [], [], [], []

    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # 1. Background: Gentle rippling Folk Harp + sparse quiet Cello Pizzicato brook pulses
        harp_ev.append((b0 + 0.04, 2.4, root, 37))
        harp_ev.append((b0 + 1.52, 2.1, inner, 32))
        if bar % 2 == 0:
            harp_ev.append((b0 + 2.54, 2.2, high, 34))
        else:
            harp_ev.append((b0 + 3.04, 2.0, color if color <= 69 else inner, 30))

        # 2. Body (courtyard/pond enclosure): Warm Cello Pizzicato resonant bass
        if bar >= 1 and bar not in (7, 15, 31):
            pizz_ev.append((b0 + 0.04, 1.4, bass, 42))
            if bar % 2 == 0:
                pizz_ev.append((b0 + 2.06, 1.2, fifth, 35))

        # 3. Motion (waterfront/pond): Crystalline Vibraphone water-droplet shimmer
        if bar in (2, 3, 6, 7, 10, 11, 14, 17, 18, 22, 23, 26, 27, 30):
            vibe_ev.append((b0 + 1.00, 2.6, high + 12 if high <= 62 else high, 27))
            vibe_ev.append((b0 + 3.02, 2.3, color if color <= 72 else high, 24))

        # 4. Detail (willow grove & pier): Airy morning Concert Flute sighs
        if bar in (4, 8, 12, 16, 20, 24, 28):
            flute_ev.append((b0 + 0.45, 2.0, high + 12 if high <= 62 else high, 32))
            flute_ev.append((b0 + 2.55, 1.5, inner + 12 if inner <= 62 else inner, 28))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("harp", harp_ev), ("pizz", pizz_ev), ("flute", flute_ev), ("vibe", vibe_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    h_raw = render_sfz("VCSL/Chordophones/Composite Chordophones/Folk Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    pz_raw = render_sfz("VSCO-2-CE/CelloEnsPizz.sfz", midi_dir / "pizz.mid", out / "work_pizz")
    v_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Soft Mallets.sfz", midi_dir / "vibe.mid", out / "work_vibe")
    f_raw = render_sfz("VSCO-2-CE/FluteSusNV.sfz", midi_dir / "flute.mid", out / "work_flute")

    bg_mix = velvet_room_reverb(one_pole_lowpass(h_raw, 3300.0) * 0.84, wet=0.33, decay_s=2.4)
    body_mix = velvet_room_reverb(one_pole_lowpass(pz_raw, 1850.0) * 0.88, wet=0.26, decay_s=2.0)
    motion_mix = velvet_room_reverb(one_pole_lowpass(v_raw, 3800.0) * 0.56, wet=0.38, decay_s=2.6)
    detail_mix = velvet_room_reverb(one_pole_lowpass(f_raw, 3000.0) * 0.52, wet=0.38, decay_s=2.5)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "烟柳竖琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "莲池拨弦"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "溪滴柔钟"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "晨雾清笛"},
    ]
    return finalize_bundle(
        out,
        "烟柳听溪 · 晨雾莲池竖琴曲",
        "pastoral",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.026,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "pond_mist", "authored_by": "original_sfz_suite"},
    )


def build_festive_lantern_waltz() -> dict:
    """Suite 12: 灯市圆舞 — Warm lantern-festival 3/4 twilight waltz in G Major (84 BPM 3/4)."""
    out = OUT_ROOT / "festive_lantern_waltz"
    bpm, bpb = 84, 3
    voicings = {
        "Gmaj7":   (43, 50, 55, 59, 62, 66),  # G2 D3 G3 B3 D4 F#4
        "Em9":     (40, 47, 52, 55, 59, 66),  # E2 B2 E3 G3 B3 F#4
        "Cmaj9":   (36, 43, 48, 52, 55, 62),  # C2 G2 C3 E3 G3 D4
        "D9sus4":  (38, 45, 50, 55, 57, 64),  # D2 A2 D3 G3 A3 E4
        "Am9":     (45, 52, 57, 60, 64, 71),  # A2 E3 A3 C4 E4 B4
        "Bm7":     (35, 42, 47, 50, 54, 57),  # B1 F#2 B2 D3 F#3 A3
    }
    form = [
        "Gmaj7", "Em9", "Cmaj9", "D9sus4",      "Gmaj7", "Bm7", "Am9", "D9sus4",
        "Gmaj7", "Cmaj9", "Am9", "D9sus4",      "Em9", "Am9", "D9sus4", "Gmaj7",
        "Cmaj9", "Gmaj7", "Am9", "Bm7",         "Cmaj9", "D9sus4", "Em9", "D9sus4",
        "Gmaj7", "Em9", "Cmaj9", "Am9",         "Cmaj9", "D9sus4", "Gmaj7", "Gmaj7",
    ]
    total_beats = len(form) * bpb + 6
    piano_ev, harp_ev, marimba_ev, clar_ev = [], [], [], []

    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # 1. Background: Lilting warm 3/4 Salamander Piano lantern waltz
        piano_ev.append((b0 + 0.03, 2.5, bass, 38))
        piano_ev.append((b0 + 1.04, 1.4, root, 33))
        piano_ev.append((b0 + 2.04, 1.2, inner, 31))
        if bar % 2 == 0:
            piano_ev.append((b0 + 1.06, 1.8, high, 32))

        # 2. Body (enclosed festive square): Glowing Folk Harp arpeggio sweeps
        if bar >= 1 and bar not in (15, 31):
            harp_ev.append((b0 + 0.05, 2.4, root, 38))
            harp_ev.append((b0 + 1.05, 1.9, high, 34))
            if bar % 2 == 1:
                harp_ev.append((b0 + 2.05, 1.6, color if color <= 69 else inner, 30))

        # 3. Motion (lantern river/alleys): Warm wooden Marimba festive sparkle
        if bar in (2, 3, 6, 7, 10, 11, 14, 17, 18, 21, 22, 25, 26, 29, 30):
            marimba_ev.append((b0 + 0.04, 0.9, high, 36))
            marimba_ev.append((b0 + 1.04, 0.8, inner, 31))
            marimba_ev.append((b0 + 2.04, 0.9, color if color <= 68 else high, 33))

        # 4. Detail (civic lanterns & stages): Singing warm Clarinet waltz melody
        if bar in (4, 5, 12, 13, 20, 21, 28, 29):
            clar_ev.append((b0 + 0.06, 2.2, high, 34))
            clar_ev.append((b0 + 2.08, 1.2, inner, 30))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("piano", piano_ev), ("harp", harp_ev), ("marimba", marimba_ev), ("clar", clar_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    p_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    h_raw = render_sfz("VCSL/Chordophones/Composite Chordophones/Folk Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    m_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Marimba.sfz", midi_dir / "marimba.mid", out / "work_marimba")
    cl_raw = render_sfz("VSCO-2-CE/ClarinetSus.sfz", midi_dir / "clar.mid", out / "work_clar")

    bg_mix = velvet_room_reverb(one_pole_lowpass(p_raw, 2550.0) * 0.86, wet=0.29, decay_s=2.2)
    body_mix = velvet_room_reverb(one_pole_lowpass(h_raw, 3350.0) * 0.82, wet=0.32, decay_s=2.3)
    motion_mix = velvet_room_reverb(one_pole_lowpass(m_raw, 3100.0) * 0.62, wet=0.28, decay_s=1.9)
    detail_mix = velvet_room_reverb(one_pole_lowpass(cl_raw, 2600.0) * 0.54, wet=0.35, decay_s=2.3)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "灯市毡琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "夜街竖琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "木琴欢影"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "雅集单簧管"},
    ]
    return finalize_bundle(
        out,
        "灯市圆舞 · 放灯雅集三拍曲",
        "renaissance",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.027,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "festival_lanterns", "authored_by": "original_sfz_suite"},
    )


def build_brass_atelier_clockwork() -> dict:
    """Suite 13: 铜钟工坊 — Gentle daytime clockwork chamber pizzicato & marimba in A Major/Mixolydian (66 BPM 4/4)."""
    out = OUT_ROOT / "brass_atelier_clockwork"
    bpm, bpb = 66, 4
    voicings = {
        "Amaj9":   (45, 52, 57, 61, 64, 68),  # A2 E3 A3 C#4 E4 G#4
        "Gmaj9":   (43, 50, 55, 59, 62, 66),  # G2 D3 G3 B3 D4 F#4
        "Dmaj9":   (38, 45, 50, 54, 57, 64),  # D2 A2 D3 F#3 A3 E4
        "F#m9":    (42, 49, 54, 57, 61, 68),  # F#2 C#3 F#3 A3 C#4 G#4
        "Bm9":     (47, 54, 59, 62, 66, 69),  # B2 F#3 B3 D4 F#4 A4
        "E9sus4":  (40, 47, 52, 57, 59, 66),  # E2 B2 E3 A3 B3 F#4
    }
    form = [
        "Amaj9", "Dmaj9", "Gmaj9", "Dmaj9",      "Amaj9", "F#m9", "Bm9", "E9sus4",
        "Dmaj9", "Amaj9", "Bm9", "E9sus4",       "F#m9", "Dmaj9", "E9sus4", "Amaj9",
        "Gmaj9", "Dmaj9", "Amaj9", "F#m9",       "Bm9", "Dmaj9", "E9sus4", "E9sus4",
        "Amaj9", "Dmaj9", "F#m9", "Bm9",         "Dmaj9", "E9sus4", "Amaj9", "Amaj9",
    ]
    total_beats = len(form) * bpb + 6
    pizz_ev, viola_ev, marimba_ev, clar_ev, glock_ev = [], [], [], [], []

    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # 1. Background: Clockwork chamber cello pizzicato steady gentle pulse
        pizz_ev.append((b0 + 0.02, 0.85, bass, 42))
        pizz_ev.append((b0 + 1.02, 0.75, fifth, 34))
        pizz_ev.append((b0 + 2.02, 0.85, root, 38))
        pizz_ev.append((b0 + 3.02, 0.75, fifth, 32))

        # 2. Body (enclosed atelier courtyard): Warm sustained Viola ensemble harmony
        if bar >= 1 and bar not in (15, 31):
            viola_ev.append((b0 + 0.08, 3.6, root, 32))
            viola_ev.append((b0 + 0.14, 3.5, inner, 30))

        # 3. Motion (waterwheel/canal/avenue): Soft wooden Marimba clockwork turn
        if bar % 2 == 0 or bar in (7, 11, 19, 23, 27, 29):
            marimba_ev.append((b0 + 0.04, 0.8, inner, 34))
            marimba_ev.append((b0 + 1.04, 0.8, high, 31))
            marimba_ev.append((b0 + 2.04, 0.8, color if color <= 70 else high, 33))
            marimba_ev.append((b0 + 3.04, 0.8, high, 29))

        # 4. Detail (artisan workshop & clocktower): Clarinet + delicate Glockenspiel chimes
        if bar in (3, 7, 11, 15, 19, 23, 27, 30):
            clar_ev.append((b0 + 0.15, 2.3, high, 33))
            clar_ev.append((b0 + 2.55, 1.3, inner, 29))
        if bar in (4, 8, 12, 16, 20, 24, 28):
            glock_ev.append((b0 + 0.05, 1.8, high + 12 if high <= 68 else high, 24))
            glock_ev.append((b0 + 2.05, 1.8, color + 12 if color <= 67 else color, 20))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("pizz", pizz_ev), ("viola", viola_ev), ("marimba", marimba_ev), ("clar", clar_ev), ("glock", glock_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    pz_raw = render_sfz("VSCO-2-CE/CelloEnsPizz.sfz", midi_dir / "pizz.mid", out / "work_pizz")
    va_raw = render_sfz("VSCO-2-CE/ViolaEnsSusVib-Quiet.sfz", midi_dir / "viola.mid", out / "work_viola")
    ma_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Marimba.sfz", midi_dir / "marimba.mid", out / "work_marimba")
    cl_raw = render_sfz("VSCO-2-CE/ClarinetSus.sfz", midi_dir / "clar.mid", out / "work_clar")
    gl_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Glockenspiel.sfz", midi_dir / "glock.mid", out / "work_glock")

    bg_mix = velvet_room_reverb(one_pole_lowpass(pz_raw, 1950.0) * 0.90, wet=0.26, decay_s=1.9)
    body_mix = velvet_room_reverb(one_pole_lowpass(va_raw, 2250.0) * 0.78, wet=0.32, decay_s=2.3)
    motion_mix = velvet_room_reverb(one_pole_lowpass(ma_raw, 2950.0) * 0.66, wet=0.26, decay_s=1.8)
    n_det = max(len(cl_raw), len(gl_raw))
    det = np.zeros((n_det, 2), dtype=np.float32)
    det[: len(cl_raw)] += one_pole_lowpass(cl_raw, 2500.0) * 0.56
    det[: len(gl_raw)] += one_pole_lowpass(gl_raw, 4200.0) * 0.28
    detail_mix = velvet_room_reverb(det, wet=0.35, decay_s=2.4)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "齿轮拨弦"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "工坊暖弦"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "木琴韵律"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "铜钟木管"},
    ]
    return finalize_bundle(
        out,
        "铜钟工坊 · 齿轮拨弦小品",
        "clockwork",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.027,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "clockwork_day", "authored_by": "original_sfz_suite"},
    )


def build_amber_eaves_dusk() -> dict:
    """Suite 14: 暮檐金晖 — Golden-hour dusk cello, viola & solo violin serenade in G Major (56 BPM 4/4)."""
    out = OUT_ROOT / "amber_eaves_dusk"
    bpm, bpb = 56, 4
    voicings = {
        "Gmaj9":   (43, 50, 55, 59, 62, 66),  # G2 D3 G3 B3 D4 F#4
        "Em9":     (40, 47, 52, 55, 59, 66),  # E2 B2 E3 G3 B3 F#4
        "Cmaj9":   (36, 43, 48, 52, 55, 62),  # C2 G2 C3 E3 G3 D4
        "Am9":     (45, 52, 57, 60, 64, 71),  # A2 E3 A3 C4 E4 B4
        "D6/9":    (38, 45, 50, 54, 57, 64),  # D2 A2 D3 F#3 A3 E4
        "Bm7":     (47, 54, 59, 62, 66, 69),  # B2 F#3 B3 D4 F#4 A4
    }
    form = [
        "Gmaj9", "Em9", "Cmaj9", "D6/9",        "Gmaj9", "Bm7", "Cmaj9", "D6/9",
        "Em9", "Cmaj9", "Gmaj9", "D6/9",        "Am9", "D6/9", "Gmaj9", "Gmaj9",
        "Cmaj9", "Gmaj9", "Em9", "Bm7",         "Cmaj9", "Am9", "D6/9", "D6/9",
        "Gmaj9", "Em9", "Cmaj9", "Am9",         "Cmaj9", "D6/9", "Gmaj9", "Gmaj9",
    ]
    total_beats = len(form) * bpb + 6
    cello_ev, viola_ev, harp_ev, violin_ev, piano_ev = [], [], [], [], []

    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # 1. Background: Velvety dusk Cello & Viola warm sunset bed
        cello_ev.append((b0 + 0.04, 3.8, bass, 34))
        if bar % 2 == 0:
            viola_ev.append((b0 + 0.12, 3.6, root, 28))
            viola_ev.append((b0 + 0.18, 3.5, inner, 26))
        else:
            viola_ev.append((b0 + 0.12, 3.6, fifth + 12 if fifth < 48 else fifth, 26))

        # 2. Body (golden-hour courtyards & eaves): Folk Harp warm sunset ripples
        if bar >= 1 and bar not in (15, 31):
            harp_ev.append((b0 + 0.05, 2.8, root, 36))
            harp_ev.append((b0 + 1.05, 2.4, inner, 33))
            harp_ev.append((b0 + 2.05, 2.2, high, 31))
            if bar % 2 == 1:
                harp_ev.append((b0 + 3.05, 1.8, color if color <= 70 else inner, 27))

        # 3. Motion (bridge & waterfront dusk reflection): Lyrical Solo Violin singing line
        if bar in (2, 3, 6, 7, 10, 11, 14, 18, 19, 22, 23, 26, 27, 30):
            violin_ev.append((b0 + 0.18, 2.3, high + 12 if high <= 62 else high, 32))
            violin_ev.append((b0 + 2.60, 1.3, color if color <= 71 else inner + 12, 28))

        # 4. Detail (plazas & sunset belltowers): Tender upper-register Felt Piano twilight drops
        if bar in (4, 8, 12, 16, 20, 24, 28):
            piano_ev.append((b0 + 0.55, 2.6, high + 12 if high <= 66 else high, 30))
            piano_ev.append((b0 + 2.45, 2.2, inner + 12 if inner <= 64 else inner, 26))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("cello", cello_ev), ("viola", viola_ev), ("harp", harp_ev), ("violin", violin_ev), ("piano", piano_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    ce_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    va_raw = render_sfz("VSCO-2-CE/ViolaEnsSusVib-Quiet.sfz", midi_dir / "viola.mid", out / "work_viola")
    ha_raw = render_sfz("VCSL/Chordophones/Composite Chordophones/Folk Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    vn_raw = render_sfz("VSCO-2-CE/SViolinVib-Quiet.sfz", midi_dir / "violin.mid", out / "work_violin")
    pi_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")

    n_bg = max(len(ce_raw), len(va_raw))
    bg = np.zeros((n_bg, 2), dtype=np.float32)
    bg[: len(ce_raw)] += one_pole_lowpass(ce_raw, 1650.0) * 0.72
    bg[: len(va_raw)] += one_pole_lowpass(va_raw, 2100.0) * 0.56
    bg_mix = velvet_room_reverb(bg, wet=0.34, decay_s=2.5)
    body_mix = velvet_room_reverb(one_pole_lowpass(ha_raw, 3200.0) * 0.80, wet=0.33, decay_s=2.4)
    motion_mix = velvet_room_reverb(one_pole_lowpass(vn_raw, 2850.0) * 0.54, wet=0.38, decay_s=2.6)
    detail_mix = velvet_room_reverb(one_pole_lowpass(pi_raw, 2400.0) * 0.74, wet=0.34, decay_s=2.5)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "暮色弦底"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "金晖竖琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "独奏小提琴"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "夕照毡琴"},
    ]
    return finalize_bundle(
        out,
        "暮檐金晖 · 黄昏大提琴小夜曲",
        "renaissance",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.026,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "golden_dusk", "authored_by": "original_sfz_suite"},
    )


def build_steam_harbor_nocturne() -> dict:
    """Suite 15: 星港钟楼 — Ethereal bowed vibraphone & felt piano 6/8 clockwork nocturne in D Minor / F Major (52 BPM 6/8)."""
    out = OUT_ROOT / "steam_harbor_nocturne"
    bpm, bpb = 78, 6  # dotted-quarter ~52 BPM feel in 6/8
    voicings = {
        "Dm9":     (38, 45, 50, 53, 57, 64),  # D2 A2 D3 F3 A3 E4
        "Bbmaj9":  (34, 41, 46, 50, 53, 60),  # Bb1 F2 Bb2 D3 F3 C4
        "Fmaj9":   (41, 48, 53, 57, 60, 67),  # F2 C3 F3 A3 C4 G4
        "C6/9":    (36, 43, 48, 52, 57, 62),  # C2 G2 C3 E3 A3 D4
        "Gm9":     (43, 50, 55, 58, 62, 69),  # G2 D3 G3 Bb3 D4 A4
        "Asus4":   (45, 52, 57, 62, 64, 67),  # A2 E3 A3 D4 E4 G4
    }
    form = [
        "Dm9", "Bbmaj9", "Fmaj9", "C6/9",       "Dm9", "Gm9", "Asus4", "Dm9",
        "Bbmaj9", "Fmaj9", "Gm9", "C6/9",       "Fmaj9", "Gm9", "Asus4", "Dm9",
        "Fmaj9", "C6/9", "Dm9", "Bbmaj9",       "Gm9", "Fmaj9", "C6/9", "Asus4",
        "Dm9", "Bbmaj9", "Gm9", "C6/9",         "Bbmaj9", "Asus4", "Dm9", "Dm9",
    ]
    total_beats = len(form) * bpb + 6
    bowed_ev, cello_ev, piano_ev, vibe_ev, clar_ev = [], [], [], [], []

    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # 1. Background: Dreamy Bowed Vibraphone mist + deep Cello warmth
        cello_ev.append((b0 + 0.05, 5.6, bass, 32))
        if bar % 2 == 0:
            bowed_ev.append((b0 + 0.10, 5.4, high, 30))
            bowed_ev.append((b0 + 0.18, 5.2, color if color <= 70 else inner + 12, 26))
        else:
            bowed_ev.append((b0 + 0.10, 5.4, inner + 12 if inner < 56 else inner, 28))

        # 2. Body (lamp-lit clockwork quarter): Rocking 6/8 Felt Piano lullaby
        if bar >= 1 and bar not in (15, 31):
            piano_ev.append((b0 + 0.04, 3.2, root, 34))
            piano_ev.append((b0 + 3.04, 2.6, inner, 31))
            if bar % 2 == 1:
                piano_ev.append((b0 + 4.54, 1.5, high, 27))

        # 3. Motion (canal & bridge shimmer): Soft-mallet Vibraphone starlight bells
        if bar in (2, 3, 6, 7, 10, 11, 14, 17, 18, 21, 22, 25, 26, 29, 30):
            vibe_ev.append((b0 + 0.06, 2.8, high + 12 if high <= 62 else high, 30))
            vibe_ev.append((b0 + 3.06, 2.6, color if color <= 70 else inner + 12, 26))

        # 4. Detail (clocktower & harbor beacon): Warm midnight Clarinet melody
        if bar in (4, 8, 12, 16, 20, 24, 28):
            clar_ev.append((b0 + 0.20, 3.8, high, 31))
            clar_ev.append((b0 + 4.10, 1.8, inner, 27))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("bowed", bowed_ev), ("cello", cello_ev), ("piano", piano_ev), ("vibe", vibe_ev), ("clar", clar_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    bw_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Bowed.sfz", midi_dir / "bowed.mid", out / "work_bowed")
    ce_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    pi_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    vb_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Soft Mallets.sfz", midi_dir / "vibe.mid", out / "work_vibe")
    cl_raw = render_sfz("VSCO-2-CE/ClarinetSus.sfz", midi_dir / "clar.mid", out / "work_clar")

    n_bg = max(len(bw_raw), len(ce_raw))
    bg = np.zeros((n_bg, 2), dtype=np.float32)
    bg[: len(ce_raw)] += one_pole_lowpass(ce_raw, 1550.0) * 0.72
    bg[: len(bw_raw)] += one_pole_lowpass(bw_raw, 2850.0) * 0.44
    bg_mix = velvet_room_reverb(bg, wet=0.38, decay_s=2.8)
    body_mix = velvet_room_reverb(one_pole_lowpass(pi_raw, 2300.0) * 0.80, wet=0.32, decay_s=2.4)
    motion_mix = velvet_room_reverb(one_pole_lowpass(vb_raw, 3400.0) * 0.56, wet=0.38, decay_s=2.7)
    detail_mix = velvet_room_reverb(one_pole_lowpass(cl_raw, 2450.0) * 0.54, wet=0.36, decay_s=2.5)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "弓弦钟雾"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "夜港毡琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "星辉柔钟"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "港湾单簧管"},
    ]
    return finalize_bundle(
        out,
        "星港钟楼 · 蒸汽暮夜摇篮曲",
        "clockwork",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.025,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "clockwork_night", "authored_by": "original_sfz_suite"},
    )


def build_solstice_garden_aria() -> dict:
    """Suite 16: 夏至花苑 — Luminous C Lydian garden chamber quartet (Concert Harp + Viola + Solo Violin + Flute, 62 BPM 4/4)."""
    out = OUT_ROOT / "solstice_garden_aria"
    bpm, bpb = 62, 4
    voicings = {
        "Cmaj9#11": (36, 43, 48, 52, 59, 66),  # C2 G2 C3 E3 B3 F#4
        "D/C":      (36, 45, 50, 54, 57, 62),  # C2 A2 D3 F#3 A3 D4
        "Em9":      (40, 47, 52, 55, 59, 66),  # E2 B2 E3 G3 B3 F#4
        "Gmaj9":    (43, 50, 55, 59, 62, 66),  # G2 D3 G3 B3 D4 F#4
        "Am9":      (45, 52, 57, 60, 64, 71),  # A2 E3 A3 C4 E4 B4
        "Bm7":      (47, 54, 59, 62, 66, 69),  # B2 F#3 B3 D4 F#4 A4
    }
    form = [
        "Cmaj9#11", "D/C", "Gmaj9", "Em9",      "Cmaj9#11", "Am9", "Bm7", "Gmaj9",
        "Cmaj9#11", "Gmaj9", "D/C", "Em9",      "Am9", "D/C", "Cmaj9#11", "Cmaj9#11",
        "Gmaj9", "D/C", "Em9", "Bm7",           "Cmaj9#11", "Am9", "D/C", "Gmaj9",
        "Cmaj9#11", "D/C", "Em9", "Am9",        "D/C", "Gmaj9", "Cmaj9#11", "Cmaj9#11",
    ]
    total_beats = len(form) * bpb + 6
    harp_ev, viola_ev, violin_ev, marimba_ev, flute_ev = [], [], [], [], []

    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # 1. Background: Concert Harp airy sunlit C Lydian open chords
        harp_ev.append((b0 + 0.03, 3.2, bass + 12 if bass < 40 else bass, 38))
        harp_ev.append((b0 + 0.55, 2.8, root, 35))
        harp_ev.append((b0 + 1.55, 2.4, inner, 33))
        harp_ev.append((b0 + 2.55, 2.2, high, 31))
        if bar % 2 == 0:
            harp_ev.append((b0 + 3.25, 1.5, color if color <= 70 else high, 28))

        # 2. Body (green courtyards & pergolas): Warm breathing Viola Ensemble
        if bar >= 1 and bar not in (15, 31):
            viola_ev.append((b0 + 0.10, 3.6, root, 30))
            viola_ev.append((b0 + 0.16, 3.5, inner, 28))

        # 3. Motion (garden paths & flowing water): Solo Violin & sunlit Marimba breezes
        if bar in (2, 3, 6, 7, 10, 11, 14, 18, 19, 22, 23, 26, 27, 30):
            violin_ev.append((b0 + 0.12, 2.2, high + 12 if high <= 62 else high, 31))
            violin_ev.append((b0 + 2.45, 1.4, color if color <= 70 else high, 27))
        if bar % 2 == 1 and bar < 30:
            marimba_ev.append((b0 + 1.04, 0.8, inner + 12 if inner <= 58 else inner, 28))
            marimba_ev.append((b0 + 3.04, 0.8, high, 26))

        # 4. Detail (conservatory & sunlit plazas): Expressive Concert Flute summer birdsong
        if bar in (4, 8, 12, 16, 20, 24, 28):
            flute_ev.append((b0 + 0.35, 2.1, high + 12 if high <= 64 else high, 33))
            flute_ev.append((b0 + 2.55, 1.4, inner + 12 if inner <= 62 else inner, 29))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("harp", harp_ev), ("viola", viola_ev), ("violin", violin_ev), ("marimba", marimba_ev), ("flute", flute_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    ha_raw = render_sfz("VSCO-2-CE/Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    va_raw = render_sfz("VSCO-2-CE/ViolaEnsSusVib-Quiet.sfz", midi_dir / "viola.mid", out / "work_viola")
    vn_raw = render_sfz("VSCO-2-CE/SViolinVib-Quiet.sfz", midi_dir / "violin.mid", out / "work_violin")
    ma_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Marimba.sfz", midi_dir / "marimba.mid", out / "work_marimba")
    fl_raw = render_sfz("VSCO-2-CE/FluteExpVib.sfz", midi_dir / "flute.mid", out / "work_flute")

    bg_mix = velvet_room_reverb(one_pole_lowpass(ha_raw, 3450.0) * 0.86, wet=0.31, decay_s=2.3)
    body_mix = velvet_room_reverb(one_pole_lowpass(va_raw, 2200.0) * 0.78, wet=0.33, decay_s=2.4)
    n_mo = max(len(vn_raw), len(ma_raw))
    mo = np.zeros((n_mo, 2), dtype=np.float32)
    mo[: len(vn_raw)] += one_pole_lowpass(vn_raw, 2950.0) * 0.50
    mo[: len(ma_raw)] += one_pole_lowpass(ma_raw, 3000.0) * 0.42
    motion_mix = velvet_room_reverb(mo, wet=0.34, decay_s=2.4)
    detail_mix = velvet_room_reverb(one_pole_lowpass(fl_raw, 3150.0) * 0.52, wet=0.36, decay_s=2.4)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "花苑竖琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "晴荫中提琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "花径弦影"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "夏至清笛"},
    ]
    return finalize_bundle(
        out,
        "夏至花苑 · 晴昼四重奏",
        "modern_eco",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.026,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "solstice_garden", "authored_by": "original_sfz_suite"},
    )


def build_hearthside_bakery() -> dict:
    """Suite 17: 《暖炉面包房 · 午后拨弦小圆舞曲》 — Cozy G Major 3/4 afternoon waltz (62 BPM)."""
    out = OUT_ROOT / "hearthside_bakery"
    bpm, bpb = 62, 3
    voicings = {
        "Gmaj9":  [43, 50, 55, 59, 62, 66],
        "Em9":    [40, 47, 52, 55, 59, 66],
        "Cmaj9":  [36, 43, 48, 52, 55, 62],
        "D6/9":   [38, 45, 50, 54, 57, 64],
        "Am9":    [45, 52, 55, 60, 64, 67],
        "Bm7":    [47, 54, 57, 62, 66, 69],
    }
    form = [
        "Gmaj9", "Gmaj9", "Em9", "Cmaj9",       "Am9", "D6/9", "Gmaj9", "D6/9",
        "Gmaj9", "Bm7", "Cmaj9", "D6/9",        "Em9", "Am9", "D6/9", "Gmaj9",
        "Cmaj9", "D6/9", "Bm7", "Em9",          "Am9", "D6/9", "Gmaj9", "Gmaj9",
        "Cmaj9", "Gmaj9", "Am9", "D6/9",        "Em9", "Cmaj9", "D6/9", "Gmaj9",
    ]
    total_beats = len(form) * bpb + 6
    pizz_ev, harp_ev, piano_ev, clar_ev, vibe_ev, vpizz_ev = [], [], [], [], [], []
    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # Background: gentle cello pizzicato waltz root + warm folk harp lilt
        pizz_ev.append((b0 + 0.02, 0.9, bass, 44))
        harp_ev.append((b0 + 0.04, 2.2, root, 36))
        harp_ev.append((b0 + 1.03, 1.6, inner, 33))
        harp_ev.append((b0 + 2.04, 1.3, high, 30))
        # Body: warm felt piano hearth chords
        if bar >= 1 and bar not in (15, 31):
            piano_ev.append((b0 + 0.08, 2.5, root, 31))
            piano_ev.append((b0 + 1.06, 1.8, inner, 28))
            if bar % 2 == 0:
                piano_ev.append((b0 + 2.08, 1.2, color, 26))
        # Motion: warm lyrical afternoon clarinet phrase
        if bar in (2, 3, 6, 7, 10, 11, 14, 18, 19, 22, 26, 27, 30):
            clar_ev.append((b0 + 0.14, 1.75, high, 34))
            clar_ev.append((b0 + 2.02, 0.95, color if bar % 2 == 0 else inner + 12, 30))
        # Detail: soft vibraphone & violin pizzicato bread-oven sparkles
        if bar % 2 == 1 and bar < 31:
            vibe_ev.append((b0 + 1.02, 1.7, color, 27))
            if bar % 4 == 3:
                vpizz_ev.append((b0 + 2.04, 0.7, high + 12 if high <= 66 else high, 30))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("pizz", pizz_ev), ("harp", harp_ev), ("piano", piano_ev), ("clar", clar_ev), ("vibe", vibe_ev), ("vpizz", vpizz_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    pz_raw = render_sfz("VSCO-2-CE/CelloEnsPizz.sfz", midi_dir / "pizz.mid", out / "work_pizz")
    ha_raw = render_sfz("VCSL/Chordophones/Composite Chordophones/Folk Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    pn_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    cl_raw = render_sfz("VSCO-2-CE/ClarinetSus.sfz", midi_dir / "clar.mid", out / "work_clar")
    vb_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Soft Mallets.sfz", midi_dir / "vibe.mid", out / "work_vibe")
    vp_raw = render_sfz("VSCO-2-CE/SViolinPizz.sfz", midi_dir / "vpizz.mid", out / "work_vpizz")

    n_bg = max(len(pz_raw), len(ha_raw))
    bg = np.zeros((n_bg, 2), dtype=np.float32)
    bg[: len(pz_raw)] += one_pole_lowpass(pz_raw, 1900.0) * 0.56
    bg[: len(ha_raw)] += one_pole_lowpass(ha_raw, 3100.0) * 0.68
    bg_mix = velvet_room_reverb(bg, wet=0.28, decay_s=2.1)
    body_mix = velvet_room_reverb(one_pole_lowpass(pn_raw, 1550.0) * 0.80, wet=0.31, decay_s=2.2)
    motion_mix = velvet_room_reverb(one_pole_lowpass(cl_raw, 2350.0) * 0.64, wet=0.33, decay_s=2.3)
    n_dt = max(len(vb_raw), len(vp_raw))
    dt = np.zeros((n_dt, 2), dtype=np.float32)
    dt[: len(vb_raw)] += one_pole_lowpass(vb_raw, 2600.0) * 0.56
    dt[: len(vp_raw)] += one_pole_lowpass(vp_raw, 3100.0) * 0.36
    detail_mix = velvet_room_reverb(dt, wet=0.35, decay_s=2.4)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "烘焙拨弦"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "暖炉毡琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "巷口单簧管"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "炉火柔铃"},
    ]
    return finalize_bundle(
        out,
        "暖炉面包房 · 午后拨弦小圆舞曲",
        "pastoral",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.026,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "hearthside_bakery", "authored_by": "original_sfz_suite"},
    )


def build_moonlit_pavilion() -> dict:
    """Suite 18: 《月影水榭 · 五声空灵夜曲》 — Serene D Pentatonic / Dorian waterside nocturne (52 BPM, 4/4)."""
    out = OUT_ROOT / "moonlit_pavilion"
    bpm, bpb = 52, 4
    voicings = {
        "D5sus2": [38, 45, 50, 52, 57, 62],
        "Bm7":    [35, 42, 47, 50, 57, 62],
        "Gadd9":  [43, 50, 55, 57, 62, 64],
        "A5sus4": [45, 50, 52, 57, 62, 64],
        "Em7":    [40, 47, 50, 55, 59, 64],
    }
    form = [
        "D5sus2", "D5sus2", "Bm7", "Gadd9",     "A5sus4", "D5sus2", "Em7", "A5sus4",
        "D5sus2", "Gadd9", "Bm7", "A5sus4",     "Gadd9", "Em7", "A5sus4", "D5sus2",
        "Bm7", "Gadd9", "D5sus2", "A5sus4",     "Em7", "Bm7", "Gadd9", "A5sus4",
        "D5sus2", "Gadd9", "Em7", "A5sus4",     "Bm7", "Gadd9", "A5sus4", "D5sus2",
    ]
    total_beats = len(form) * bpb + 6
    harp_ev, cello_ev, viola_ev, flute_ev, bowed_ev, glock_ev = [], [], [], [], [], []
    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # Background: flowing pentatonic Concert Harp water-ripples
        harp_ev.append((b0 + 0.04, 3.6, root, 36))
        harp_ev.append((b0 + 1.02, 2.8, inner, 33))
        harp_ev.append((b0 + 2.04, 2.6, high, 31))
        if bar % 2 == 0:
            harp_ev.append((b0 + 3.06, 2.0, color, 28))
        # Body: silk-soft open-fifth Cello + Viola cushion
        if bar >= 1 and bar not in (15, 31):
            cello_ev.append((b0 + 0.12, 3.7, bass if bass >= 38 else bass + 12, 30))
            viola_ev.append((b0 + 0.22, 3.5, fifth if fifth >= 48 else fifth + 12, 27))
        # Motion: sparse breathy nocturnal Concert Flute pentatonic arcs
        if bar in (2, 5, 8, 11, 14, 18, 21, 24, 27, 30):
            flute_ev.append((b0 + 0.40, 2.2, high + 12 if high <= 62 else high, 31))
            flute_ev.append((b0 + 2.85, 1.15, color + 12 if color <= 64 else color, 27))
        # Detail: bowed vibraphone shimmer & delicate glockenspiel moonlight drops
        if bar % 4 == 1:
            bowed_ev.append((b0 + 0.18, 3.4, high, 27))
        if bar % 4 == 3 and bar < 31:
            glock_ev.append((b0 + 2.50, 1.4, color + 12, 24))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("harp", harp_ev), ("cello", cello_ev), ("viola", viola_ev), ("flute", flute_ev), ("bowed", bowed_ev), ("glock", glock_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    ha_raw = render_sfz("VSCO-2-CE/Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    ce_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    va_raw = render_sfz("VSCO-2-CE/ViolaEnsSusVib-Quiet.sfz", midi_dir / "viola.mid", out / "work_viola")
    fl_raw = render_sfz("VSCO-2-CE/FluteSusNV.sfz", midi_dir / "flute.mid", out / "work_flute")
    bv_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Bowed.sfz", midi_dir / "bowed.mid", out / "work_bowed")
    gl_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Glockenspiel.sfz", midi_dir / "glock.mid", out / "work_glock")

    bg_mix = velvet_room_reverb(one_pole_lowpass(ha_raw, 3150.0) * 0.86, wet=0.35, decay_s=2.6)
    n_bo = max(len(ce_raw), len(va_raw))
    bo = np.zeros((n_bo, 2), dtype=np.float32)
    bo[: len(ce_raw)] += one_pole_lowpass(ce_raw, 1750.0) * 0.56
    bo[: len(va_raw)] += one_pole_lowpass(va_raw, 2100.0) * 0.44
    body_mix = velvet_room_reverb(bo, wet=0.36, decay_s=2.7)
    motion_mix = velvet_room_reverb(one_pole_lowpass(fl_raw, 2850.0) * 0.56, wet=0.39, decay_s=2.8)
    n_dt = max(len(bv_raw), len(gl_raw))
    dt = np.zeros((n_dt, 2), dtype=np.float32)
    dt[: len(bv_raw)] += one_pole_lowpass(bv_raw, 2400.0) * 0.48
    dt[: len(gl_raw)] += one_pole_lowpass(gl_raw, 3000.0) * 0.30
    detail_mix = velvet_room_reverb(dt, wet=0.40, decay_s=2.9)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "水榭竖琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.44, "label": "廊桥轻弦"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "月下清笛"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.28, "label": "波光幽磬"},
    ]
    return finalize_bundle(
        out,
        "月影水榭 · 五声空灵夜曲",
        "renaissance",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.024,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "moonlit_pavilion", "authored_by": "original_sfz_suite"},
    )


def build_wind_chime_courtyard() -> dict:
    """Suite 19: 《风铃小院 · 晴空马林巴拨奏》 — Sunlit A Major / F#m9 courtyard ripple (66 BPM, 4/4)."""
    out = OUT_ROOT / "wind_chime_courtyard"
    bpm, bpb = 66, 4
    voicings = {
        "Amaj9":  [45, 52, 57, 61, 64, 68],
        "F#m9":   [42, 49, 54, 57, 61, 68],
        "Dmaj9":  [38, 45, 50, 54, 57, 64],
        "E6/9":   [40, 47, 52, 56, 61, 66],
        "Bm9":    [47, 54, 57, 61, 64, 66],
        "C#m7":   [49, 56, 59, 64, 68, 71],
    }
    form = [
        "Amaj9", "Amaj9", "Dmaj9", "E6/9",      "F#m9", "Dmaj9", "Bm9", "E6/9",
        "Amaj9", "C#m7", "Dmaj9", "E6/9",       "F#m9", "Bm9", "E6/9", "Amaj9",
        "Dmaj9", "E6/9", "C#m7", "F#m9",        "Bm9", "E6/9", "Amaj9", "Amaj9",
        "Dmaj9", "Amaj9", "Bm9", "E6/9",        "F#m9", "Dmaj9", "E6/9", "Amaj9",
    ]
    total_beats = len(form) * bpb + 6
    marimba_ev, harp_ev, vpz_ev, cpz_ev, vn_ev, vibe_ev = [], [], [], [], [], []
    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # Background: sunlit wooden marimba & folk harp interlocking pulse
        marimba_ev.append((b0 + 0.02, 1.1, root, 36))
        marimba_ev.append((b0 + 1.03, 1.0, inner, 33))
        marimba_ev.append((b0 + 2.04, 1.0, high, 31))
        marimba_ev.append((b0 + 3.03, 0.9, inner, 29))
        harp_ev.append((b0 + 0.06, 2.8, bass + 12 if bass < 42 else bass, 34))
        harp_ev.append((b0 + 2.08, 2.0, color if color <= 70 else high, 30))
        # Body: breezy courtyard viola & cello pizzicato
        if bar >= 1 and bar not in (15, 31):
            cpz_ev.append((b0 + 0.04, 0.9, bass, 40))
            vpz_ev.append((b0 + 1.52, 0.8, root, 34))
            vpz_ev.append((b0 + 3.04, 0.8, inner, 32))
        # Motion: sunlit solo violin singing arcs
        if bar in (2, 3, 6, 7, 10, 11, 14, 18, 19, 22, 23, 26, 27, 30):
            vn_ev.append((b0 + 0.20, 2.1, high, 31))
            vn_ev.append((b0 + 2.45, 1.4, color if color <= 70 else high, 28))
        # Detail: glass wind-chime soft vibraphone glints
        if bar % 2 == 0 and bar < 30:
            vibe_ev.append((b0 + 0.52, 1.8, color, 26))
            vibe_ev.append((b0 + 2.55, 1.6, high + 12 if high <= 64 else high, 24))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("marimba", marimba_ev), ("harp", harp_ev), ("vpz", vpz_ev), ("cpz", cpz_ev), ("vn", vn_ev), ("vibe", vibe_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    ma_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Marimba.sfz", midi_dir / "marimba.mid", out / "work_marimba")
    ha_raw = render_sfz("VCSL/Chordophones/Composite Chordophones/Folk Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    vp_raw = render_sfz("VSCO-2-CE/ViolaEnsPizz.sfz", midi_dir / "vpz.mid", out / "work_vpz")
    cp_raw = render_sfz("VSCO-2-CE/CelloEnsPizz.sfz", midi_dir / "cpz.mid", out / "work_cpz")
    vn_raw = render_sfz("VSCO-2-CE/SViolinVib-Quiet.sfz", midi_dir / "vn.mid", out / "work_vn")
    vb_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Soft Mallets.sfz", midi_dir / "vibe.mid", out / "work_vibe")

    n_bg = max(len(ma_raw), len(ha_raw))
    bg = np.zeros((n_bg, 2), dtype=np.float32)
    bg[: len(ma_raw)] += one_pole_lowpass(ma_raw, 2800.0) * 0.62
    bg[: len(ha_raw)] += one_pole_lowpass(ha_raw, 3300.0) * 0.62
    bg_mix = velvet_room_reverb(bg, wet=0.29, decay_s=2.2)
    n_bo = max(len(vp_raw), len(cp_raw))
    bo = np.zeros((n_bo, 2), dtype=np.float32)
    bo[: len(vp_raw)] += one_pole_lowpass(vp_raw, 2200.0) * 0.52
    bo[: len(cp_raw)] += one_pole_lowpass(cp_raw, 1850.0) * 0.56
    body_mix = velvet_room_reverb(bo, wet=0.30, decay_s=2.2)
    motion_mix = velvet_room_reverb(one_pole_lowpass(vn_raw, 2900.0) * 0.56, wet=0.34, decay_s=2.4)
    detail_mix = velvet_room_reverb(one_pole_lowpass(vb_raw, 2900.0) * 0.56, wet=0.36, decay_s=2.5)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "晴院木琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.45, "label": "花架拨弦"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "晴空小提琴"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "檐角风铃"},
    ]
    return finalize_bundle(
        out,
        "风铃小院 · 晴空马林巴拨奏",
        "modern_eco",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.026,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "wind_chime_courtyard", "authored_by": "original_sfz_suite"},
    )


def build_lantern_observatory() -> dict:
    """Suite 20: 《星象穹顶 · 天文台静谧赋格》 — Celestial clockwork Eb Major / C Minor 6/8 (56 BPM)."""
    out = OUT_ROOT / "lantern_observatory"
    bpm, bpb = 56, 3
    voicings = {
        "Ebmaj9": [39, 46, 51, 55, 58, 62],
        "Cm9":    [36, 43, 48, 51, 55, 62],
        "Abmaj9": [44, 51, 56, 60, 63, 67],
        "Bb6/9":  [46, 53, 58, 62, 65, 67],
        "Fm9":    [41, 48, 53, 56, 60, 67],
        "Gm7":    [43, 50, 53, 58, 62, 65],
    }
    form = [
        "Cm9", "Abmaj9", "Ebmaj9", "Bb6/9",     "Fm9", "Cm9", "Abmaj9", "Bb6/9",
        "Ebmaj9", "Gm7", "Abmaj9", "Bb6/9",     "Cm9", "Fm9", "Bb6/9", "Ebmaj9",
        "Abmaj9", "Bb6/9", "Gm7", "Cm9",        "Fm9", "Bb6/9", "Ebmaj9", "Ebmaj9",
        "Abmaj9", "Ebmaj9", "Fm9", "Bb6/9",     "Cm9", "Abmaj9", "Bb6/9", "Ebmaj9",
    ]
    total_beats = len(form) * bpb + 6
    piano_ev, cello_ev, viola_ev, clar_ev, bowed_ev, glock_ev, harp_ev = [], [], [], [], [], [], []
    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # Background: velvety low Felt Piano celestial 6/8 pendulum
        piano_ev.append((b0 + 0.02, 2.5, bass, 34))
        piano_ev.append((b0 + 0.54, 2.0, fifth, 30))
        piano_ev.append((b0 + 1.04, 1.8, root, 31))
        piano_ev.append((b0 + 1.54, 1.6, inner, 29))
        piano_ev.append((b0 + 2.04, 1.4, high, 28))
        # Body: slow contrapuntal Cello + Viola astronomical swell
        if bar >= 1 and bar not in (15, 31):
            cello_ev.append((b0 + 0.12, 2.75, bass if bass >= 38 else bass + 12, 31))
            viola_ev.append((b0 + 0.56, 2.35, inner, 28))
        # Motion: warm Clarinet & Bowed Vibraphone armillary resonance
        if bar in (2, 3, 6, 7, 10, 11, 14, 18, 19, 22, 26, 27, 30):
            clar_ev.append((b0 + 0.16, 1.65, high, 31))
            clar_ev.append((b0 + 2.04, 0.90, color, 27))
        if bar % 4 == 0 and bar > 0:
            bowed_ev.append((b0 + 0.25, 2.5, high, 26))
        # Detail: delicate starlight Glockenspiel & Concert Harp harmonics
        if bar % 2 == 1 and bar < 31:
            harp_ev.append((b0 + 1.52, 1.5, color, 28))
            if bar % 4 == 3:
                glock_ev.append((b0 + 2.50, 1.2, high + 12, 23))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("piano", piano_ev), ("cello", cello_ev), ("viola", viola_ev), ("clar", clar_ev), ("bowed", bowed_ev), ("glock", glock_ev), ("harp", harp_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    pn_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    ce_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    va_raw = render_sfz("VSCO-2-CE/ViolaEnsSusVib-Quiet.sfz", midi_dir / "viola.mid", out / "work_viola")
    cl_raw = render_sfz("VSCO-2-CE/ClarinetSus.sfz", midi_dir / "clar.mid", out / "work_clar")
    bv_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Bowed.sfz", midi_dir / "bowed.mid", out / "work_bowed")
    gl_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Glockenspiel.sfz", midi_dir / "glock.mid", out / "work_glock")
    ha_raw = render_sfz("VSCO-2-CE/Harp.sfz", midi_dir / "harp.mid", out / "work_harp")

    bg_mix = velvet_room_reverb(one_pole_lowpass(pn_raw, 1520.0) * 0.86, wet=0.33, decay_s=2.5)
    n_bo = max(len(ce_raw), len(va_raw))
    bo = np.zeros((n_bo, 2), dtype=np.float32)
    bo[: len(ce_raw)] += one_pole_lowpass(ce_raw, 1750.0) * 0.56
    bo[: len(va_raw)] += one_pole_lowpass(va_raw, 2100.0) * 0.44
    body_mix = velvet_room_reverb(bo, wet=0.35, decay_s=2.6)
    n_mo = max(len(cl_raw), len(bv_raw))
    mo = np.zeros((n_mo, 2), dtype=np.float32)
    mo[: len(cl_raw)] += one_pole_lowpass(cl_raw, 2300.0) * 0.52
    mo[: len(bv_raw)] += one_pole_lowpass(bv_raw, 2400.0) * 0.42
    motion_mix = velvet_room_reverb(mo, wet=0.36, decay_s=2.7)
    n_dt = max(len(gl_raw), len(ha_raw))
    dt = np.zeros((n_dt, 2), dtype=np.float32)
    dt[: len(ha_raw)] += one_pole_lowpass(ha_raw, 3100.0) * 0.48
    dt[: len(gl_raw)] += one_pole_lowpass(gl_raw, 2900.0) * 0.28
    detail_mix = velvet_room_reverb(dt, wet=0.39, decay_s=2.8)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "星穹毡琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "浑仪低弦"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "铜钟单簧"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.28, "label": "星盘微铃"},
    ]
    return finalize_bundle(
        out,
        "星象穹顶 · 天文台静谧赋格",
        "clockwork",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.025,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "lantern_observatory", "authored_by": "original_sfz_suite"},
    )


def build_winter_hearth_bells() -> dict:
    """Suite 21: 《雪霁暖窗 · 钟琴与大提琴柔歌》 — Serene F Lydian winter-morning hearth song (54 BPM, 4/4)."""
    out = OUT_ROOT / "winter_hearth_bells"
    bpm, bpb = 54, 4
    voicings = {
        "Fmaj9#11": [41, 48, 53, 57, 60, 64],
        "G/F":      [41, 47, 50, 55, 59, 62],
        "Dm9":      [38, 45, 50, 53, 57, 64],
        "Am9":      [45, 52, 55, 60, 64, 67],
        "Bbmaj9":   [46, 53, 57, 60, 62, 65],
        "C6/9":     [36, 43, 48, 52, 57, 62],
    }
    form = [
        "Fmaj9#11", "Fmaj9#11", "G/F", "Dm9",       "Bbmaj9", "C6/9", "Fmaj9#11", "C6/9",
        "Fmaj9#11", "Am9", "Dm9", "Bbmaj9",         "C6/9", "G/F", "C6/9", "Fmaj9#11",
        "Bbmaj9", "C6/9", "Am9", "Dm9",             "Bbmaj9", "C6/9", "Fmaj9#11", "Fmaj9#11",
        "G/F", "Dm9", "Bbmaj9", "C6/9",             "Am9", "Bbmaj9", "C6/9", "Fmaj9#11",
    ]
    total_beats = len(form) * bpb + 6
    piano_ev, cello_ev, violin_ev, glock_ev, vibe_ev = [], [], [], [], []
    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # Background: warm snow-hushed Felt Piano open chords
        piano_ev.append((b0 + 0.04, 3.6, bass, 33))
        piano_ev.append((b0 + 0.08, 3.4, root, 31))
        piano_ev.append((b0 + 1.54, 2.2, inner, 28))
        piano_ev.append((b0 + 2.54, 1.8, high, 26))
        # Body: warm singing Quiet Cello hearth cushion
        if bar >= 1 and bar not in (15, 31):
            cello_ev.append((b0 + 0.14, 3.7, bass if bass >= 38 else bass + 12, 31))
            cello_ev.append((b0 + 0.22, 3.5, fifth if fifth >= 45 else fifth + 12, 27))
        # Motion: delicate Solo Violin morning frost phrases
        if bar in (2, 3, 6, 7, 10, 11, 14, 18, 19, 22, 26, 27, 30):
            violin_ev.append((b0 + 0.30, 2.2, high + 12 if high <= 60 else high, 30))
            violin_ev.append((b0 + 2.65, 1.3, color, 26))
        # Detail: crystalline Glockenspiel + Soft Vibraphone window chimes
        if bar % 2 == 1 and bar < 31:
            vibe_ev.append((b0 + 1.04, 2.2, color, 26))
            if bar % 4 == 3:
                glock_ev.append((b0 + 3.04, 1.2, high + 12, 22))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("piano", piano_ev), ("cello", cello_ev), ("violin", violin_ev), ("glock", glock_ev), ("vibe", vibe_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    pn_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    ce_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    vn_raw = render_sfz("VSCO-2-CE/SViolinVib-Quiet.sfz", midi_dir / "violin.mid", out / "work_violin")
    gl_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Glockenspiel.sfz", midi_dir / "glock.mid", out / "work_glock")
    vb_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Soft Mallets.sfz", midi_dir / "vibe.mid", out / "work_vibe")

    bg_mix = velvet_room_reverb(one_pole_lowpass(pn_raw, 1500.0) * 0.88, wet=0.34, decay_s=2.5)
    body_mix = velvet_room_reverb(one_pole_lowpass(ce_raw, 1750.0) * 0.80, wet=0.35, decay_s=2.6)
    motion_mix = velvet_room_reverb(one_pole_lowpass(vn_raw, 2850.0) * 0.56, wet=0.37, decay_s=2.7)
    n_dt = max(len(vb_raw), len(gl_raw))
    dt = np.zeros((n_dt, 2), dtype=np.float32)
    dt[: len(vb_raw)] += one_pole_lowpass(vb_raw, 2600.0) * 0.52
    dt[: len(gl_raw)] += one_pole_lowpass(gl_raw, 2900.0) * 0.28
    detail_mix = velvet_room_reverb(dt, wet=0.39, decay_s=2.8)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "暖窗毡琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "炉边大提琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.35, "label": "晴雪小提琴"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.28, "label": "雪霁钟琴"},
    ]
    return finalize_bundle(
        out,
        "雪霁暖窗 · 钟琴与大提琴柔歌",
        "pastoral",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.025,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "winter_hearth", "authored_by": "original_sfz_suite"},
    )


def build_courtyard_lute_serenade() -> dict:
    """Suite 22: 《古院丝竹 · 拨弦与长笛小品》 — Intimate E Minor / G Major 3/4 courtyard serenade (64 BPM)."""
    out = OUT_ROOT / "courtyard_lute_serenade"
    bpm, bpb = 64, 3
    voicings = {
        "Em9":    [40, 47, 52, 55, 59, 66],
        "Cmaj9":  [36, 43, 48, 52, 55, 62],
        "Gmaj9":  [43, 50, 55, 59, 62, 66],
        "D6/9":   [38, 45, 50, 54, 57, 64],
        "Am9":    [45, 52, 55, 60, 64, 67],
        "Bm7":    [47, 54, 57, 62, 66, 69],
    }
    form = [
        "Em9", "Cmaj9", "Gmaj9", "D6/9",        "Em9", "Am9", "Bm7", "Em9",
        "Gmaj9", "D6/9", "Cmaj9", "Gmaj9",      "Am9", "Bm7", "D6/9", "Em9",
        "Cmaj9", "Gmaj9", "D6/9", "Em9",        "Am9", "Cmaj9", "D6/9", "Gmaj9",
        "Em9", "Cmaj9", "Am9", "D6/9",          "Gmaj9", "Bm7", "D6/9", "Em9",
    ]
    total_beats = len(form) * bpb + 6
    fharp_ev, cpz_ev, vpz_ev, flute_ev, charp_ev = [], [], [], [], []
    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # Background: Folk Harp lute-like plucked 3/4 courtyard accompaniment
        fharp_ev.append((b0 + 0.02, 2.4, bass + 12 if bass < 40 else bass, 38))
        fharp_ev.append((b0 + 0.54, 1.8, root, 34))
        fharp_ev.append((b0 + 1.04, 1.6, inner, 33))
        fharp_ev.append((b0 + 2.04, 1.3, high, 30))
        # Body: warm plucked Cello & Viola chamber pulse
        if bar >= 1 and bar not in (15, 31):
            cpz_ev.append((b0 + 0.03, 0.9, bass, 42))
            vpz_ev.append((b0 + 1.04, 0.8, inner, 34))
            vpz_ev.append((b0 + 2.04, 0.8, root, 31))
        # Motion: Expressive Flute lyrical courtyard melody
        if bar in (2, 3, 6, 7, 10, 11, 14, 18, 19, 22, 26, 27, 30):
            flute_ev.append((b0 + 0.16, 1.8, high + 12 if high <= 62 else high, 32))
            flute_ev.append((b0 + 2.05, 0.95, color, 28))
        # Detail: delicate high Concert Harp harmonics
        if bar % 2 == 0 and bar < 31:
            charp_ev.append((b0 + 1.52, 1.6, color, 29))
            if bar % 4 == 2:
                charp_ev.append((b0 + 2.52, 1.3, high + 12 if high <= 62 else high, 26))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("fharp", fharp_ev), ("cpz", cpz_ev), ("vpz", vpz_ev), ("flute", flute_ev), ("charp", charp_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    fh_raw = render_sfz("VCSL/Chordophones/Composite Chordophones/Folk Harp.sfz", midi_dir / "fharp.mid", out / "work_fharp")
    cp_raw = render_sfz("VSCO-2-CE/CelloEnsPizz.sfz", midi_dir / "cpz.mid", out / "work_cpz")
    vp_raw = render_sfz("VSCO-2-CE/ViolaEnsPizz.sfz", midi_dir / "vpz.mid", out / "work_vpz")
    fl_raw = render_sfz("VSCO-2-CE/FluteExpVib.sfz", midi_dir / "flute.mid", out / "work_flute")
    ch_raw = render_sfz("VSCO-2-CE/Harp.sfz", midi_dir / "charp.mid", out / "work_charp")

    bg_mix = velvet_room_reverb(one_pole_lowpass(fh_raw, 3150.0) * 0.86, wet=0.31, decay_s=2.3)
    n_bo = max(len(cp_raw), len(vp_raw))
    bo = np.zeros((n_bo, 2), dtype=np.float32)
    bo[: len(cp_raw)] += one_pole_lowpass(cp_raw, 1850.0) * 0.56
    bo[: len(vp_raw)] += one_pole_lowpass(vp_raw, 2200.0) * 0.48
    body_mix = velvet_room_reverb(bo, wet=0.31, decay_s=2.2)
    motion_mix = velvet_room_reverb(one_pole_lowpass(fl_raw, 2950.0) * 0.54, wet=0.36, decay_s=2.5)
    detail_mix = velvet_room_reverb(one_pole_lowpass(ch_raw, 3300.0) * 0.62, wet=0.35, decay_s=2.5)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "古院拨弦"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.45, "label": "廊下丝弦"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "庭院竹笛"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "清韵泛音"},
    ]
    return finalize_bundle(
        out,
        "古院丝竹 · 拨弦与长笛小品",
        "renaissance",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.025,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "courtyard_serenade", "authored_by": "original_sfz_suite"},
    )


def build_brass_carillon_march() -> dict:
    """Suite 23: 《钟表集市 · 轻快木琴与单簧小步舞》 — Playful Bb Major clockwork market minuet (72 BPM, 4/4)."""
    out = OUT_ROOT / "brass_carillon_march"
    bpm, bpb = 72, 4
    voicings = {
        "Bbmaj9": [46, 53, 58, 62, 65, 69],
        "Gm9":    [43, 50, 55, 58, 62, 69],
        "Ebmaj9": [39, 46, 51, 55, 58, 62],
        "F6/9":   [41, 48, 53, 57, 62, 67],
        "Cm9":    [36, 43, 48, 51, 55, 62],
        "Dm7":    [38, 45, 50, 53, 57, 62],
    }
    form = [
        "Bbmaj9", "Bbmaj9", "Ebmaj9", "F6/9",   "Gm9", "Cm9", "F6/9", "Bbmaj9",
        "Bbmaj9", "Dm7", "Ebmaj9", "F6/9",      "Gm9", "Ebmaj9", "F6/9", "Bbmaj9",
        "Ebmaj9", "F6/9", "Dm7", "Gm9",         "Cm9", "F6/9", "Bbmaj9", "Bbmaj9",
        "Ebmaj9", "Bbmaj9", "Cm9", "F6/9",      "Gm9", "Ebmaj9", "F6/9", "Bbmaj9",
    ]
    total_beats = len(form) * bpb + 6
    marimba_ev, cpz_ev, clar_ev, vibe_ev, spicc_ev = [], [], [], [], []
    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # Background: crisp playful Marimba clockwork market ostinato
        marimba_ev.append((b0 + 0.02, 0.9, root, 37))
        marimba_ev.append((b0 + 1.02, 0.8, inner, 33))
        marimba_ev.append((b0 + 2.02, 0.9, high, 35))
        marimba_ev.append((b0 + 3.02, 0.8, inner, 31))
        # Body: bouncy Cello Pizzicato & Viola Spiccato gears
        if bar >= 1 and bar not in (15, 31):
            cpz_ev.append((b0 + 0.02, 0.8, bass, 42))
            cpz_ev.append((b0 + 2.02, 0.8, fifth, 36))
            spicc_ev.append((b0 + 1.02, 0.45, root, 32))
            spicc_ev.append((b0 + 3.02, 0.45, inner, 30))
        # Motion: warm playful Clarinet market theme
        if bar in (2, 3, 6, 7, 10, 11, 14, 18, 19, 22, 26, 27, 30):
            clar_ev.append((b0 + 0.08, 1.4, high, 34))
            clar_ev.append((b0 + 1.54, 0.9, inner, 30))
            clar_ev.append((b0 + 2.54, 1.2, color if color <= 69 else high, 32))
        # Detail: Soft Vibraphone brass carillon accents
        if bar % 2 == 1 and bar < 31:
            vibe_ev.append((b0 + 0.52, 1.6, color if color <= 69 else high, 27))
            vibe_ev.append((b0 + 2.52, 1.4, high, 25))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("marimba", marimba_ev), ("cpz", cpz_ev), ("clar", clar_ev), ("vibe", vibe_ev), ("spicc", spicc_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    ma_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Marimba.sfz", midi_dir / "marimba.mid", out / "work_marimba")
    cp_raw = render_sfz("VSCO-2-CE/CelloEnsPizz.sfz", midi_dir / "cpz.mid", out / "work_cpz")
    cl_raw = render_sfz("VSCO-2-CE/ClarinetSus.sfz", midi_dir / "clar.mid", out / "work_clar")
    vb_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Soft Mallets.sfz", midi_dir / "vibe.mid", out / "work_vibe")
    sp_raw = render_sfz("VSCO-2-CE/ViolaEnsSpic.sfz", midi_dir / "spicc.mid", out / "work_spicc")

    bg_mix = velvet_room_reverb(one_pole_lowpass(ma_raw, 2750.0) * 0.86, wet=0.26, decay_s=1.9)
    n_bo = max(len(cp_raw), len(sp_raw))
    bo = np.zeros((n_bo, 2), dtype=np.float32)
    bo[: len(cp_raw)] += one_pole_lowpass(cp_raw, 1850.0) * 0.56
    bo[: len(sp_raw)] += one_pole_lowpass(sp_raw, 2250.0) * 0.42
    body_mix = velvet_room_reverb(bo, wet=0.28, decay_s=2.0)
    motion_mix = velvet_room_reverb(one_pole_lowpass(cl_raw, 2350.0) * 0.58, wet=0.31, decay_s=2.2)
    detail_mix = velvet_room_reverb(one_pole_lowpass(vb_raw, 2800.0) * 0.56, wet=0.33, decay_s=2.3)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "集市木琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.45, "label": "齿轮拨弦"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "街巷单簧管"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "铜钟轻鸣"},
    ]
    return finalize_bundle(
        out,
        "钟表集市 · 轻快木琴与单簧小步舞",
        "clockwork",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.026,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "brass_carillon_march", "authored_by": "original_sfz_suite"},
    )


def build_twilight_meadow_elegy() -> dict:
    """Suite 24: 《晚风草坡 · 大提琴与中提琴黄昏诗》 — Lush Db Major / Bbm9 sunset meditation (50 BPM, 4/4)."""
    out = OUT_ROOT / "twilight_meadow_elegy"
    bpm, bpb = 50, 4
    voicings = {
        "Dbmaj9": [37, 44, 49, 53, 56, 60],
        "Bbm9":   [46, 53, 56, 60, 61, 65],
        "Gbmaj9": [42, 49, 54, 58, 61, 65],
        "Ab6/9":  [44, 51, 56, 60, 65, 68],
        "Ebm9":   [39, 46, 51, 54, 58, 65],
        "Fm7":    [41, 48, 53, 56, 60, 63],
    }
    form = [
        "Dbmaj9", "Dbmaj9", "Gbmaj9", "Ab6/9",  "Bbm9", "Gbmaj9", "Ebm9", "Ab6/9",
        "Dbmaj9", "Fm7", "Gbmaj9", "Ab6/9",     "Bbm9", "Ebm9", "Ab6/9", "Dbmaj9",
        "Gbmaj9", "Ab6/9", "Fm7", "Bbm9",       "Ebm9", "Ab6/9", "Dbmaj9", "Dbmaj9",
        "Gbmaj9", "Dbmaj9", "Ebm9", "Ab6/9",    "Bbm9", "Gbmaj9", "Ab6/9", "Dbmaj9",
    ]
    total_beats = len(form) * bpb + 6
    cello_ev, viola_ev, harp_ev, piano_ev, violin_ev = [], [], [], [], []
    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # Background: deeply warm sustained Quiet Cello + Concert Harp sunset swell
        cello_ev.append((b0 + 0.08, 3.8, bass if bass >= 37 else bass + 12, 33))
        harp_ev.append((b0 + 0.04, 3.2, root, 33))
        harp_ev.append((b0 + 2.04, 2.4, inner, 30))
        # Body: velvety Viola Ensemble sunset horizon chords
        if bar >= 1 and bar not in (15, 31):
            viola_ev.append((b0 + 0.16, 3.7, root, 30))
            viola_ev.append((b0 + 0.24, 3.5, inner, 27))
        # Motion: lyrical Solo Violin evening breeze lines
        if bar in (2, 3, 6, 7, 10, 11, 14, 18, 19, 22, 26, 27, 30):
            violin_ev.append((b0 + 0.35, 2.4, high + 12 if high <= 58 else high, 31))
            violin_ev.append((b0 + 2.85, 1.15, color, 27))
        # Detail: intimate Felt Piano dusk reflection droplets
        if bar % 2 == 1 and bar < 31:
            piano_ev.append((b0 + 1.04, 2.4, color, 27))
            piano_ev.append((b0 + 3.04, 1.6, high, 24))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("cello", cello_ev), ("viola", viola_ev), ("harp", harp_ev), ("piano", piano_ev), ("violin", violin_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    ce_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    va_raw = render_sfz("VSCO-2-CE/ViolaEnsSusVib-Quiet.sfz", midi_dir / "viola.mid", out / "work_viola")
    ha_raw = render_sfz("VSCO-2-CE/Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    pn_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    vn_raw = render_sfz("VSCO-2-CE/SViolinVib-Quiet.sfz", midi_dir / "violin.mid", out / "work_violin")

    n_bg = max(len(ce_raw), len(ha_raw))
    bg = np.zeros((n_bg, 2), dtype=np.float32)
    bg[: len(ce_raw)] += one_pole_lowpass(ce_raw, 1750.0) * 0.68
    bg[: len(ha_raw)] += one_pole_lowpass(ha_raw, 3050.0) * 0.56
    bg_mix = velvet_room_reverb(bg, wet=0.35, decay_s=2.7)
    body_mix = velvet_room_reverb(one_pole_lowpass(va_raw, 2050.0) * 0.80, wet=0.36, decay_s=2.7)
    motion_mix = velvet_room_reverb(one_pole_lowpass(vn_raw, 2850.0) * 0.56, wet=0.38, decay_s=2.8)
    detail_mix = velvet_room_reverb(one_pole_lowpass(pn_raw, 1520.0) * 0.72, wet=0.36, decay_s=2.6)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "暮坡低弦"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "晚风中提琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "斜阳小提琴"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "余晖毡琴"},
    ]
    return finalize_bundle(
        out,
        "晚风草坡 · 大提琴与中提琴黄昏诗",
        "modern_eco",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.025,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "twilight_meadow", "authored_by": "original_sfz_suite"},
    )


def build_coastal_breeze_bay() -> dict:
    """Suite 25: 《碧湾海风 · 港湾竖琴与晴海长笛》 — Radiant G Lydian / Major 6/8 sea-breeze chamber barcarolle (72 BPM)."""
    out = OUT_ROOT / "coastal_breeze_bay"
    bpm, bpb = 72, 6
    voicings = {
        "Gmaj9":  [43, 50, 55, 59, 62, 66],
        "Cmaj9":  [48, 55, 60, 64, 67, 71],
        "D6/9":   [38, 45, 50, 54, 57, 64],
        "Em9":    [40, 47, 52, 55, 59, 66],
        "Am9":    [45, 52, 57, 60, 64, 71],
        "Bm7":    [47, 54, 59, 62, 66, 69],
    }
    form = [
        "Gmaj9", "Gmaj9", "Cmaj9", "D6/9",   "Em9", "Cmaj9", "Am9", "D6/9",
        "Gmaj9", "Bm7", "Cmaj9", "D6/9",     "Em9", "Am9", "D6/9", "Gmaj9",
        "Cmaj9", "D6/9", "Bm7", "Em9",       "Am9", "D6/9", "Gmaj9", "Gmaj9",
        "Cmaj9", "Gmaj9", "Am9", "D6/9",     "Em9", "Cmaj9", "D6/9", "Gmaj9",
    ]
    total_beats = len(form) * bpb + 6
    harp_ev, cello_ev, viola_ev, vibe_ev, flute_ev = [], [], [], [], []
    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # Background: gently rolling 6/8 Concert Harp tide + warm Quiet Cello horizon pedal
        cello_ev.append((b0 + 0.08, 5.6, bass, 31))
        harp_ev.append((b0 + 0.03, 3.6, root, 34))
        harp_ev.append((b0 + 2.04, 2.6, inner, 30))
        harp_ev.append((b0 + 3.04, 3.0, high, 32))
        if bar % 2 == 0:
            harp_ev.append((b0 + 5.04, 1.8, inner, 27))
        # Body: sunlit Viola Ensemble coastal warmth
        if bar >= 1 and bar not in (15, 31):
            viola_ev.append((b0 + 0.14, 5.4, inner, 29))
            viola_ev.append((b0 + 3.08, 2.7, high, 26))
        # Motion: shimmering Soft Vibraphone sunlit sea-crest droplets
        if bar % 2 == 1 or bar in (4, 12, 20, 28):
            vibe_ev.append((b0 + 0.52, 2.2, high, 27))
            vibe_ev.append((b0 + 3.52, 2.4, color, 25))
        # Detail: breezy open Flute melody over the bay
        if bar in (2, 3, 6, 7, 10, 11, 14, 18, 19, 22, 26, 27, 30):
            flute_ev.append((b0 + 0.25, 2.6, color, 33))
            flute_ev.append((b0 + 3.15, 2.2, high, 29))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("harp", harp_ev), ("cello", cello_ev), ("viola", viola_ev), ("vibe", vibe_ev), ("flute", flute_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    ha_raw = render_sfz("VSCO-2-CE/Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    ce_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    va_raw = render_sfz("VSCO-2-CE/ViolaEnsSusVib-Quiet.sfz", midi_dir / "viola.mid", out / "work_viola")
    vb_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Soft Mallets.sfz", midi_dir / "vibe.mid", out / "work_vibe")
    fl_raw = render_sfz("VSCO-2-CE/FluteExpVib.sfz", midi_dir / "flute.mid", out / "work_flute")

    n_bg = max(len(ha_raw), len(ce_raw))
    bg = np.zeros((n_bg, 2), dtype=np.float32)
    bg[: len(ha_raw)] += one_pole_lowpass(ha_raw, 3150.0) * 0.64
    bg[: len(ce_raw)] += one_pole_lowpass(ce_raw, 1750.0) * 0.56
    bg_mix = velvet_room_reverb(bg, wet=0.33, decay_s=2.5)
    body_mix = velvet_room_reverb(one_pole_lowpass(va_raw, 2100.0) * 0.78, wet=0.35, decay_s=2.5)
    motion_mix = velvet_room_reverb(one_pole_lowpass(vb_raw, 2750.0) * 0.60, wet=0.34, decay_s=2.4)
    detail_mix = velvet_room_reverb(one_pole_lowpass(fl_raw, 2650.0) * 0.56, wet=0.36, decay_s=2.6)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "港湾竖琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "海风中提琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "晴波柔钟"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "晴海长笛"},
    ]
    return finalize_bundle(
        out,
        "碧湾海风 · 港湾竖琴与晴海长笛",
        "modern_eco",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.026,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "coastal_breeze", "authored_by": "original_sfz_suite"},
    )


def build_alpine_meadow_hymn() -> dict:
    """Suite 26: 《雪岭牧歌 · 阿尔卑斯弦乐与柔琴》 — Open C/G Major alpine pastoral horizon (60 BPM, 4/4)."""
    out = OUT_ROOT / "alpine_meadow_hymn"
    bpm, bpb = 60, 4
    voicings = {
        "Cmaj9":  [36, 43, 48, 52, 55, 62],
        "Fmaj9":  [41, 48, 53, 57, 60, 64],
        "Gsus4":  [43, 50, 55, 60, 62, 67],
        "G6/9":   [43, 50, 55, 59, 64, 67],
        "Am9":    [45, 52, 57, 60, 64, 71],
        "Dm9":    [38, 45, 50, 53, 57, 64],
    }
    form = [
        "Cmaj9", "Cmaj9", "Fmaj9", "G6/9",   "Am9", "Fmaj9", "Dm9", "Gsus4",
        "Cmaj9", "Am9", "Fmaj9", "G6/9",     "Dm9", "Fmaj9", "G6/9", "Cmaj9",
        "Fmaj9", "G6/9", "Am9", "Cmaj9",     "Dm9", "Gsus4", "Cmaj9", "Cmaj9",
        "Fmaj9", "Cmaj9", "Dm9", "G6/9",     "Am9", "Fmaj9", "G6/9", "Cmaj9",
    ]
    total_beats = len(form) * bpb + 6
    cello_ev, harp_ev, piano_ev, viola_ev, flute_ev = [], [], [], [], []
    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # Background: serene open alpine fifths in Cello + crisp Harp pastoral plucks
        cello_ev.append((b0 + 0.06, 3.85, bass if bass >= 38 else bass + 12, 32))
        harp_ev.append((b0 + 0.04, 2.8, root + 12 if root < 52 else root, 33))
        harp_ev.append((b0 + 2.04, 2.2, high, 29))
        # Body: Felt Piano warm alpine cottage chords
        if bar >= 1 and bar not in (15, 31):
            piano_ev.append((b0 + 0.08, 3.4, root + 12 if root < 52 else root, 30))
            piano_ev.append((b0 + 0.14, 3.2, inner, 27))
            piano_ev.append((b0 + 2.06, 1.8, color, 25))
        # Motion: broad Viola Ensemble sunlit ridge swell
        if bar % 2 == 0 and bar >= 2:
            viola_ev.append((b0 + 0.18, 3.6, inner, 28))
            viola_ev.append((b0 + 2.18, 1.8, high, 26))
        # Detail: pure alpine Flute call across the peaks
        if bar in (2, 3, 6, 7, 10, 11, 14, 18, 19, 22, 26, 27, 30):
            flute_ev.append((b0 + 0.30, 2.0, color + 12 if color < 65 else color, 32))
            flute_ev.append((b0 + 2.55, 1.3, high + 12 if high < 60 else high, 28))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("cello", cello_ev), ("harp", harp_ev), ("piano", piano_ev), ("viola", viola_ev), ("flute", flute_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    ce_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    ha_raw = render_sfz("VSCO-2-CE/Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    pn_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    va_raw = render_sfz("VSCO-2-CE/ViolaEnsSusVib-Quiet.sfz", midi_dir / "viola.mid", out / "work_viola")
    fl_raw = render_sfz("VSCO-2-CE/FluteExpVib.sfz", midi_dir / "flute.mid", out / "work_flute")

    n_bg = max(len(ce_raw), len(ha_raw))
    bg = np.zeros((n_bg, 2), dtype=np.float32)
    bg[: len(ce_raw)] += one_pole_lowpass(ce_raw, 1720.0) * 0.62
    bg[: len(ha_raw)] += one_pole_lowpass(ha_raw, 3100.0) * 0.58
    bg_mix = velvet_room_reverb(bg, wet=0.33, decay_s=2.5)
    body_mix = velvet_room_reverb(one_pole_lowpass(pn_raw, 1620.0) * 0.74, wet=0.32, decay_s=2.3)
    motion_mix = velvet_room_reverb(one_pole_lowpass(va_raw, 2100.0) * 0.74, wet=0.35, decay_s=2.5)
    detail_mix = velvet_room_reverb(one_pole_lowpass(fl_raw, 2600.0) * 0.54, wet=0.36, decay_s=2.6)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "雪岭弦底"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "木屋毡琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "高山中提琴"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "晴岚牧笛"},
    ]
    return finalize_bundle(
        out,
        "雪岭牧歌 · 阿尔卑斯弦乐与柔琴",
        "pastoral",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.026,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "alpine_meadow", "authored_by": "original_sfz_suite"},
    )


def build_crimson_gorge_reverie() -> dict:
    """Suite 27: 《枫谷秋语 · 红叶中提琴与暖毡琴》 — Nostalgic A Dorian / Fmaj9 golden autumn chamber poem (56 BPM, 4/4)."""
    out = OUT_ROOT / "crimson_gorge_reverie"
    bpm, bpb = 56, 4
    voicings = {
        "Am9":    [45, 52, 57, 60, 64, 71],
        "Fmaj9":  [41, 48, 53, 57, 60, 64],
        "Dm9":    [38, 45, 50, 53, 57, 64],
        "G6/9":   [43, 50, 55, 59, 64, 67],
        "Cmaj9":  [48, 55, 60, 64, 67, 71],
        "Em7":    [40, 47, 52, 55, 59, 62],
    }
    form = [
        "Am9", "Am9", "Fmaj9", "G6/9",     "Cmaj9", "Fmaj9", "Dm9", "Em7",
        "Am9", "Dm9", "Fmaj9", "G6/9",     "Cmaj9", "Dm9", "Em7", "Am9",
        "Fmaj9", "G6/9", "Em7", "Am9",     "Dm9", "G6/9", "Cmaj9", "Fmaj9",
        "Dm9", "Am9", "Fmaj9", "G6/9",     "Dm9", "Fmaj9", "Em7", "Am9",
    ]
    total_beats = len(form) * bpb + 6
    piano_ev, viola_ev, harp_ev, clar_ev = [], [], [], []
    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # Background: warm amber Felt Piano slow pulse + gentle lower pedal
        piano_ev.append((b0 + 0.05, 3.6, bass, 31))
        piano_ev.append((b0 + 0.12, 3.4, root, 33))
        piano_ev.append((b0 + 2.06, 2.2, inner, 28))
        # Body: rich autumn Viola Ensemble harmonies
        if bar >= 1 and bar not in (15, 31):
            viola_ev.append((b0 + 0.18, 3.6, root, 30))
            viola_ev.append((b0 + 0.24, 3.4, high, 27))
        # Motion: crisp golden falling-leaf Harp arpeggios
        if bar % 2 == 1 or bar in (4, 12, 20, 28):
            harp_ev.append((b0 + 0.52, 2.2, inner, 29))
            harp_ev.append((b0 + 1.54, 2.0, high, 28))
            harp_ev.append((b0 + 2.56, 1.8, color, 26))
        # Detail: tender woody Clarinet autumn soliloquy
        if bar in (2, 3, 6, 7, 10, 11, 14, 18, 19, 22, 26, 27, 30):
            clar_ev.append((b0 + 0.35, 2.1, color if color <= 70 else high, 32))
            clar_ev.append((b0 + 2.60, 1.3, high, 28))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("piano", piano_ev), ("viola", viola_ev), ("harp", harp_ev), ("clar", clar_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    pn_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    va_raw = render_sfz("VSCO-2-CE/ViolaEnsSusVib-Quiet.sfz", midi_dir / "viola.mid", out / "work_viola")
    ha_raw = render_sfz("VSCO-2-CE/Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    cl_raw = render_sfz("VSCO-2-CE/ClarinetSus.sfz", midi_dir / "clar.mid", out / "work_clar")

    bg_mix = velvet_room_reverb(one_pole_lowpass(pn_raw, 1540.0) * 0.84, wet=0.33, decay_s=2.4)
    body_mix = velvet_room_reverb(one_pole_lowpass(va_raw, 2050.0) * 0.80, wet=0.35, decay_s=2.6)
    motion_mix = velvet_room_reverb(one_pole_lowpass(ha_raw, 3000.0) * 0.66, wet=0.32, decay_s=2.3)
    detail_mix = velvet_room_reverb(one_pole_lowpass(cl_raw, 2300.0) * 0.56, wet=0.35, decay_s=2.5)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "枫谷暖毡琴"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.46, "label": "红叶中提琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "落叶竖琴"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "秋巷单簧管"},
    ]
    return finalize_bundle(
        out,
        "枫谷秋语 · 红叶中提琴与暖毡琴",
        "pastoral",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.026,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "crimson_gorge", "authored_by": "original_sfz_suite"},
    )


def build_starlight_fjord_nocturne() -> dict:
    """Suite 28: 《星澜夜咏 · 峡湾大提琴与星光钟琴》 — Deep velvet D Minor / Fmaj9 moonlit fjord nocturne (52 BPM, 4/4)."""
    out = OUT_ROOT / "starlight_fjord_nocturne"
    bpm, bpb = 52, 4
    voicings = {
        "Dm9":    [38, 45, 50, 53, 57, 64],
        "Bbmaj9": [46, 53, 58, 62, 65, 69],
        "Fmaj9":  [41, 48, 53, 57, 60, 64],
        "C6/9":   [48, 55, 60, 64, 69, 72],
        "Gm9":    [43, 50, 55, 58, 62, 69],
        "Am7":    [45, 52, 57, 60, 64, 67],
    }
    form = [
        "Dm9", "Dm9", "Bbmaj9", "C6/9",     "Fmaj9", "Bbmaj9", "Gm9", "Am7",
        "Dm9", "Am7", "Bbmaj9", "C6/9",     "Fmaj9", "Gm9", "Am7", "Dm9",
        "Bbmaj9", "C6/9", "Am7", "Dm9",     "Gm9", "C6/9", "Fmaj9", "Fmaj9",
        "Gm9", "Dm9", "Bbmaj9", "C6/9",     "Gm9", "Bbmaj9", "Am7", "Dm9",
    ]
    total_beats = len(form) * bpb + 6
    cello_ev, piano_ev, harp_ev, vibe_ev = [], [], [], []
    for bar, ch in enumerate(form):
        b0 = bar * bpb
        bass, fifth, root, inner, high, color = voicings[ch]
        # Background: deep velvety Quiet Cello moonlight drone + sparse low Felt Piano
        cello_ev.append((b0 + 0.08, 3.85, bass, 32))
        piano_ev.append((b0 + 0.06, 3.4, root, 28))
        # Body: warm nocturnal Felt Piano inner voicings
        if bar >= 1 and bar not in (15, 31):
            piano_ev.append((b0 + 1.06, 2.8, inner, 27))
            piano_ev.append((b0 + 2.54, 1.8, high, 24))
        # Motion: rippling Concert Harp reflections on fjord water
        if bar % 2 == 0 and bar >= 2:
            harp_ev.append((b0 + 0.52, 2.6, inner, 28))
            harp_ev.append((b0 + 2.52, 2.0, high, 26))
        # Detail: crystalline Soft Vibraphone starlight chimes
        if bar % 2 == 1 and bar < 31:
            vibe_ev.append((b0 + 1.04, 2.6, color if color <= 72 else high, 26))
            vibe_ev.append((b0 + 3.04, 1.8, high, 23))

    midi_dir = out / "midi"
    midi_dir.mkdir(parents=True, exist_ok=True)
    for name, ev in [("cello", cello_ev), ("piano", piano_ev), ("harp", harp_ev), ("vibe", vibe_ev)]:
        write_midi(midi_dir / f"{name}.mid", ev, total_beats, bpm, bpb)

    ce_raw = render_sfz("VSCO-2-CE/CelloEnsSusVib-Quiet.sfz", midi_dir / "cello.mid", out / "work_cello")
    pn_raw = render_sfz("SalamanderGrandPiano/Salamander Grand Piano V3.sfz", midi_dir / "piano.mid", out / "work_piano")
    ha_raw = render_sfz("VSCO-2-CE/Harp.sfz", midi_dir / "harp.mid", out / "work_harp")
    vb_raw = render_sfz("VCSL/Idiophones/Struck Idiophones/Vibraphone - Soft Mallets.sfz", midi_dir / "vibe.mid", out / "work_vibe")

    n_bg = max(len(ce_raw), len(pn_raw))
    bg = np.zeros((n_bg, 2), dtype=np.float32)
    bg[: len(ce_raw)] += one_pole_lowpass(ce_raw, 1650.0) * 0.70
    bg[: len(pn_raw)] += one_pole_lowpass(pn_raw, 1380.0) * 0.34
    bg_mix = velvet_room_reverb(bg, wet=0.38, decay_s=2.9)
    body_mix = velvet_room_reverb(one_pole_lowpass(pn_raw, 1520.0) * 0.72, wet=0.36, decay_s=2.7)
    motion_mix = velvet_room_reverb(one_pole_lowpass(ha_raw, 2950.0) * 0.64, wet=0.36, decay_s=2.6)
    detail_mix = velvet_room_reverb(one_pole_lowpass(vb_raw, 2650.0) * 0.56, wet=0.38, decay_s=2.8)

    specs = [
        {"id": "background", "role": "background", "layer": 1, "control": "none", "automatic_max": 1.0, "label": "峡湾低弦"},
        {"id": "body", "role": "response", "layer": 2, "control": "enclosure", "automatic_max": 0.45, "label": "月色毡琴"},
        {"id": "motion", "role": "motion", "layer": 4, "control": "flow", "automatic_max": 0.36, "label": "水波竖琴"},
        {"id": "detail", "role": "response", "layer": 2, "control": "civic", "automatic_max": 0.30, "label": "星澜钟琴"},
    ]
    return finalize_bundle(
        out,
        "星澜夜咏 · 峡湾大提琴与星光钟琴",
        "renaissance",
        {"background": bg_mix, "body": body_mix, "motion": motion_mix, "detail": detail_mix},
        specs,
        target_bg_rms=0.025,
        harmony_args={"form": form, "voicings": voicings, "bpm": bpm, "beats_per_bar": bpb},
        extra_meta={"scene": "starlight_fjord", "authored_by": "original_sfz_suite"},
    )


def main() -> None:
    OUT_ROOT.mkdir(parents=True, exist_ok=True)
    cat_path = OUT_ROOT / "catalog.json"
    existing_by_dir: dict[str, dict] = {}
    if "--force" not in sys.argv and cat_path.exists():
        try:
            old = json.loads(cat_path.read_text(encoding="utf-8"))
            for row in old.get("packs", []):
                m = str(row.get("manifest", ""))
                if m:
                    existing_by_dir[Path(m).parent.name] = row
        except Exception:
            existing_by_dir = {}

    builders = [
        ("first_eave_breeze", build_first_eave_breeze),
        ("starlit_bridge", build_starlit_bridge),
        ("clockwork_conservatory", build_clockwork_conservatory),
        ("sunlit_canopy", build_sunlit_canopy),
        ("breezy_reprise", build_breezy_reprise),
        ("sylvan_strings", build_sylvan_strings),
        ("rainy_alley_tea", build_rainy_alley_tea),
        ("dawn_carillon_plaza", build_dawn_carillon_plaza),
        ("autumn_amber_chimes", build_autumn_amber_chimes),
        ("river_barcarolle", build_river_barcarolle),
        ("misty_willow_brook", build_misty_willow_brook),
        ("festive_lantern_waltz", build_festive_lantern_waltz),
        ("brass_atelier_clockwork", build_brass_atelier_clockwork),
        ("amber_eaves_dusk", build_amber_eaves_dusk),
        ("steam_harbor_nocturne", build_steam_harbor_nocturne),
        ("solstice_garden_aria", build_solstice_garden_aria),
        ("hearthside_bakery", build_hearthside_bakery),
        ("moonlit_pavilion", build_moonlit_pavilion),
        ("wind_chime_courtyard", build_wind_chime_courtyard),
        ("lantern_observatory", build_lantern_observatory),
        ("winter_hearth_bells", build_winter_hearth_bells),
        ("courtyard_lute_serenade", build_courtyard_lute_serenade),
        ("brass_carillon_march", build_brass_carillon_march),
        ("twilight_meadow_elegy", build_twilight_meadow_elegy),
        ("coastal_breeze_bay", build_coastal_breeze_bay),
        ("alpine_meadow_hymn", build_alpine_meadow_hymn),
        ("crimson_gorge_reverie", build_crimson_gorge_reverie),
        ("starlight_fjord_nocturne", build_starlight_fjord_nocturne),
    ]
    packs = []
    for folder, fn in builders:
        if folder in existing_by_dir and (OUT_ROOT / folder / "bundle.json").exists():
            print(f"[reuse] {folder}")
            packs.append(existing_by_dir[folder])
        else:
            print(f"[build] {folder}")
            packs.append(fn())
    catalog = {
        "schema": "city_crafted_suites_catalog_v1",
        "packs": packs,
    }
    cat_path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote crafted suites catalog ({len(packs)} suites): {cat_path}")


if __name__ == "__main__":
    main()
