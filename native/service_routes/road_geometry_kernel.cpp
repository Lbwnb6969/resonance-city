#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/color.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/rect2.hpp>
#include <godot_cpp/variant/vector2.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <limits>
#include <unordered_map>
#include <unordered_set>
#include <vector>

using namespace godot;

namespace {
constexpr int kArrayVertex = 0;
constexpr int kArrayNormal = 1;
constexpr int kArrayColor = 3;
constexpr int kArrayTexUV = 4;
constexpr int kArrayTexUV2 = 5;
constexpr int kArrayCustom0 = 6;
constexpr int kArrayCustom1 = 7;
constexpr int kArrayCustom2 = 8;
constexpr int kArrayIndex = 12;
constexpr int kArrayMax = 13;

static inline uint64_t pack_i32_pair(int32_t a, int32_t b) {
    return (static_cast<uint64_t>(static_cast<uint32_t>(a)) << 32) | static_cast<uint32_t>(b);
}

static inline uint64_t pack_f32_pair(float a, float b) {
    uint32_t ua = 0, ub = 0;
    if (a == 0.0f) a = 0.0f;
    if (b == 0.0f) b = 0.0f;
    std::memcpy(&ua, &a, sizeof(uint32_t));
    std::memcpy(&ub, &b, sizeof(uint32_t));
    return (static_cast<uint64_t>(ua) << 32) | ub;
}

static inline float smoothstep_f(float e0, float e1, float x) {
    if (e0 == e1) return x < e0 ? 0.0f : 1.0f;
    float t = (x - e0) / (e1 - e0);
    if (t <= 0.0f) return 0.0f;
    if (t >= 1.0f) return 1.0f;
    return t * t * (3.0f - 2.0f * t);
}

static inline float paving_weight_f(float arc, const Vector2 *spans, int span_n) {
    float w = 0.0f;
    for (int i = 0; i < span_n; ++i) {
        const float gap = std::max(0.0f, std::max(spans[i].x - arc, arc - spans[i].y));
        const float cand = 1.0f - smoothstep_f(0.0f, 1.25f, gap);
        if (cand > w) w = cand;
    }
    return w;
}

static inline bool seg_intersect_2d(const Vector2 &a, const Vector2 &b, const Vector2 &c, const Vector2 &d, Vector2 &out) {
    const Vector2 r = b - a;
    const Vector2 s = d - c;
    const float denom = r.x * s.y - r.y * s.x;
    if (std::abs(denom) <= 1e-12f) return false;
    const Vector2 ca = c - a;
    const float t = (ca.x * s.y - ca.y * s.x) / denom;
    const float u = (ca.x * r.y - ca.y * r.x) / denom;
    if (t >= -1e-6f && t <= 1.0f + 1e-6f && u >= -1e-6f && u <= 1.0f + 1e-6f) {
        const float tc = std::clamp(t, 0.0f, 1.0f);
        out = a + r * tc;
        return true;
    }
    return false;
}

static inline Vector2 closest_point_on_seg(const Vector2 &p, const Vector2 &a, const Vector2 &b) {
    const Vector2 ab = b - a;
    const float len2 = ab.x * ab.x + ab.y * ab.y;
    if (len2 <= 0.0f) return a;
    float t = ((p.x - a.x) * ab.x + (p.y - a.y) * ab.y) / len2;
    if (t < 0.0f) t = 0.0f;
    else if (t > 1.0f) t = 1.0f;
    return Vector2(a.x + ab.x * t, a.y + ab.y * t);
}

static inline float dist_sq_to_seg(float px, float py, float ax, float ay, float abx, float aby, float len2) {
    float dx = px - ax;
    float dy = py - ay;
    if (len2 > 0.0f) {
        const float t = (dx * abx + dy * aby) / len2;
        if (t > 0.0f) {
            if (t >= 1.0f) {
                dx -= abx;
                dy -= aby;
            } else {
                dx -= abx * t;
                dy -= aby * t;
            }
        }
    }
    return dx * dx + dy * dy;
}

static inline Vector3 safe_norm(const Vector3 &v) {
    const float l2 = v.length_squared();
    return l2 > 1e-12f ? (v / std::sqrt(l2)) : Vector3(0.0f, 1.0f, 0.0f);
}

static inline float sample_terrain(const float *tv, int cols, int rows, float ox, float oz, float step, float px, float pz) {
    float gx = (px - ox) / step;
    float gz = (pz - oz) / step;
    gx = std::clamp(gx, 0.0f, static_cast<float>(cols - 1));
    gz = std::clamp(gz, 0.0f, static_cast<float>(rows - 1));
    const int x = std::min(static_cast<int>(std::floor(gx)), cols - 2);
    const int z = std::min(static_cast<int>(std::floor(gz)), rows - 2);
    const float fx = gx - static_cast<float>(x);
    const float fz = gz - static_cast<float>(z);
    const float a = tv[z * cols + x];
    const float b = tv[z * cols + x + 1];
    const float c = tv[(z + 1) * cols + x + 1];
    const float d = tv[(z + 1) * cols + x];
    return (fz <= fx) ? (a + (b - a) * fx + (c - b) * fz) : (a + (c - d) * fx + (d - a) * fz);
}

static inline float water_clearance_at(float px, float pz, const double *wsegs, int wseg_n) {
    float best = std::abs(px - (3.0f + std::sin(pz * 0.17f) * 0.52f)) - 2.3f;
    for (int i = 0; i < wseg_n; i += 5) {
        const Vector2 cp = closest_point_on_seg(
            Vector2(px, pz),
            Vector2(static_cast<float>(wsegs[i]), static_cast<float>(wsegs[i + 1])),
            Vector2(static_cast<float>(wsegs[i + 2]), static_cast<float>(wsegs[i + 3])));
        const float d = std::hypot(px - cp.x, pz - cp.y) - static_cast<float>(wsegs[i + 4]);
        if (d < best) best = d;
    }
    return best;
}

static std::vector<Vector2> clip_poly_axis(const std::vector<Vector2> &pts, int axis, float border, float side) {
    std::vector<Vector2> out;
    if (pts.empty()) return out;
    out.reserve(pts.size() + 2);
    Vector2 prev = pts.back();
    float prev_val = (axis == 0) ? prev.x : prev.y;
    float prev_delta = (prev_val - border) * side;
    for (const Vector2 &cur : pts) {
        const float cur_val = (axis == 0) ? cur.x : cur.y;
        const float delta = (cur_val - border) * side;
        if ((prev_delta < 0.0f && delta > 0.0f) || (prev_delta > 0.0f && delta < 0.0f)) {
            Vector2 s = prev;
            Vector2 e = cur;
            float sv = prev_val;
            float ev = cur_val;
            if (sv > ev) {
                std::swap(s, e);
                std::swap(sv, ev);
            }
            const float t = (border - sv) / (ev - sv);
            Vector2 cross = s.lerp(e, t);
            if (axis == 0) cross.x = border;
            else cross.y = border;
            out.push_back(cross);
        }
        if (delta >= 0.0f) out.push_back(cur);
        prev = cur;
        prev_val = cur_val;
        prev_delta = delta;
    }
    return out;
}

static void emit_fan_3d(const std::vector<Vector2> &poly, std::vector<Vector3> &out) {
    const size_t n = poly.size();
    if (n < 3) return;
    const Vector2 a = poly[0];
    for (size_t i = 1; i + 1 < n; ++i) {
        const Vector2 b = poly[i];
        const Vector2 c = poly[i + 1];
        const float cr = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
        if (std::abs(cr) > 1e-6f) {
            out.emplace_back(a.x, 0.0f, a.y);
            out.emplace_back(b.x, 0.0f, b.y);
            out.emplace_back(c.x, 0.0f, c.y);
        }
    }
}

static void tessellate_convex_2d(const std::vector<Vector2> &pts, float cell, std::vector<Vector3> &out) {
    if (pts.size() < 3) return;
    float low_y = std::numeric_limits<float>::infinity();
    float high_y = -std::numeric_limits<float>::infinity();
    for (const Vector2 &p : pts) {
        if (p.y < low_y) low_y = p.y;
        if (p.y > high_y) high_y = p.y;
    }
    const int r0 = static_cast<int>(std::floor(low_y / cell));
    const int r1 = static_cast<int>(std::ceil(high_y / cell)) - 1;
    for (int row = r0; row <= r1; ++row) {
        std::vector<Vector2> strip = (r0 == r1) ? pts : clip_poly_axis(clip_poly_axis(pts, 1, row * cell, 1.0f), 1, (row + 1) * cell, -1.0f);
        if (strip.size() < 3) continue;
        float low_x = std::numeric_limits<float>::infinity();
        float high_x = -std::numeric_limits<float>::infinity();
        for (const Vector2 &p : strip) {
            if (p.x < low_x) low_x = p.x;
            if (p.x > high_x) high_x = p.x;
        }
        const int c0 = static_cast<int>(std::floor(low_x / cell));
        const int c1 = static_cast<int>(std::ceil(high_x / cell)) - 1;
        for (int col = c0; col <= c1; ++col) {
            std::vector<Vector2> part = (c0 == c1) ? strip : clip_poly_axis(clip_poly_axis(strip, 0, col * cell, 1.0f), 0, (col + 1) * cell, -1.0f);
            emit_fan_3d(part, out);
        }
    }
}

static inline float snap_0001(float v) {
    return std::round(v * 10000.0f) * 0.0001f;
}

static void build_indexed_smooth_mesh(const Vector3 *tri_verts, int tri_vert_count, bool reverse_winding,
                                      bool build_collision, Array &out_arrays, PackedVector3Array &out_collision) {
    const int n = (tri_vert_count / 3) * 3;
    if (n <= 0) return;

    struct VKey {
        uint32_t x, y, z;
        bool operator==(const VKey &o) const { return x == o.x && y == o.y && z == o.z; }
    };
    struct VKeyHash {
        size_t operator()(const VKey &k) const {
            size_t h = k.x;
            h = h * 1099511628211ULL ^ k.y;
            h = h * 1099511628211ULL ^ k.z;
            return h;
        }
    };
    auto make_key = [](const Vector3 &v) -> VKey {
        float fx = v.x == 0.0f ? 0.0f : v.x;
        float fy = v.y == 0.0f ? 0.0f : v.y;
        float fz = v.z == 0.0f ? 0.0f : v.z;
        VKey k;
        std::memcpy(&k.x, &fx, 4);
        std::memcpy(&k.y, &fy, 4);
        std::memcpy(&k.z, &fz, 4);
        return k;
    };

    std::unordered_map<VKey, int32_t, VKeyHash> vmap;
    vmap.reserve(static_cast<size_t>(n / 2 + 16));
    std::vector<Vector3> verts;
    std::vector<Vector3> norms;
    std::vector<int32_t> indices;
    verts.reserve(static_cast<size_t>(n / 2 + 16));
    norms.reserve(static_cast<size_t>(n / 2 + 16));
    indices.reserve(static_cast<size_t>(n));

    auto get_idx = [&](const Vector3 &p) -> int32_t {
        const VKey k = make_key(p);
        auto it = vmap.find(k);
        if (it != vmap.end()) return it->second;
        const int32_t idx = static_cast<int32_t>(verts.size());
        vmap.emplace(k, idx);
        verts.push_back(p);
        norms.emplace_back(0.0f, 0.0f, 0.0f);
        return idx;
    };

    for (int i = 0; i < n; i += 3) {
        const Vector3 &p0 = tri_verts[i];
        const Vector3 &p1 = reverse_winding ? tri_verts[i + 2] : tri_verts[i + 1];
        const Vector3 &p2 = reverse_winding ? tri_verts[i + 1] : tri_verts[i + 2];
        const Vector3 fn = (p2 - p0).cross(p1 - p0);
        const int32_t i0 = get_idx(p0);
        const int32_t i1 = get_idx(p1);
        const int32_t i2 = get_idx(p2);
        norms[i0] += fn;
        norms[i1] += fn;
        norms[i2] += fn;
        indices.push_back(i0);
        indices.push_back(i1);
        indices.push_back(i2);
    }

    const size_t vn = verts.size();
    PackedVector3Array pv;
    PackedVector3Array pn;
    PackedInt32Array pi;
    pv.resize(static_cast<int64_t>(vn));
    pn.resize(static_cast<int64_t>(vn));
    pi.resize(static_cast<int64_t>(indices.size()));
    Vector3 *pvw = pv.ptrw();
    Vector3 *pnw = pn.ptrw();
    for (size_t i = 0; i < vn; ++i) {
        pvw[i] = verts[i];
        pnw[i] = safe_norm(norms[i]);
    }
    std::copy(indices.begin(), indices.end(), pi.ptrw());

    out_arrays.resize(kArrayMax);
    out_arrays[kArrayVertex] = pv;
    out_arrays[kArrayNormal] = pn;
    out_arrays[kArrayIndex] = pi;

    if (build_collision) {
        out_collision.resize(static_cast<int64_t>(indices.size()));
        Vector3 *cw = out_collision.ptrw();
        for (size_t i = 0; i < indices.size(); ++i) {
            const Vector3 &v = verts[indices[i]];
            cw[i] = Vector3(snap_0001(v.x), snap_0001(v.y), snap_0001(v.z));
        }
    }
}
} // namespace

