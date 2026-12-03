#!/usr/bin/env python3
"""Generate deterministic seamless 512x512 painterly material textures in 资源/材质纹理/.

Textures are authored with near-neutral luminance (~0.95-0.97) and subtle organic
micro-variation so shaders can blend them multiplicatively without shifting
authored building or UI palettes.
"""
from __future__ import annotations

from pathlib import Path
import struct
import zlib
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "资源/材质纹理"
SIZE = 512


def write_png_rgb(path: Path, rgb_u8: np.ndarray) -> None:
    h, w, c = rgb_u8.shape
    assert c == 3 and rgb_u8.dtype == np.uint8
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw.extend(rgb_u8[y].tobytes())
    compressed = zlib.compress(bytes(raw), level=9)

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", compressed) + chunk(b"IEND", b"")
    path.write_bytes(png)


def tileable_fbm(rng: np.random.Generator, size: int, octaves: list[tuple[int, float]], aniso_y: float = 1.0) -> np.ndarray:
    """Periodic 2D value-noise fBM via exact integer-grid bicubic/cosine interpolation."""
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    acc = np.zeros((size, size), dtype=np.float32)
    weight_sum = 0.0
    for freq, amp in octaves:
        fx = max(2, int(freq))
        fy = max(2, int(round(freq * aniso_y)))
        grid = rng.uniform(0.0, 1.0, (fy, fx)).astype(np.float32)
        ux = xx * fx
        uy = yy * fy
        x0 = np.floor(ux).astype(np.int32) % fx
        y0 = np.floor(uy).astype(np.int32) % fy
        x1 = (x0 + 1) % fx
        y1 = (y0 + 1) % fy
        tx = ux - np.floor(ux)
        ty = uy - np.floor(uy)
        sx = tx * tx * (3.0 - 2.0 * tx)
        sy = ty * ty * (3.0 - 2.0 * ty)
        v00 = grid[y0, x0]
        v10 = grid[y0, x1]
        v01 = grid[y1, x0]
        v11 = grid[y1, x1]
        val = (v00 * (1.0 - sx) + v10 * sx) * (1.0 - sy) + (v01 * (1.0 - sx) + v11 * sx) * sy
        acc += val * amp
        weight_sum += amp
    return acc / max(weight_sum, 1e-6)


def make_limewash_plaster() -> np.ndarray:
    rng = np.random.default_rng(2026112201)
    # Soft hand-troweled stucco clouds + diagonal brush sweep + fine lime speckle
    cloud = tileable_fbm(rng, SIZE, [(4, 0.45), (8, 0.30), (16, 0.16), (32, 0.09)])
    trowel = tileable_fbm(rng, SIZE, [(6, 0.50), (14, 0.32), (28, 0.18)], aniso_y=0.45)
    fine = tileable_fbm(rng, SIZE, [(48, 0.55), (96, 0.45)])
    # Subtle warm/cool mineral wash centered around 0.955
    lum = 0.955 + (cloud - 0.5) * 0.11 + (trowel - 0.5) * 0.075 + (fine - 0.5) * 0.045
    warmth = (trowel - 0.5) * 0.022
    r = np.clip(lum + warmth, 0.78, 1.0)
    g = np.clip(lum + warmth * 0.35, 0.78, 1.0)
    b = np.clip(lum - warmth * 0.75, 0.76, 1.0)
    return np.rint(np.stack([r, g, b], axis=-1) * 255.0).astype(np.uint8)


def make_artisan_timber() -> np.ndarray:
    rng = np.random.default_rng(2026112202)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / float(SIZE)
    warp = tileable_fbm(rng, SIZE, [(3, 0.55), (6, 0.30), (12, 0.15)], aniso_y=0.35)
    # Fine natural timber growth lines + elongated wood fibers + subtle plank variation
    ring_phase = (xx * 26.0 + warp * 1.9) * 2.0 * np.pi
    rings = 0.5 + 0.35 * np.sin(ring_phase) + 0.15 * np.sin(ring_phase * 2.0 + 0.7)
    fibers = tileable_fbm(rng, SIZE, [(36, 0.45), (72, 0.35), (128, 0.20)], aniso_y=0.09)
    plank_id = np.floor(xx * 4.0).astype(np.int32)
    plank_tone = np.array([0.014, -0.012, 0.008, -0.010], dtype=np.float32)[plank_id]
    plank_seam = np.exp(-np.square(np.minimum(np.mod(xx * 4.0, 1.0), 1.0 - np.mod(xx * 4.0, 1.0)) / 0.009))
    lum = 0.945 + (rings - 0.5) * 0.085 + (fibers - 0.5) * 0.095 + plank_tone - plank_seam * 0.09
    warm = (rings - 0.5) * 0.024 + (fibers - 0.5) * 0.018
    r = np.clip(lum + warm, 0.72, 1.0)
    g = np.clip(lum + warm * 0.35, 0.70, 1.0)
    b = np.clip(lum - warm * 0.65, 0.67, 1.0)
    return np.rint(np.stack([r, g, b], axis=-1) * 255.0).astype(np.uint8)


def make_terracotta_glaze() -> np.ndarray:
    rng = np.random.default_rng(2026112203)
    kiln = tileable_fbm(rng, SIZE, [(5, 0.42), (10, 0.30), (22, 0.18), (44, 0.10)])
    grit = tileable_fbm(rng, SIZE, [(64, 0.6), (128, 0.4)])
    streak = tileable_fbm(rng, SIZE, [(12, 0.55), (24, 0.45)], aniso_y=2.2)
    lum = 0.95 + (kiln - 0.5) * 0.13 + (streak - 0.5) * 0.055 + (grit - 0.5) * 0.05
    fire = (kiln - 0.5) * 0.04
    r = np.clip(lum + fire, 0.74, 1.0)
    g = np.clip(lum + fire * 0.15, 0.72, 1.0)
    b = np.clip(lum - fire * 0.70, 0.70, 1.0)
    return np.rint(np.stack([r, g, b], axis=-1) * 255.0).astype(np.uint8)


def make_watercolor_parchment() -> np.ndarray:
    rng = np.random.default_rng(2026112204)
    cloud = tileable_fbm(rng, SIZE, [(3, 0.5), (7, 0.3), (15, 0.2)])
    weave_h = tileable_fbm(rng, SIZE, [(64, 0.65), (128, 0.35)], aniso_y=0.25)
    weave_v = tileable_fbm(rng, SIZE, [(64, 0.65), (128, 0.35)], aniso_y=4.0)
    tooth = (weave_h + weave_v) * 0.5
    # Warm ivory parchment base (#FBF6EA normalized)
    base_r, base_g, base_b = 0.984, 0.965, 0.918
    delta = (cloud - 0.5) * 0.036 + (tooth - 0.5) * 0.024
    r = np.clip(base_r + delta, 0.88, 1.0)
    g = np.clip(base_g + delta * 0.96, 0.86, 1.0)
    b = np.clip(base_b + delta * 0.88, 0.82, 0.98)
    return np.rint(np.stack([r, g, b], axis=-1) * 255.0).astype(np.uint8)


def make_carved_limestone() -> np.ndarray:
    """Warm hand-dressed ashlar limestone blocks with soft lime mortar beds."""
    rng = np.random.default_rng(2026112405)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / float(SIZE)
    rows = 8
    cols = 4
    row_id = np.floor(yy * rows).astype(np.int32)
    stagger = (row_id % 2).astype(np.float32) * 0.5
    u_block = np.mod(xx * cols + stagger, 1.0)
    v_block = np.mod(yy * rows, 1.0)
    col_id = np.floor(np.mod(xx * cols + stagger, cols)).astype(np.int32)
    # Per-block warm/cool mineral variation
    block_tones = rng.uniform(-0.042, 0.042, (rows, cols)).astype(np.float32)
    block_warm = rng.uniform(-0.016, 0.018, (rows, cols)).astype(np.float32)
    tone = block_tones[row_id % rows, col_id % cols]
    bwarm = block_warm[row_id % rows, col_id % cols]
    # Soft organic mortar joints with slight wobble
    wobble = (tileable_fbm(rng, SIZE, [(12, 0.6), (24, 0.4)]) - 0.5) * 0.016
    dh = np.minimum(v_block, 1.0 - v_block)
    dv = np.minimum(u_block, 1.0 - u_block)
    mortar_h = np.exp(-np.square(np.maximum(dh + wobble, 0.0) / 0.036))
    mortar_v = np.exp(-np.square(np.maximum(dv + wobble * 0.7, 0.0) / 0.022))
    mortar = np.clip(np.maximum(mortar_h, mortar_v), 0.0, 1.0)
    chisel = tileable_fbm(rng, SIZE, [(8, 0.35), (20, 0.35), (48, 0.20), (96, 0.10)])
    pores = tileable_fbm(rng, SIZE, [(64, 0.55), (128, 0.45)])
    lum = 0.948 + tone + (chisel - 0.5) * 0.095 + (pores - 0.5) * 0.055 - mortar * 0.095
    warm = bwarm + (chisel - 0.5) * 0.016 - mortar * 0.008
    r = np.clip(lum + warm, 0.72, 1.0)
    g = np.clip(lum + warm * 0.45, 0.72, 1.0)
    b = np.clip(lum - warm * 0.65, 0.70, 1.0)
    return np.rint(np.stack([r, g, b], axis=-1) * 255.0).astype(np.uint8)