class CityRoadGeometryKernel : public RefCounted {
    GDCLASS(CityRoadGeometryKernel, RefCounted)

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("resample_and_offset", "points", "step", "width"), &CityRoadGeometryKernel::resample_and_offset);
        ClassDB::bind_method(D_METHOD("exposed_boundary", "groups", "weld"), &CityRoadGeometryKernel::exposed_boundary);
        ClassDB::bind_method(D_METHOD("scanline_union", "groups", "height", "subtract", "clip_to"), &CityRoadGeometryKernel::scanline_union);
        ClassDB::bind_method(D_METHOD("tessellate_cells", "vertices", "regions", "use_regions", "cell_size"), &CityRoadGeometryKernel::tessellate_cells);
        ClassDB::bind_method(D_METHOD("project_vertices_to_road", "vertices", "samples", "width", "bridge_spans", "stone_spans", "edge_segments", "edge_search", "center_search"), &CityRoadGeometryKernel::project_vertices_to_road);
        ClassDB::bind_method(D_METHOD("build_road_surface_arrays", "vertices", "vertex_unique_idx", "unique_query_idx", "query_heights", "unique_paving", "unique_uv", "material_code"), &CityRoadGeometryKernel::build_road_surface_arrays);
        ClassDB::bind_method(D_METHOD("build_soft_edge_arrays", "vertices", "vertex_unique_idx", "unique_query_idx", "query_heights", "unique_paving", "unique_edge_col", "tri_mid_edge_col"), &CityRoadGeometryKernel::build_soft_edge_arrays);
        ClassDB::bind_method(D_METHOD("build_shore_road_bed", "road_verts", "road_indices", "road_width", "terrain_verts", "origin_x", "origin_z", "step", "cols", "rows", "water_segs"), &CityRoadGeometryKernel::build_shore_road_bed);
        ClassDB::bind_method(D_METHOD("build_triangle_mesh", "faces", "build_collision"), &CityRoadGeometryKernel::build_triangle_mesh);
    }