def make_slate_stone() -> np.ndarray:
    """Layered mineral slate grain with subtle cool-warm cleaved strata."""
    rng = np.random.default_rng(2026112406)
    strata = tileable_fbm(rng, SIZE, [(6, 0.42), (14, 0.32), (32, 0.18), (64, 0.08)], aniso_y=2.4)
    mica = tileable_fbm(rng, SIZE, [(48, 0.5), (96, 0.5)])
    cloud = tileable_fbm(rng, SIZE, [(4, 0.6), (10, 0.4)])
    lum = 0.948 + (strata - 0.5) * 0.11 + (cloud - 0.5) * 0.065 + (mica - 0.5) * 0.045
    cool = (strata - 0.5) * 0.022
    r = np.clip(lum - cool * 0.55, 0.74, 1.0)
    g = np.clip(lum + cool * 0.10, 0.75, 1.0)
    b = np.clip(lum + cool * 0.75, 0.76, 1.0)
    return np.rint(np.stack([r, g, b], axis=-1) * 255.0).astype(np.uint8)


def make_cobble_paving() -> np.ndarray:
    """Tactile hand-dressed stone & mineral grain for roads, squares, and stone bridges."""
    rng = np.random.default_rng(2026112407)
    wear = tileable_fbm(rng, SIZE, [(5, 0.45), (12, 0.32), (26, 0.23)])
    grit = tileable_fbm(rng, SIZE, [(44, 0.52), (88, 0.32), (160, 0.16)])
    moss_speck = np.clip((tileable_fbm(rng, SIZE, [(10, 0.55), (24, 0.45)]) - 0.66) * 2.2, 0.0, 1.0)
    lum = 0.952 + (wear - 0.5) * 0.11 + (grit - 0.5) * 0.075
    warm = (wear - 0.5) * 0.022
    r = np.clip(lum + warm - moss_speck * 0.045, 0.74, 1.0)
    g = np.clip(lum + warm * 0.35 + moss_speck * 0.022, 0.74, 1.0)
    b = np.clip(lum - warm * 0.55 - moss_speck * 0.048, 0.72, 1.0)
    return np.rint(np.stack([r, g, b], axis=-1) * 255.0).astype(np.uint8)


def make_woven_linen() -> np.ndarray:
    """Warm hand-woven linen canvas for boat canopies, sails, and courtyard awnings."""
    rng = np.random.default_rng(2026112408)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / float(SIZE)
    warp = 0.5 + 0.5 * np.sin(xx * 96.0 * 2.0 * np.pi)
    weft = 0.5 + 0.5 * np.sin(yy * 96.0 * 2.0 * np.pi)
    weave = (warp * 0.52 + weft * 0.48) - 0.5
    slub = tileable_fbm(rng, SIZE, [(14, 0.5), (36, 0.5)], aniso_y=0.22) - 0.5
    drape = tileable_fbm(rng, SIZE, [(4, 0.6), (9, 0.4)]) - 0.5
    lum = 0.962 + weave * 0.055 + slub * 0.048 + drape * 0.045
    r = np.clip(lum + 0.012, 0.80, 1.0)
    g = np.clip(lum + 0.004, 0.79, 1.0)
    b = np.clip(lum - 0.018, 0.76, 1.0)
    return np.rint(np.stack([r, g, b], axis=-1) * 255.0).astype(np.uint8)


def make_antique_bronze() -> np.ndarray:
    """Brushed antique bronze & wrought iron with gentle verdigris patina."""
    rng = np.random.default_rng(2026112409)
    brush = tileable_fbm(rng, SIZE, [(12, 0.45), (32, 0.35), (72, 0.20)], aniso_y=0.14)
    patina = np.clip((tileable_fbm(rng, SIZE, [(6, 0.55), (14, 0.45)]) - 0.56) * 2.2, 0.0, 1.0)
    fine = tileable_fbm(rng, SIZE, [(48, 0.6), (96, 0.4)])
    lum = 0.935 + (brush - 0.5) * 0.11 + (fine - 0.5) * 0.055
    r = np.clip(lum + 0.020 - patina * 0.065, 0.70, 1.0)
    g = np.clip(lum + 0.008 + patina * 0.028, 0.72, 1.0)
    b = np.clip(lum - 0.024 + patina * 0.016, 0.68, 1.0)
    return np.rint(np.stack([r, g, b], axis=-1) * 255.0).astype(np.uint8)