public:
    Dictionary resample_and_offset(const PackedVector2Array &points, double step, double width) const {
        const int n = points.size();
        const float step_f = static_cast<float>(std::max(step, 0.01));
        std::vector<Vector2> samples;
        samples.reserve(static_cast<size_t>(n * 4));
        const Vector2 *pp = points.ptr();
        for (int i = 0; i < n; ++i) {
            const Vector2 at = pp[i];
            if (!std::isfinite(at.x) || !std::isfinite(at.y)) continue;
            if (samples.empty()) {
                samples.push_back(at);
            } else {
                const Vector2 from = samples.back();
                const float dist = from.distance_to(at);
                const int steps = std::max(1, static_cast<int>(std::ceil(dist / step_f)));
                for (int s = 1; s <= steps; ++s) {
                    const Vector2 pos = from.lerp(at, static_cast<float>(s) / static_cast<float>(steps));
                    if (samples.back().distance_to(pos) > 0.001f) {
                        samples.push_back(pos);
                    }
                }
            }
        }
        const size_t sn = samples.size();
        PackedVector2Array out_samples;
        PackedVector2Array out_offsets;
        out_samples.resize(static_cast<int64_t>(sn));
        out_offsets.resize(static_cast<int64_t>(sn));
        Vector2 *sw = out_samples.ptrw();
        Vector2 *ow = out_offsets.ptrw();
        const float half_w = static_cast<float>(width) * 0.5f;
        for (size_t i = 0; i < sn; ++i) {
            sw[i] = samples[i];
            Vector2 inc = (i > 0) ? (samples[i] - samples[i - 1]).normalized() : Vector2(0, 0);
            Vector2 out = (i + 1 < sn) ? (samples[i + 1] - samples[i]).normalized() : Vector2(0, 0);
            if (inc == Vector2(0, 0)) inc = out;
            if (out == Vector2(0, 0)) out = inc;
            Vector2 sum = (inc + out).normalized();
            Vector2 normal(-sum.y, sum.x);
            Vector2 out_orth(-out.y, out.x);
            if (normal == Vector2(0, 0)) normal = out_orth;
            const float factor = std::min(1.5f, 1.0f / std::max(0.1f, std::abs(normal.dot(out_orth))));
            ow[i] = normal * (half_w * factor);
        }
        Dictionary res;
        res["samples"] = out_samples;
        res["offsets"] = out_offsets;
        return res;
    }

    Dictionary exposed_boundary(const Array &groups, double weld_d) const {
        constexpr float kCell = 2.0f;
        const float weld = static_cast<float>(weld_d);
        const float weld2 = weld * weld;
        const int gcount = groups.size();

        struct Edge {
            Vector2 a, b;
            float min_x, min_y, max_x, max_y;
            int group, contour;
        };
        std::vector<Edge> edges;
        std::unordered_map<uint64_t, std::vector<int>> bins;
        std::vector<std::unordered_map<int, std::vector<std::pair<Vector2, Vector2>>>> scanlines(gcount);
        std::vector<std::vector<int>> eq_contours(gcount);
        std::vector<std::vector<PackedVector2Array>> gpolys(gcount);

        for (int g = 0; g < gcount; ++g) {
            Array contours = groups[g];
            const int cn = contours.size();
            gpolys[g].resize(cn);
            eq_contours[g].resize(cn);
            for (int c = 0; c < cn; ++c) {
                PackedVector2Array poly = contours[c];
                gpolys[g][c] = poly;
                int eq = c;
                for (int prev = 0; prev < c; ++prev) {
                    if (gpolys[g][prev] == poly) { eq = prev; break; }
                }
                eq_contours[g][c] = eq;
                const int pn = poly.size();
                const Vector2 *pp = poly.ptr();
                for (int i = 0; i < pn; ++i) {
                    const Vector2 a = pp[i];
                    const Vector2 b = pp[(i + 1) % pn];
                    const float lx = std::min(a.x, b.x);
                    const float ly = std::min(a.y, b.y);
                    const float hx = std::max(a.x, b.x);
                    const float hy = std::max(a.y, b.y);
                    const int idx = static_cast<int>(edges.size());
                    edges.push_back({a, b, lx, ly, hx, hy, g, c});
                    const int x0 = static_cast<int>(std::floor(lx / kCell));
                    const int x1 = static_cast<int>(std::floor(hx / kCell));
                    const int z0 = static_cast<int>(std::floor(ly / kCell));
                    const int z1 = static_cast<int>(std::floor(hy / kCell));
                    for (int z = z0; z <= z1; ++z) {
                        for (int x = x0; x <= x1; ++x) {
                            bins[pack_i32_pair(x, z)].push_back(idx);
                        }
                        if (a.y != b.y) {
                            scanlines[g][z].emplace_back(a, b);
                        }
                    }
                }
            }
        }

        auto inside_group = [&](const Vector2 &pt, int g) -> bool {
            const int z = static_cast<int>(std::floor(pt.y / kCell));
            auto it = scanlines[g].find(z);
            if (it == scanlines[g].end()) return false;
            bool covered = false;
            for (const auto &seg : it->second) {
                const Vector2 &a = seg.first;
                const Vector2 &b = seg.second;
                if ((a.y > pt.y) == (b.y > pt.y)) continue;
                const float cross_x = a.x + (pt.y - a.y) * (b.x - a.x) / (b.y - a.y);
                if (pt.x < cross_x) covered = !covered;
            }
            return covered;
        };

        auto key_pt = [](const Vector2 &at) -> uint64_t {
            return pack_i32_pair(static_cast<int32_t>(std::llround(at.x * 10000.0)),
                                 static_cast<int32_t>(std::llround(at.y * 10000.0)));
        };

        std::vector<std::pair<Vector2, Vector2>> segments;
        struct SegKey {
            uint64_t a, b;
            bool operator==(const SegKey &o) const { return a == o.a && b == o.b; }
        };
        struct SegKeyHash {
            size_t operator()(const SegKey &k) const { return std::hash<uint64_t>()(k.a) ^ (std::hash<uint64_t>()(k.b) * 0x9e3779b97f4a7c15ULL); }
        };
        std::unordered_set<SegKey, SegKeyHash> seen_segs;
        std::vector<int> visited(edges.size(), -1);
        std::vector<int> cand;
        std::vector<float> breaks;
        int visit_stamp = 0;

        for (int ei = 0; ei < static_cast<int>(edges.size()); ++ei) {
            const Edge &e = edges[ei];
            const Vector2 a = e.a;
            const Vector2 b = e.b;
            const Vector2 delta = b - a;
            const float len2 = delta.x * delta.x + delta.y * delta.y;
            if (len2 < 1e-8f) continue;
            const float len = std::sqrt(len2);
            const float bx0 = e.min_x - weld;
            const float by0 = e.min_y - weld;
            const float bx1 = e.max_x + weld;
            const float by1 = e.max_y + weld;
            const int x0 = static_cast<int>(std::floor(bx0 / kCell));
            const int x1 = static_cast<int>(std::floor(bx1 / kCell));
            const int z0 = static_cast<int>(std::floor(by0 / kCell));
            const int z1 = static_cast<int>(std::floor(by1 / kCell));

            ++visit_stamp;
            cand.clear();
            for (int z = z0; z <= z1; ++z) {
                for (int x = x0; x <= x1; ++x) {
                    auto bit = bins.find(pack_i32_pair(x, z));
                    if (bit == bins.end()) continue;
                    for (int idx : bit->second) {
                        if (visited[idx] != visit_stamp) {
                            visited[idx] = visit_stamp;
                            cand.push_back(idx);
                        }
                    }
                }
            }

            breaks.clear();
            breaks.push_back(0.0f);
            breaks.push_back(1.0f);
            const int own_eq = eq_contours[e.group][e.contour];
            for (int idx : cand) {
                const Edge &oe = edges[idx];
                if (oe.group == e.group && eq_contours[oe.group][oe.contour] == own_eq) continue;
                if (bx1 < oe.min_x || oe.max_x < bx0 || by1 < oe.min_y || oe.max_y < by0) continue;
                Vector2 cross;
                if (seg_intersect_2d(a, b, oe.a, oe.b, cross)) {
                    breaks.push_back(std::clamp((cross - a).dot(delta) / len2, 0.0f, 1.0f));
                } else if (std::abs(delta.x * (oe.b.y - oe.a.y) - delta.y * (oe.b.x - oe.a.x)) < 1e-5f) {
                    const Vector2 pts2[2] = {oe.a, oe.b};
                    for (const Vector2 &pt : pts2) {
                        const Vector2 cp = closest_point_on_seg(pt, a, b);
                        if (pt.distance_squared_to(cp) < weld2) {
                            breaks.push_back(std::clamp((pt - a).dot(delta) / len2, 0.0f, 1.0f));
                        }
                    }
                }
            }
            std::sort(breaks.begin(), breaks.end());
            const Vector2 normal = Vector2(-delta.y, delta.x) * (0.00005f / len);
            for (size_t p = 1; p < breaks.size(); ++p) {
                if ((breaks[p] - breaks[p - 1]) * len < 1e-6f) continue;
                const Vector2 mid = a + delta * ((breaks[p] + breaks[p - 1]) * 0.5f);
                bool left = false, right = false;
                const Vector2 mp = mid + normal;
                const Vector2 mm = mid - normal;
                for (int g = 0; g < gcount; ++g) {
                    if (!left) left = inside_group(mp, g);
                    if (!right) right = inside_group(mm, g);
                    if (left && right) break;
                }
                if (left == right) continue;
                Vector2 s = a + delta * breaks[p - 1];
                Vector2 f = a + delta * breaks[p];
                if (!left) std::swap(s, f);
                const SegKey sk{key_pt(s), key_pt(f)};
                if (seen_segs.insert(sk).second) {
                    segments.emplace_back(s, f);
                }
            }
        }

        // Weld endpoints within `weld`
        std::unordered_map<uint64_t, std::vector<Vector2>> wbins;
        std::unordered_set<uint64_t> exact;
        for (auto &seg : segments) {
            Vector2 *ends[2] = {&seg.first, &seg.second};
            for (int k = 0; k < 2; ++k) {
                Vector2 &at = *ends[k];
                const uint64_t ek = pack_f32_pair(at.x, at.y);
                if (exact.count(ek)) continue;
                const int32_t bx = static_cast<int32_t>(std::floor(at.x / weld));
                const int32_t by = static_cast<int32_t>(std::floor(at.y / weld));
                bool found = false;
                for (int dx = -1; dx <= 1 && !found; ++dx) {
                    for (int dy = -1; dy <= 1 && !found; ++dy) {
                        auto wit = wbins.find(pack_i32_pair(bx + dx, by + dy));
                        if (wit == wbins.end()) continue;
                        for (const Vector2 &cand_pt : wit->second) {
                            if (at.distance_squared_to(cand_pt) < weld2) {
                                at = cand_pt;
                                found = true;
                                break;
                            }
                        }
                    }
                }
                if (!found) {
                    exact.insert(ek);
                    wbins[pack_i32_pair(bx, by)].push_back(at);
                }
            }
        }

        // Chain contours
        std::unordered_map<uint64_t, std::vector<int>> starts;
        starts.reserve(segments.size());
        for (int i = 0; i < static_cast<int>(segments.size()); ++i) {
            starts[key_pt(segments[i].first)].push_back(i);
        }
        std::vector<uint8_t> used(segments.size(), 0);
        Array out_contours;
        for (int first = 0; first < static_cast<int>(segments.size()); ++first) {
            if (used[first]) continue;
            std::vector<Vector2> contour;
            int cur = first;
            const uint64_t initial = key_pt(segments[first].first);
            bool closed = false;
            while (!used[cur]) {
                used[cur] = 1;
                contour.push_back(segments[cur].first);
                const uint64_t fin = key_pt(segments[cur].second);
                if (fin == initial) { closed = true; break; }
                int next = -1;
                auto sit = starts.find(fin);
                if (sit != starts.end()) {
                    for (int cidx : sit->second) {
                        if (!used[cidx]) { next = cidx; break; }
                    }
                }
                if (next < 0) break;
                cur = next;
            }
            if (closed) {
                // Clean contour (matching SafeInstances.clean_contour)
                std::vector<Vector2> clean;
                clean.reserve(contour.size());
                for (const Vector2 &pt : contour) {
                    if (!std::isfinite(pt.x) || !std::isfinite(pt.y)) continue;
                    if (!clean.empty() && clean.back().distance_squared_to(pt) < 1e-8f) continue;
                    clean.push_back(pt);
                }
                while (clean.size() >= 2 && clean.front().distance_squared_to(clean.back()) < 1e-8f) {
                    clean.pop_back();
                }
                if (clean.size() >= 3) {
                    PackedVector2Array pc;
                    pc.resize(static_cast<int64_t>(clean.size()));
                    std::copy(clean.begin(), clean.end(), pc.ptrw());
                    out_contours.append(pc);
                }
            }
        }

        PackedVector2Array out_segs;
        out_segs.resize(static_cast<int64_t>(segments.size() * 2));
        Vector2 *sw = out_segs.ptrw();
        for (size_t i = 0; i < segments.size(); ++i) {
            sw[i * 2] = segments[i].first;
            sw[i * 2 + 1] = segments[i].second;
        }

        Dictionary res;
        res["segments"] = out_segs;
        res["contours"] = out_contours;
        return res;
    }

    PackedVector3Array scanline_union(const Array &groups, double height_d, const Array &subtract, const Array &clip_to) const {
        const float height = static_cast<float>(height_d);
        float low = std::numeric_limits<float>::infinity();
        float high = -std::numeric_limits<float>::infinity();
        const int gcount = groups.size();
        for (int g = 0; g < gcount; ++g) {
            Array contours = groups[g];
            for (int c = 0; c < contours.size(); ++c) {
                PackedVector2Array poly = contours[c];
                const Vector2 *pp = poly.ptr();
                for (int i = 0; i < poly.size(); ++i) {
                    if (pp[i].y < low) low = pp[i].y;
                    if (pp[i].y > high) high = pp[i].y;
                }
            }
        }
        const bool has_clip = !clip_to.is_empty();
        if (has_clip) {
            float cl = std::numeric_limits<float>::infinity();
            float ch = -std::numeric_limits<float>::infinity();
            for (int c = 0; c < clip_to.size(); ++c) {
                PackedVector2Array poly = clip_to[c];
                const Vector2 *pp = poly.ptr();
                for (int i = 0; i < poly.size(); ++i) {
                    if (pp[i].y < cl) cl = pp[i].y;
                    if (pp[i].y > ch) ch = pp[i].y;
                }
            }
            low = std::max(low, cl);
            high = std::min(high, ch);
        }
        if (low > high) return PackedVector3Array();

        struct SEdge {
            Vector2 a, b;
            float y0, y1, min_x, max_x, inv_dy;
            int order;
            int group;
        };
        const int total_inputs = gcount + subtract.size() + (has_clip ? 1 : 0);
        std::vector<std::vector<SEdge>> starts_by_group(total_inputs);
        std::vector<SEdge> all_edges;
        std::vector<float> levels;
        levels.push_back(low);
        levels.push_back(high);

        auto add_group = [&](const Array &contours, int gi) {
            std::vector<SEdge> &ge = starts_by_group[gi];
            int ord = 0;
            for (int c = 0; c < contours.size(); ++c) {
                PackedVector2Array poly = contours[c];
                const int pn = poly.size();
                const Vector2 *pp = poly.ptr();
                for (int i = 0; i < pn; ++i) {
                    const Vector2 a = pp[i];
                    const Vector2 b = pp[(i + 1) % pn];
                    if (a.y >= low && a.y <= high) levels.push_back(a.y);
                    const float dy = b.y - a.y;
                    if (std::abs(dy) > 1e-6f) {
                        const float ey0 = std::min(a.y, b.y);
                        const float ey1 = std::max(a.y, b.y);
                        if (ey1 >= low && ey0 <= high) {
                            SEdge e{a, b, ey0, ey1, std::min(a.x, b.x), std::max(a.x, b.x), (b.x - a.x) / dy, ord++, gi};
                            ge.push_back(e);
                            all_edges.push_back(e);
                        }
                    }
                }
            }
            std::sort(ge.begin(), ge.end(), [](const SEdge &x, const SEdge &y) { return x.y0 < y.y0; });
        };

        for (int g = 0; g < gcount; ++g) add_group(groups[g], g);
        for (int s = 0; s < subtract.size(); ++s) add_group(subtract[s], gcount + s);
        if (has_clip) add_group(clip_to, total_inputs - 1);

        // Collect cross-group edge intersection Y levels via 1m spatial grid
        if (total_inputs > 1 && all_edges.size() > 1) {
            std::unordered_map<uint64_t, std::vector<int>> cbins;
            const int en = static_cast<int>(all_edges.size());
            std::vector<int> lx(en), hx(en), ly(en), hy(en);
            for (int i = 0; i < en; ++i) {
                const SEdge &e = all_edges[i];
                lx[i] = static_cast<int>(std::floor(e.min_x - 1e-5f));
                hx[i] = static_cast<int>(std::floor(e.max_x + 1e-5f));
                ly[i] = static_cast<int>(std::floor(e.y0 - 1e-5f));
                hy[i] = static_cast<int>(std::floor(e.y1 + 1e-5f));
                for (int z = ly[i]; z <= hy[i]; ++z) {
                    for (int x = lx[i]; x <= hx[i]; ++x) {
                        cbins[pack_i32_pair(x, z)].push_back(i);
                    }
                }
            }
            std::vector<int> vis(en, -1);
            for (int i = 0; i < en; ++i) {
                const SEdge &le = all_edges[i];
                for (int z = ly[i]; z <= hy[i]; ++z) {
                    for (int x = lx[i]; x <= hx[i]; ++x) {
                        auto it = cbins.find(pack_i32_pair(x, z));
                        if (it == cbins.end()) continue;
                        for (int j : it->second) {
                            if (j <= i || vis[j] == i) continue;
                            vis[j] = i;
                            const SEdge &re = all_edges[j];
                            if (le.group == re.group || le.max_x < re.min_x || re.max_x < le.min_x || le.y1 < re.y0 || re.y1 < le.y0) continue;
                            Vector2 cross;
                            if (seg_intersect_2d(le.a, le.b, re.a, re.b, cross)) {
                                if (cross.y >= low && cross.y <= high) levels.push_back(cross.y);
                            }
                        }
                    }
                }
            }
        }

        std::sort(levels.begin(), levels.end());
        std::vector<float> unique;
        unique.reserve(levels.size());
        for (float lv : levels) {
            if (unique.empty() || lv - unique.back() > 1e-6f) unique.push_back(lv);
        }

        struct Cross { float xm, x0, x1; };
        struct Interval { Cross l, r; };

        std::vector<std::vector<SEdge>> active(total_inputs);
        std::vector<size_t> cursors(total_inputs, 0);
        std::vector<Cross> crossings;
        std::vector<Interval> intervals, excluded, clipping, joined, remaining, clipped;
        std::vector<Vector3> out_verts;
        out_verts.reserve(unique.size() * 12);

        auto append_tri = [&](const Vector2 &a, const Vector2 &b, const Vector2 &c) {
            const float w = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
            if (std::abs(w) < 1e-7f) return;
            const Vector3 v0(a.x, height, a.y);
            const Vector3 v1(b.x, height, b.y);
            const Vector3 v2(c.x, height, c.y);
            if (w > 0.0f) {
                out_verts.push_back(v0); out_verts.push_back(v2); out_verts.push_back(v1);
            } else {
                out_verts.push_back(v0); out_verts.push_back(v1); out_verts.push_back(v2);
            }
        };

        for (size_t idx = 0; idx + 1 < unique.size(); ++idx) {
            const float y0 = unique[idx];
            const float y1 = unique[idx + 1];
            if (y1 < low || y0 > high) continue;
            const float mid = (y0 + y1) * 0.5f;
            intervals.clear();
            excluded.clear();
            clipping.clear();

            for (int gi = 0; gi < total_inputs; ++gi) {
                const auto &starts = starts_by_group[gi];
                auto &act = active[gi];
                bool changed = false;
                while (cursors[gi] < starts.size() && starts[cursors[gi]].y0 < mid) {
                    act.push_back(starts[cursors[gi]++]);
                    changed = true;
                }
                for (int ei = static_cast<int>(act.size()) - 1; ei >= 0; --ei) {
                    if (act[ei].y1 <= mid) {
                        act.erase(act.begin() + ei);
                        changed = true;
                    }
                }
                if (changed) {
                    std::sort(act.begin(), act.end(), [](const SEdge &a, const SEdge &b) { return a.order < b.order; });
                }
                if (act.empty()) continue;
                crossings.clear();
                for (const SEdge &e : act) {
                    crossings.push_back({
                        e.a.x + (mid - e.a.y) * e.inv_dy,
                        e.a.x + (y0 - e.a.y) * e.inv_dy,
                        e.a.x + (y1 - e.a.y) * e.inv_dy
                    });
                }
                std::stable_sort(crossings.begin(), crossings.end(), [](const Cross &a, const Cross &b) { return a.xm < b.xm; });
                for (size_t p = 0; p + 1 < crossings.size(); p += 2) {
                    if (gi < gcount) intervals.push_back({crossings[p], crossings[p + 1]});
                    else if (has_clip && gi == total_inputs - 1) clipping.push_back({crossings[p], crossings[p + 1]});
                    else excluded.push_back({crossings[p], crossings[p + 1]});
                }
            }

            if (intervals.size() > 1) {
                std::stable_sort(intervals.begin(), intervals.end(), [](const Interval &a, const Interval &b) { return a.l.xm < b.l.xm; });
            }
            joined.clear();
            for (const Interval &iv : intervals) {
                if (joined.empty() || iv.l.xm > joined.back().r.xm + 1e-6f) {
                    joined.push_back(iv);
                } else if (iv.r.xm > joined.back().r.xm) {
                    joined.back().r = iv.r;
                }
            }
            for (const Interval &cut : excluded) {
                remaining.clear();
                for (const Interval &iv : joined) {
                    if (cut.r.xm <= iv.l.xm || cut.l.xm >= iv.r.xm) {
                        remaining.push_back(iv);
                        continue;
                    }
                    if (cut.l.xm > iv.l.xm) remaining.push_back({iv.l, cut.l});
                    if (cut.r.xm < iv.r.xm) remaining.push_back({cut.r, iv.r});
                }
                joined.swap(remaining);
            }
            if (has_clip) {
                clipped.clear();
                for (const Interval &iv : joined) {
                    for (const Interval &mask : clipping) {
                        const Cross &left = (iv.l.xm > mask.l.xm) ? iv.l : mask.l;
                        const Cross &right = (iv.r.xm < mask.r.xm) ? iv.r : mask.r;
                        if (left.xm < right.xm) clipped.push_back({left, right});
                    }
                }
                joined.swap(clipped);
            }
            for (const Interval &iv : joined) {
                const Vector2 a(iv.l.x0, y0);
                const Vector2 b(iv.r.x0, y0);
                const Vector2 c(iv.r.x1, y1);
                const Vector2 d(iv.l.x1, y1);
                append_tri(a, b, c);
                append_tri(a, c, d);
            }
        }

        PackedVector3Array res;
        res.resize(static_cast<int64_t>(out_verts.size()));
        if (!out_verts.empty()) std::copy(out_verts.begin(), out_verts.end(), res.ptrw());
        return res;
    }

    PackedVector3Array tessellate_cells(const PackedVector3Array &vertices, const Array &regions, bool use_regions, double cell_size) const {
        const float cell = static_cast<float>(cell_size);
        const int vn = vertices.size();
        const Vector3 *vp = vertices.ptr();
        std::vector<Vector3> out;
        out.reserve(static_cast<size_t>(vn * 2));

        std::vector<Rect2> snapped;
        if (use_regions) {
            if (regions.is_empty()) {
                PackedVector3Array flat;
                flat.resize(vn);
                Vector3 *fw = flat.ptrw();
                for (int i = 0; i < vn; ++i) fw[i] = Vector3(vp[i].x, 0.0f, vp[i].z);
                return flat;
            }
            snapped.reserve(regions.size());
            for (int i = 0; i < regions.size(); ++i) {
                const Rect2 r = regions[i];
                const float x0 = std::floor(r.position.x / cell) * cell;
                const float y0 = std::floor(r.position.y / cell) * cell;
                const float x1 = std::ceil((r.position.x + r.size.x) / cell) * cell;
                const float y1 = std::ceil((r.position.y + r.size.y) / cell) * cell;
                snapped.emplace_back(x0, y0, x1 - x0, y1 - y0);
            }
        }

        for (int i = 0; i + 2 < vn; i += 3) {
            const Vector3 &v0 = vp[i];
            const Vector3 &v1 = vp[i + 1];
            const Vector3 &v2 = vp[i + 2];
            std::vector<Vector2> pts = {Vector2(v0.x, v0.z), Vector2(v1.x, v1.z), Vector2(v2.x, v2.z)};
            if (!use_regions) {
                tessellate_convex_2d(pts, cell, out);
                continue;
            }
            const float min_x = std::min({v0.x, v1.x, v2.x});
            const float max_x = std::max({v0.x, v1.x, v2.x});
            const float min_z = std::min({v0.z, v1.z, v2.z});
            const float max_z = std::max({v0.z, v1.z, v2.z});
            bool hits = false;
            for (const Rect2 &r : snapped) {
                if (max_x > r.position.x && min_x < r.position.x + r.size.x && max_z > r.position.y && min_z < r.position.y + r.size.y) {
                    hits = true;
                    break;
                }
            }
            if (!hits) {
                out.emplace_back(v0.x, 0.0f, v0.z);
                out.emplace_back(v1.x, 0.0f, v1.z);
                out.emplace_back(v2.x, 0.0f, v2.z);
                continue;
            }
            std::vector<std::vector<Vector2>> outside = {pts};
            std::vector<std::vector<Vector2>> inside;
            for (const Rect2 &r : snapped) {
                std::vector<std::vector<Vector2>> next_outside;
                const float rx0 = r.position.x, rx1 = r.position.x + r.size.x;
                const float ry0 = r.position.y, ry1 = r.position.y + r.size.y;
                for (const auto &poly : outside) {
                    auto p_left = clip_poly_axis(poly, 0, rx0, -1.0f);
                    if (p_left.size() >= 3) next_outside.push_back(std::move(p_left));
                    auto rem = clip_poly_axis(poly, 0, rx0, 1.0f);
                    if (rem.size() < 3) continue;
                    auto p_right = clip_poly_axis(rem, 0, rx1, 1.0f);
                    if (p_right.size() >= 3) next_outside.push_back(std::move(p_right));
                    rem = clip_poly_axis(rem, 0, rx1, -1.0f);
                    if (rem.size() < 3) continue;
                    auto p_top = clip_poly_axis(rem, 1, ry0, -1.0f);
                    if (p_top.size() >= 3) next_outside.push_back(std::move(p_top));
                    rem = clip_poly_axis(rem, 1, ry0, 1.0f);
                    if (rem.size() < 3) continue;
                    auto p_bot = clip_poly_axis(rem, 1, ry1, 1.0f);
                    if (p_bot.size() >= 3) next_outside.push_back(std::move(p_bot));
                    auto p_in = clip_poly_axis(rem, 1, ry1, -1.0f);
                    if (p_in.size() >= 3) inside.push_back(std::move(p_in));
                }
                outside.swap(next_outside);
            }
            for (const auto &poly : outside) emit_fan_3d(poly, out);
            for (const auto &poly : inside) tessellate_convex_2d(poly, cell, out);
        }

        PackedVector3Array res;
        res.resize(static_cast<int64_t>(out.size()));
        if (!out.empty()) std::copy(out.begin(), out.end(), res.ptrw());
        return res;
    }

    Dictionary project_vertices_to_road(const PackedVector3Array &vertices, const PackedVector2Array &samples,
                                        double width, const PackedVector2Array &bridge_spans,
                                        const PackedVector2Array &stone_spans, const PackedVector2Array &edge_segments,
                                        double edge_search_d, double center_search_d) const {
        const int vn = vertices.size();
        const int sn = samples.size();
        const Vector3 *vp = vertices.ptr();
        const Vector2 *sp = samples.ptr();
        const Vector2 *bsp = bridge_spans.ptr();
        const int bsn = bridge_spans.size();
        const Vector2 *ssp = stone_spans.ptr();
        const int ssn = stone_spans.size();
        const bool has_edges = edge_segments.size() >= 2;
        const float edge_margin = static_cast<float>(edge_search_d);
        const float center_margin = static_cast<float>(center_search_d);

        struct CSeg {
            float ax, ay, abx, aby, len2, arc, nx, ny;
        };
        std::vector<CSeg> csegs;
        csegs.reserve(static_cast<size_t>(std::max(0, sn - 1)));
        std::unordered_map<uint64_t, std::vector<int>> cbins;
        float arc = 0.0f;
        for (int i = 0; i + 1 < sn; ++i) {
            const Vector2 a = sp[i];
            const Vector2 b = sp[i + 1];
            const Vector2 ab = b - a;
            const float len2 = ab.x * ab.x + ab.y * ab.y;
            const float seg_len = std::sqrt(len2);
            const Vector2 tang = (seg_len > 0.0f) ? (ab / seg_len) : Vector2(0, 0);
            const int idx = static_cast<int>(csegs.size());
            csegs.push_back({a.x, a.y, ab.x, ab.y, len2, arc, -tang.y, tang.x});
            arc += seg_len;
            const int x0 = static_cast<int>(std::floor(std::min(a.x, b.x) - center_margin));
            const int x1 = static_cast<int>(std::floor(std::max(a.x, b.x) + center_margin));
            const int z0 = static_cast<int>(std::floor(std::min(a.y, b.y) - center_margin));
            const int z1 = static_cast<int>(std::floor(std::max(a.y, b.y) + center_margin));
            for (int z = z0; z <= z1; ++z) {
                for (int x = x0; x <= x1; ++x) {
                    cbins[pack_i32_pair(x, z)].push_back(idx);
                }
            }
        }

        struct ESeg {
            float ax, ay, abx, aby, len2;
            Color col;
        };
        std::vector<ESeg> esegs;
        std::unordered_map<uint64_t, std::vector<int>> ebins;
        if (has_edges) {
            const int en = edge_segments.size() / 2;
            esegs.reserve(static_cast<size_t>(en));
            const Vector2 *ep = edge_segments.ptr();
            for (int i = 0; i < en; ++i) {
                const Vector2 a = ep[i * 2];
                const Vector2 b = ep[i * 2 + 1];
                const Vector2 ab = b - a;
                const float len2 = ab.x * ab.x + ab.y * ab.y;
                esegs.push_back({a.x, a.y, ab.x, ab.y, len2, Color(a.x, a.y, b.x, b.y)});
                const int x0 = static_cast<int>(std::floor(std::min(a.x, b.x) - edge_margin));
                const int x1 = static_cast<int>(std::floor(std::max(a.x, b.x) + edge_margin));
                const int z0 = static_cast<int>(std::floor(std::min(a.y, b.y) - edge_margin));
                const int z1 = static_cast<int>(std::floor(std::max(a.y, b.y) + edge_margin));
                for (int z = z0; z <= z1; ++z) {
                    for (int x = x0; x <= x1; ++x) {
                        ebins[pack_i32_pair(x, z)].push_back(i);
                    }
                }
            }
        }

        auto nearest_edge_col = [&](float px, float pz, const Color &fallback) -> Color {
            float best = std::numeric_limits<float>::infinity();
            Color res = fallback;
            const uint64_t bkey = pack_i32_pair(static_cast<int32_t>(std::floor(px)), static_cast<int32_t>(std::floor(pz)));
            auto it = ebins.find(bkey);
            if (it != ebins.end()) {
                for (int idx : it->second) {
                    const ESeg &s = esegs[idx];
                    const float d2 = dist_sq_to_seg(px, pz, s.ax, s.ay, s.abx, s.aby, s.len2);
                    if (d2 < best) { best = d2; res = s.col; }
                }
            } else {
                for (const ESeg &s : esegs) {
                    const float d2 = dist_sq_to_seg(px, pz, s.ax, s.ay, s.abx, s.aby, s.len2);
                    if (d2 < best) { best = d2; res = s.col; }
                }
            }
            return res;
        };

        std::unordered_map<uint64_t, int32_t> unique_map;
        unique_map.reserve(static_cast<size_t>(vn / 2 + 16));
        std::unordered_map<uint64_t, int32_t> query_map;
        query_map.reserve(static_cast<size_t>(vn / 4 + 16));

        PackedInt32Array v_u_idx;
        v_u_idx.resize(vn);
        int32_t *vuw = v_u_idx.ptrw();

        std::vector<Vector2> u_xz;
        std::vector<int32_t> u_qidx;
        std::vector<Vector2> u_paving;
        std::vector<Vector2> u_uv;
        std::vector<Color> u_edge_col;
        std::vector<Vector2> queries;

        const Vector2 fallback_pt = (sn > 0) ? sp[0] : Vector2(0, 0);

        for (int i = 0; i < vn; ++i) {
            const float px = vp[i].x;
            const float pz = vp[i].z;
            const uint64_t vk = pack_f32_pair(px, pz);
            auto vit = unique_map.find(vk);
            if (vit != unique_map.end()) {
                vuw[i] = vit->second;
                continue;
            }
            const int32_t uid = static_cast<int32_t>(u_xz.size());
            unique_map.emplace(vk, uid);
            vuw[i] = uid;
            u_xz.emplace_back(px, pz);

            Vector2 nearest = fallback_pt;
            float best_d2 = std::numeric_limits<float>::infinity();
            float best_arc = 0.0f;
            float best_across = 0.0f;

            const uint64_t bkey = pack_i32_pair(static_cast<int32_t>(std::floor(px)), static_cast<int32_t>(std::floor(pz)));
            auto cbit = cbins.find(bkey);
            auto eval_cseg = [&](const CSeg &s) {
                float cx, cz;
                if (s.len2 <= 0.0f) {
                    cx = s.ax; cz = s.ay;
                } else {
                    float t = ((px - s.ax) * s.abx + (pz - s.ay) * s.aby) / s.len2;
                    if (t < 0.0f) t = 0.0f;
                    else if (t > 1.0f) t = 1.0f;
                    cx = s.ax + s.abx * t;
                    cz = s.ay + s.aby * t;
                }
                const float dx = px - cx;
                const float dz = pz - cz;
                const float d2 = dx * dx + dz * dz;
                if (d2 < best_d2) {
                    best_d2 = d2;
                    nearest = Vector2(cx, cz);
                    best_arc = s.arc + std::hypot(cx - s.ax, cz - s.ay);
                    best_across = dx * s.nx + dz * s.ny;
                }
            };
            if (cbit != cbins.end()) {
                for (int idx : cbit->second) eval_cseg(csegs[idx]);
            } else {
                for (const CSeg &s : csegs) eval_cseg(s);
            }

            const uint64_t qk = pack_f32_pair(nearest.x, nearest.y);
            auto qit = query_map.find(qk);
            int32_t qid;
            if (qit != query_map.end()) {
                qid = qit->second;
            } else {
                qid = static_cast<int32_t>(queries.size());
                query_map.emplace(qk, qid);
                queries.push_back(nearest);
            }
            u_qidx.push_back(qid);
            const float bw = bsn > 0 ? paving_weight_f(best_arc, bsp, bsn) : 0.0f;
            const float sw = ssn > 0 ? paving_weight_f(best_arc, ssp, ssn) : 0.0f;
            u_paving.emplace_back(bw, sw);
            u_uv.emplace_back(best_arc, best_across);
            if (has_edges) {
                u_edge_col.push_back(nearest_edge_col(px, pz, Color(0, 0, 0, 1)));
            }
        }

        PackedColorArray tri_mid_col;
        if (has_edges && vn >= 3) {
            const int tn = vn / 3;
            tri_mid_col.resize(tn);
            Color *tw = tri_mid_col.ptrw();
            for (int t = 0; t < tn; ++t) {
                const int i = t * 3;
                const float mx = (vp[i].x + vp[i + 1].x + vp[i + 2].x) * (1.0f / 3.0f);
                const float mz = (vp[i].z + vp[i + 1].z + vp[i + 2].z) * (1.0f / 3.0f);
                tw[t] = nearest_edge_col(mx, mz, u_edge_col[vuw[i]]);
            }
        }

        PackedVector2Array out_uxz, out_q, out_paving, out_uv;
        PackedInt32Array out_uqidx;
        PackedColorArray out_ecol;
        out_uxz.resize(static_cast<int64_t>(u_xz.size()));
        out_uqidx.resize(static_cast<int64_t>(u_qidx.size()));
        out_paving.resize(static_cast<int64_t>(u_paving.size()));
        out_uv.resize(static_cast<int64_t>(u_uv.size()));
        out_q.resize(static_cast<int64_t>(queries.size()));
        if (!u_xz.empty()) {
            std::copy(u_xz.begin(), u_xz.end(), out_uxz.ptrw());
            std::copy(u_qidx.begin(), u_qidx.end(), out_uqidx.ptrw());
            std::copy(u_paving.begin(), u_paving.end(), out_paving.ptrw());
            std::copy(u_uv.begin(), u_uv.end(), out_uv.ptrw());
        }
        if (!queries.empty()) std::copy(queries.begin(), queries.end(), out_q.ptrw());
        if (!u_edge_col.empty()) {
            out_ecol.resize(static_cast<int64_t>(u_edge_col.size()));
            std::copy(u_edge_col.begin(), u_edge_col.end(), out_ecol.ptrw());
        }

        Dictionary res;
        res["vertex_unique_idx"] = v_u_idx;
        res["unique_xz"] = out_uxz;
        res["unique_queries"] = out_q;
        res["unique_query_idx"] = out_uqidx;
        res["unique_paving"] = out_paving;
        res["unique_uv"] = out_uv;
        res["unique_edge_col"] = out_ecol;
        res["tri_mid_edge_col"] = tri_mid_col;
        return res;
    }

    Array build_road_surface_arrays(const PackedVector3Array &vertices, const PackedInt32Array &v_u_idx,
                                    const PackedInt32Array &u_qidx, const PackedFloat32Array &q_heights,
                                    const PackedVector2Array &u_paving, const PackedVector2Array &u_uv,
                                    double material_code_d) const {
        const int vn = vertices.size();
        const int un = u_qidx.size();
        if (vn < 3 || un <= 0) return Array();
        const float mat_code = static_cast<float>(material_code_d);
        const Vector3 *vp = vertices.ptr();
        const int32_t *vup = v_u_idx.ptr();
        const int32_t *uqp = u_qidx.ptr();
        const float *qhp = q_heights.ptr();
        const Vector2 *upp = u_paving.ptr();
        const Vector2 *uvp = u_uv.ptr();

        PackedVector3Array pv;
        PackedVector3Array pn;
        PackedColorArray pc;
        PackedVector2Array pu;
        PackedInt32Array pi;
        pv.resize(un);
        pn.resize(un);
        pc.resize(un);
        pu.resize(un);
        const int tn = (vn / 3) * 3;
        pi.resize(tn);

        Vector3 *pvw = pv.ptrw();
        Vector3 *pnw = pn.ptrw();
        Color *pcw = pc.ptrw();
        Vector2 *puw = pu.ptrw();
        int32_t *piw = pi.ptrw();

        std::vector<uint8_t> init(un, 0);
        for (int i = 0; i < vn; ++i) {
            const int32_t u = vup[i];
            if (!init[u]) {
                init[u] = 1;
                pvw[u] = Vector3(vp[i].x, qhp[uqp[u]], vp[i].z);
                pnw[u] = Vector3(0, 0, 0);
                pcw[u] = Color(upp[u].x, upp[u].y, mat_code, 1.0f);
                puw[u] = uvp[u];
            }
        }
        // Winding (i, i+2, i+1) matches city_creation_renderer.gd line 2645
        for (int i = 0; i < tn; i += 3) {
            const int32_t i0 = vup[i];
            const int32_t i1 = vup[i + 2];
            const int32_t i2 = vup[i + 1];
            const Vector3 fn = (pvw[i2] - pvw[i0]).cross(pvw[i1] - pvw[i0]);
            pnw[i0] += fn;
            pnw[i1] += fn;
            pnw[i2] += fn;
            piw[i] = i0;
            piw[i + 1] = i1;
            piw[i + 2] = i2;
        }
        for (int u = 0; u < un; ++u) {
            pnw[u] = safe_norm(pnw[u]);
        }

        Array out;
        out.resize(kArrayMax);
        out[kArrayVertex] = pv;
        out[kArrayNormal] = pn;
        out[kArrayColor] = pc;
        out[kArrayTexUV] = pu;
        out[kArrayIndex] = pi;
        return out;
    }

    Dictionary build_soft_edge_arrays(const PackedVector3Array &vertices, const PackedInt32Array &v_u_idx,
                                      const PackedInt32Array &u_qidx, const PackedFloat32Array &q_heights,
                                      const PackedVector2Array &u_paving, const PackedColorArray &u_edge_col,
                                      const PackedColorArray &tri_mid_col) const {
        const int vn = (vertices.size() / 3) * 3;
        if (vn <= 0) {
            Dictionary stats;
            stats["triangles"] = 0;
            stats["vertices"] = 0;
            Dictionary res;
            res["arrays"] = Array();
            res["stats"] = stats;
            return res;
        }
        const Vector3 *vp = vertices.ptr();
        const int32_t *vup = v_u_idx.ptr();
        const int32_t *uqp = u_qidx.ptr();
        const float *qhp = q_heights.ptr();
        const Vector2 *upp = u_paving.ptr();
        const Color *ecp = u_edge_col.ptr();
        const Color *mcp = tri_mid_col.ptr();

        PackedVector3Array pv;
        PackedVector3Array pn;
        PackedColorArray pc;
        PackedVector2Array pu;
        PackedVector2Array pu2;
        PackedFloat32Array c0, c1, c2;
        PackedInt32Array pi;

        pv.resize(vn);
        pn.resize(vn);
        pc.resize(vn);
        pu.resize(vn);
        pu2.resize(vn);
        c0.resize(vn * 4);
        c1.resize(vn * 4);
        c2.resize(vn * 4);
        pi.resize(vn);

        Vector3 *pvw = pv.ptrw();
        Vector3 *pnw = pn.ptrw();
        Color *pcw = pc.ptrw();
        Vector2 *puw = pu.ptrw();
        Vector2 *pu2w = pu2.ptrw();
        float *c0w = c0.ptrw();
        float *c1w = c1.ptrw();
        float *c2w = c2.ptrw();
        int32_t *piw = pi.ptrw();

        for (int i = 0; i < vn; i += 3) {
            const int t = i / 3;
            const int32_t u0 = vup[i];
            const int32_t u1 = vup[i + 1];
            const int32_t u2 = vup[i + 2];
            const Color &e0 = ecp[u0];
            const Color &e1 = ecp[u1];
            const Color &e2 = ecp[u2];
            const Color &em = mcp[t];
            const Vector2 uv1(e0.r, e0.g);
            const Vector2 uv2(e0.b, e0.a);

            // Emit in order (0, 2, 1) matching path_edge._bake lines 160-162
            const int src_i[3] = {i, i + 2, i + 1};
            const int32_t src_u[3] = {u0, u2, u1};
            for (int k = 0; k < 3; ++k) {
                const int o = i + k;
                const int32_t u = src_u[k];
                const Vector3 &pt = vp[src_i[k]];
                pvw[o] = Vector3(pt.x, qhp[uqp[u]] + 0.001f, pt.z);
                pnw[o] = Vector3(0.0f, 1.0f, 0.0f);
                pcw[o] = Color(upp[u].x, 0.0f, 0.0f, 1.0f);
                puw[o] = uv1;
                pu2w[o] = uv2;
                const int o4 = o * 4;
                c0w[o4 + 0] = e1.r; c0w[o4 + 1] = e1.g; c0w[o4 + 2] = e1.b; c0w[o4 + 3] = e1.a;
                c1w[o4 + 0] = e2.r; c1w[o4 + 1] = e2.g; c1w[o4 + 2] = e2.b; c1w[o4 + 3] = e2.a;
                c2w[o4 + 0] = em.r; c2w[o4 + 1] = em.g; c2w[o4 + 2] = em.b; c2w[o4 + 3] = em.a;
                piw[o] = o;
            }
        }

        Array arrays;
        arrays.resize(kArrayMax);
        arrays[kArrayVertex] = pv;
        arrays[kArrayNormal] = pn;
        arrays[kArrayColor] = pc;
        arrays[kArrayTexUV] = pu;
        arrays[kArrayTexUV2] = pu2;
        arrays[kArrayCustom0] = c0;
        arrays[kArrayCustom1] = c1;
        arrays[kArrayCustom2] = c2;
        arrays[kArrayIndex] = pi;

        Dictionary stats;
        stats["triangles"] = vn / 3;
        stats["vertices"] = static_cast<int64_t>(u_qidx.size());
        Dictionary res;
        res["arrays"] = arrays;
        res["stats"] = stats;
        return res;
    }

    Dictionary build_shore_road_bed(const PackedVector3Array &road_verts, const PackedInt32Array &road_indices,
                                    double road_width_d, const PackedFloat32Array &terrain_verts,
                                    double origin_x_d, double origin_z_d, double step_d, int cols, int rows,
                                    const PackedFloat64Array &water_segs) const {
        constexpr float kBurial = 0.08f;
        constexpr float kReach = 1.1f;
        const float road_width = static_cast<float>(road_width_d);
        const float road_reach = road_width + kReach;
        const float ox = static_cast<float>(origin_x_d);
        const float oz = static_cast<float>(origin_z_d);
        const float step = static_cast<float>(step_d);
        const float *tv = terrain_verts.ptr();
        const double *ws = water_segs.ptr();
        const int wsn = water_segs.size();
        const bool no_waters = (wsn == 0);
        const float river_min_x = 0.18f - road_reach - step;
        const float river_max_x = 5.82f + road_reach + step;

        const int vn = road_verts.size();
        const Vector3 *vp = road_verts.ptr();
        const int in = road_indices.size();
        const int32_t *ip = in > 0 ? road_indices.ptr() : nullptr;
        const int tri_count = (in > 0 ? in : vn) / 3;

        std::unordered_map<uint64_t, float> cell_bottoms;
        auto cell_bottom = [&](int cx, int cz) -> float {
            const uint64_t k = pack_i32_pair(cx, cz);
            auto it = cell_bottoms.find(k);
            if (it != cell_bottoms.end()) return it->second;
            const float ax = ox + cx * step;
            const float az = oz + cz * step;
            float b = std::min({
                sample_terrain(tv, cols, rows, ox, oz, step, ax, az),
                sample_terrain(tv, cols, rows, ox, oz, step, ax + step, az),
                sample_terrain(tv, cols, rows, ox, oz, step, ax + step, az + step),
                sample_terrain(tv, cols, rows, ox, oz, step, ax, az + step)
            }) - kBurial;
            cell_bottoms.emplace(k, b);
            return b;
        };

        std::vector<Vector3> faces;
        faces.reserve(static_cast<size_t>(tri_count * 12));

        for (int t = 0; t < tri_count; ++t) {
            const int i0 = ip ? ip[t * 3] : (t * 3);
            const int i1 = ip ? ip[t * 3 + 1] : (t * 3 + 1);
            const int i2 = ip ? ip[t * 3 + 2] : (t * 3 + 2);
            const Vector3 s0 = vp[i0], s1 = vp[i1], s2 = vp[i2];
            const Vector2 p0(s0.x, s0.z), p1(s1.x, s1.z), p2(s2.x, s2.z);
            const float min_x = std::min({p0.x, p1.x, p2.x});
            const float max_x = std::max({p0.x, p1.x, p2.x});
            const float min_z = std::min({p0.y, p1.y, p2.y});
            const float max_z = std::max({p0.y, p1.y, p2.y});
            if (no_waters && (min_x >= river_max_x || max_x <= river_min_x)) continue;

            const float hx = (max_x - min_x) * 0.5f + step * 0.5f;
            const float hz = (max_z - min_z) * 0.5f + step * 0.5f;
            const float support_radius = std::hypot(hx, hz) * 1.01f;
            const float c_floor = water_clearance_at((min_x + max_x) * 0.5f, (min_z + max_z) * 0.5f, ws, wsn) - support_radius;
            if (c_floor >= road_reach) continue;
            const bool certified_dry = (c_floor >= 0.02f);

            const int lo_x = std::max(0, static_cast<int>(std::floor((min_x - ox) / step)));
            const int lo_z = std::max(0, static_cast<int>(std::floor((min_z - oz) / step)));
            const int hi_x = std::min(cols - 2, static_cast<int>(std::floor((max_x - ox) / step)));
            const int hi_z = std::min(rows - 2, static_cast<int>(std::floor((max_z - oz) / step)));

            float bottom = std::numeric_limits<float>::infinity();
            bool supported = false;
            bool dry = true;
            const Vector2 tri_pts[3] = {p0, p1, p2};
            for (int k = 0; k < 3; ++k) {
                bottom = std::min(bottom, sample_terrain(tv, cols, rows, ox, oz, step, tri_pts[k].x, tri_pts[k].y) - kBurial);
                const float cl = water_clearance_at(tri_pts[k].x, tri_pts[k].y, ws, wsn);
                dry = dry && (cl >= 0.02f);
                supported = supported || (cl < road_reach);
            }

            std::vector<Vector2> tri_vec = {p0, p1, p2};
            for (int cx = lo_x; cx <= hi_x; ++cx) {
                for (int cz = lo_z; cz <= hi_z; ++cz) {
                    bottom = std::min(bottom, cell_bottom(cx, cz));
                    if (supported && certified_dry) continue;
                    const float ax = ox + cx * step;
                    const float az = oz + cz * step;
                    auto clipped = clip_poly_axis(tri_vec, 0, ax, 1.0f);
                    if (clipped.size() < 3) continue;
                    clipped = clip_poly_axis(clipped, 0, ax + step, -1.0f);
                    if (clipped.size() < 3) continue;
                    clipped = clip_poly_axis(clipped, 1, az, 1.0f);
                    if (clipped.size() < 3) continue;
                    clipped = clip_poly_axis(clipped, 1, az + step, -1.0f);
                    if (clipped.size() < 3) continue;
                    if (!supported) {
                        supported = water_clearance_at(ax + step * 0.5f, az + step * 0.5f, ws, wsn) < road_reach;
                    }
                    if (dry) {
                        const size_t cn = clipped.size();
                        for (size_t j = 0; j < cn && dry; ++j) {
                            const Vector2 &ca = clipped[j];
                            const Vector2 &cb = clipped[(j + 1) % cn];
                            if (water_clearance_at(ca.x, ca.y, ws, wsn) < 0.02f) { dry = false; break; }
                            const Vector2 mid = (ca + cb) * 0.5f;
                            if (water_clearance_at(mid.x, mid.y, ws, wsn) < 0.02f) { dry = false; break; }
                        }
                    }
                }
            }
            if (!supported || !dry) continue;

            // Emit prism matching ShoreRoadBed._piece
            const Vector3 top[3] = {
                Vector3(s0.x, s0.y - 0.008f, s0.z),
                Vector3(s1.x, s1.y - 0.008f, s1.z),
                Vector3(s2.x, s2.y - 0.008f, s2.z)
            };
            const Vector3 cr = (top[1] - top[0]).cross(top[2] - top[0]);
            if (cr.y < 0.0f) {
                faces.push_back(top[0]); faces.push_back(top[2]); faces.push_back(top[1]);
            } else {
                faces.push_back(top[0]); faces.push_back(top[1]); faces.push_back(top[2]);
            }
            const float area2 = (p1.x - p0.x) * (p2.y - p0.y) - (p1.y - p0.y) * (p2.x - p0.x);
            // Godot Geometry2D.is_polygon_clockwise uses positive area in screen/Y-down coords:
            const bool clockwise = area2 > 0.0f;
            for (int k = 0; k < 3; ++k) {
                const Vector3 &a = top[k];
                const Vector3 &b = top[(k + 1) % 3];
                const Vector3 c(b.x, bottom, b.z);
                const Vector3 d(a.x, bottom, a.z);
                if (clockwise) {
                    faces.push_back(a); faces.push_back(d); faces.push_back(c);
                    faces.push_back(a); faces.push_back(c); faces.push_back(b);
                } else {
                    faces.push_back(a); faces.push_back(b); faces.push_back(c);
                    faces.push_back(a); faces.push_back(c); faces.push_back(d);
                }
            }
        }

        Array arrays;
        PackedVector3Array collision;
        if (!faces.empty()) {
            build_indexed_smooth_mesh(faces.data(), static_cast<int>(faces.size()), true, true, arrays, collision);
        }
        PackedVector3Array out_faces;
        out_faces.resize(static_cast<int64_t>(faces.size()));
        if (!faces.empty()) std::copy(faces.begin(), faces.end(), out_faces.ptrw());

        Dictionary res;
        res["faces"] = out_faces;
        res["triangles"] = static_cast<int64_t>(faces.size() / 3);
        res["arrays"] = arrays;
        res["collision"] = collision;
        return res;
    }

    Dictionary build_triangle_mesh(const PackedVector3Array &faces, bool build_collision) const {
        Array arrays;
        PackedVector3Array collision;
        if (faces.size() >= 3) {
            build_indexed_smooth_mesh(faces.ptr(), faces.size(), true, build_collision, arrays, collision);
        }
        Dictionary res;
        res["arrays"] = arrays;
        res["collision"] = collision;
        return res;
    }
};

void register_road_geometry_kernel() {
    ClassDB::register_class<CityRoadGeometryKernel>();
}