def make_glazed_mosaic() -> np.ndarray:
    """Soft hand-painted courtyard stone & glazed mosaic plaza tiles."""
    rng = np.random.default_rng(2026112410)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / float(SIZE)
    grid_n = 8.0
    u = np.mod(xx * grid_n, 1.0)
    v = np.mod(yy * grid_n, 1.0)
    du = np.minimum(u, 1.0 - u)
    dv = np.minimum(v, 1.0 - v)
    grout = np.clip(np.maximum(np.exp(-np.square(du / 0.042)), np.exp(-np.square(dv / 0.042))), 0.0, 1.0)
    # Soft diamond rosette inlay in center of each tile
    diamond = np.abs(u - 0.5) + np.abs(v - 0.5)
    inlay = np.clip(1.0 - np.abs(diamond - 0.26) / 0.055, 0.0, 1.0)
    kiln = tileable_fbm(rng, SIZE, [(8, 0.45), (20, 0.35), (48, 0.20)])
    lum = 0.955 + (kiln - 0.5) * 0.085 - grout * 0.10 - inlay * 0.045
    r = np.clip(lum + 0.008 - inlay * 0.018, 0.72, 1.0)
    g = np.clip(lum + 0.004 + inlay * 0.012, 0.72, 1.0)
    b = np.clip(lum - 0.012 + inlay * 0.020, 0.70, 1.0)
    return np.rint(np.stack([r, g, b], axis=-1) * 255.0).astype(np.uint8)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    specs = [
        ("暖灰泥手绘墙面.png", make_limewash_plaster),
        ("手作木纹板材.png", make_artisan_timber),
        ("陶瓦微釉肌理.png", make_terracotta_glaze),
        ("羊皮水彩纸纹.png", make_watercolor_parchment),
        ("手凿暖石墙面.png", make_carved_limestone),
        ("青黛石板肌理.png", make_slate_stone),
        ("古道石砖铺装.png", make_cobble_paving),
        ("亚麻织布帐篷.png", make_woven_linen),
        ("锻铁古铜肌理.png", make_antique_bronze),
        ("彩釉花砖肌理.png", make_glazed_mosaic),
    ]
    for filename, builder in specs:
        img = builder()
        out_path = OUT_DIR / filename
        write_png_rgb(out_path, img)
        print(f"Generated {out_path.relative_to(ROOT)} ({out_path.stat().st_size // 1024} KB)")
    readme = OUT_DIR / "README.md"
    readme.write_text(
        "# 手作材质纹理资源包\n\n"
        "本目录存放由 `tools/generate_artisan_textures.py` 确定性生成的无缝平铺（512×512）手作肌理纹理：\n\n"
        "- `暖灰泥手绘墙面.png`：温润抹灰泥浆与水彩微粒肌理，供建筑灰泥墙面叠加手作层次。\n"
        "- `手作木纹板材.png`：温润年轮与木纤维纹理，供木构梁柱、栏杆、蓬船与码头木桩使用。\n"
        "- `陶瓦微釉肌理.png`：窑变陶土颗粒与微釉光泽起伏，供全时代屋瓦与陶砖细节使用。\n"
        "- `羊皮水彩纸纹.png`：暖象牙博物志纤维纸纹，供明信片与界面纸感叠加。\n"
        "- `手凿暖石墙面.png`：温润手凿灰石砌块与柔和石灰勾缝，供石砌墙基、拱廊与地标石构件使用。\n"
        "- `青黛石板肌理.png`：天然层理青石板与微云母光泽，供青石压顶、檐板与石阶使用。\n"
        "- `古道石砖铺装.png`：石砖微粒磨蚀与暖苔肌理，供街道铺装与石桥桥面叠加手作质感。\n"
        "- `亚麻织布帐篷.png`：手工经纬亚麻帆布肌理，供河湾蓬船风帆、篷顶与街屋遮阳篷使用。\n"
        "- `锻铁古铜肌理.png`：拉丝古铜与微铜绿包浆，供金属构件、屋脊风向标与地标铜件使用。\n"
        "- `彩釉花砖肌理.png`：手绘菱花石砖肌理，供庭院地标台基与广场石面使用。\n",
        encoding="utf-8",
    )


if __name__ == "__main__":
    main()
