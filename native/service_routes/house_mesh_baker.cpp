#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/aabb.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/basis.hpp>
#include <godot_cpp/variant/color.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/transform3d.hpp>
#include <godot_cpp/variant/vector2.hpp>
#include <godot_cpp/variant/vector2i.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <limits>
#include <unordered_map>
#include <vector>

using namespace godot;

namespace {
constexpr int kArrayVertex = 0;
constexpr int kArrayNormal = 1;
constexpr int kArrayColor = 3;
constexpr int kArrayTexUV = 4;
constexpr int kArrayIndex = 12;
constexpr int kArrayMax = 13;
constexpr float kPi = 3.14159265358979323846f;
constexpr float kTau = 6.28318530717958647692f;

static inline int32_t color_to_abgr32(const Color &c) {
    return (static_cast<int32_t>(c.r * 255.0f)) |
           (static_cast<int32_t>(c.g * 255.0f) << 8) |
           (static_cast<int32_t>(c.b * 255.0f) << 16) |
           (static_cast<int32_t>(c.a * 255.0f) << 24);
}

static inline Vector3 safe_normalized(const Vector3 &v, const Vector3 &fallback = Vector3(0.0f, 1.0f, 0.0f)) {
    const float len2 = v.length_squared();
    if (len2 > 1e-12f) {
        return v / std::sqrt(len2);
    }
    return fallback;
}
} // namespace

class CityHouseMeshBaker : public RefCounted {
    GDCLASS(CityHouseMeshBaker, RefCounted)

    struct Bucket {
        std::vector<Vector3> verts;
        std::vector<Vector3> norms;
        std::vector<Vector2> uvs;
        std::vector<Color> colors;
        std::vector<int32_t> indices;
        std::vector<int32_t> color_runs; // pairs: [count, abgr32]
        float min_y = std::numeric_limits<float>::infinity();
        float max_y = -std::numeric_limits<float>::infinity();

        inline void track_y(float y) {
            if (y < min_y) min_y = y;
            if (y > max_y) max_y = y;
        }

        inline void push_color_run(int32_t count, const Color &c) {
            if (count <= 0) return;
            const int32_t abgr = color_to_abgr32(c);
            if (!color_runs.empty() && color_runs.back() == abgr) {
                color_runs[color_runs.size() - 2] += count;
            } else {
                color_runs.push_back(count);
                color_runs.push_back(abgr);
            }
        }

        inline void reserve_more(size_t v_add, size_t i_add) {
            if (verts.capacity() < verts.size() + v_add) {
                const size_t nv = std::max(verts.size() + v_add, verts.capacity() * 2 + 64);
                verts.reserve(nv);
                norms.reserve(nv);
                uvs.reserve(nv);
                colors.reserve(nv);
            }
            if (indices.capacity() < indices.size() + i_add) {
                const size_t ni = std::max(indices.size() + i_add, indices.capacity() * 2 + 96);
                indices.reserve(ni);
            }
        }
    };

    std::unordered_map<int, Bucket> buckets_;
    std::vector<Vector3> res_verts_;
    std::vector<Vector3> res_norms_;
    std::vector<Vector2> res_uvs_;
    std::vector<Color> res_colors_;
    std::vector<int32_t> res_indices_;
    Vector3 res_min_ = Vector3(1e30f, 1e30f, 1e30f);
    Vector3 res_max_ = Vector3(-1e30f, -1e30f, -1e30f);

    Bucket &get_bucket(int bucket_id) {
        return buckets_[bucket_id];
    }

    static inline void emit_tri_idx(std::vector<int32_t> &indices, int32_t a, int32_t b, int32_t c, bool flip) {
        if (flip) {
            indices.push_back(a);
            indices.push_back(c);
            indices.push_back(b);
        } else {
            indices.push_back(a);
            indices.push_back(b);
            indices.push_back(c);
        }
    }

    inline void push_res_tri_internal(const Vector3 &a, const Vector3 &b, const Vector3 &c,
                                      int part, const Vector2 &uv0, const Vector2 &uv1, const Vector2 &uv2,
                                      float phase) {
        const Vector3 n = safe_normalized((c - a).cross(b - a));
        const Color col(static_cast<float>(part) / 8.0f, phase, 0.0f, 1.0f);
        const int32_t base = static_cast<int32_t>(res_verts_.size());
        const Vector3 pts[3] = {a, b, c};
        const Vector2 uvs[3] = {uv0, uv1, uv2};
        for (int i = 0; i < 3; ++i) {
            const Vector3 &p = pts[i];
            res_verts_.push_back(p);
            res_norms_.push_back(n);
            res_colors_.push_back(col);
            res_uvs_.push_back(uvs[i]);
            res_indices_.push_back(base + i);
            if (p.x < res_min_.x) res_min_.x = p.x;
            if (p.y < res_min_.y) res_min_.y = p.y;
            if (p.z < res_min_.z) res_min_.z = p.z;
            if (p.x > res_max_.x) res_max_.x = p.x;
            if (p.y > res_max_.y) res_max_.y = p.y;
            if (p.z > res_max_.z) res_max_.z = p.z;
        }
    }

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("clear"), &CityHouseMeshBaker::clear);
        ClassDB::bind_method(D_METHOD("add_box", "bucket", "transform", "size", "color"), &CityHouseMeshBaker::add_box);
        ClassDB::bind_method(D_METHOD("add_cylinder", "bucket", "transform", "bottom_r", "top_r", "height", "sides", "color"), &CityHouseMeshBaker::add_cylinder);
        ClassDB::bind_method(D_METHOD("add_sphere", "bucket", "transform", "scale", "radial_seg", "rings", "color"), &CityHouseMeshBaker::add_sphere);
        ClassDB::bind_method(D_METHOD("add_triangles", "bucket", "transform", "vertices", "uvs", "color", "reverse_winding"), &CityHouseMeshBaker::add_triangles);
        ClassDB::bind_method(D_METHOD("add_quad", "bucket", "transform", "a", "b", "c", "d", "color"), &CityHouseMeshBaker::add_quad);
        ClassDB::bind_method(D_METHOD("add_raw_indexed", "bucket", "transform", "vertices", "normals", "uvs", "indices", "color"), &CityHouseMeshBaker::add_raw_indexed);
        ClassDB::bind_method(D_METHOD("add_resonance_panel", "frame", "at", "size", "part", "phase"), &CityHouseMeshBaker::add_resonance_panel);
        ClassDB::bind_method(D_METHOD("add_resonance_diamond", "frame", "at", "size", "part", "phase"), &CityHouseMeshBaker::add_resonance_diamond);
        ClassDB::bind_method(D_METHOD("add_resonance_tri", "a", "b", "c", "part", "uv0", "uv1", "uv2", "phase"), &CityHouseMeshBaker::add_resonance_tri);
        ClassDB::bind_method(D_METHOD("add_resonance_attic_pane", "center", "side", "radius"), &CityHouseMeshBaker::add_resonance_attic_pane);
        ClassDB::bind_method(D_METHOD("bake"), &CityHouseMeshBaker::bake);
    }

public:
    void clear() {
        buckets_.clear();
        res_verts_.clear();
        res_norms_.clear();
        res_uvs_.clear();
        res_colors_.clear();
        res_indices_.clear();
        res_min_ = Vector3(1e30f, 1e30f, 1e30f);
        res_max_ = Vector3(-1e30f, -1e30f, -1e30f);
    }

    void add_box(int bucket_id, const Transform3D &xf, const Vector3 &size, const Color &color) {
        Bucket &b = get_bucket(bucket_id);
        b.reserve_more(24, 36);
        const float hx = size.x * 0.5f;
        const float hy = size.y * 0.5f;
        const float hz = size.z * 0.5f;
        const Basis nb = xf.basis.inverse().transposed();
        const bool flip = xf.basis.determinant() < 0.0f;

        struct Face {
            Vector3 p[4];
            Vector3 n;
        };
        const Face faces[6] = {
            // +Z
            {{Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz)}, Vector3(0, 0, 1)},
            // -Z
            {{Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz), Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz)}, Vector3(0, 0, -1)},
            // +X
            {{Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz)}, Vector3(1, 0, 0)},
            // -X
            {{Vector3(-hx, hy, -hz), Vector3(-hx, hy, hz), Vector3(-hx, -hy, hz), Vector3(-hx, -hy, -hz)}, Vector3(-1, 0, 0)},
            // +Y
            {{Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)}, Vector3(0, 1, 0)},
            // -Y
            {{Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz)}, Vector3(0, -1, 0)},
        };
        static const Vector2 uvs[4] = {Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)};

        for (int f = 0; f < 6; ++f) {
            const int32_t base = static_cast<int32_t>(b.verts.size());
            const Vector3 wn = safe_normalized(nb.xform(faces[f].n));
            for (int k = 0; k < 4; ++k) {
                const Vector3 wp = xf.xform(faces[f].p[k]);
                b.verts.push_back(wp);
                b.norms.push_back(wn);
                b.uvs.push_back(uvs[k]);
                b.colors.push_back(color);
                b.track_y(wp.y);
            }
            emit_tri_idx(b.indices, base + 0, base + 1, base + 2, flip);
            emit_tri_idx(b.indices, base + 0, base + 2, base + 3, flip);
        }
        b.push_color_run(24, color);
    }

    void add_cylinder(int bucket_id, const Transform3D &xf, double bottom_r, double top_r, double height, int sides, const Color &color) {
        if (sides < 3) sides = 3;
        Bucket &b = get_bucket(bucket_id);
        const float rb = static_cast<float>(bottom_r);
        const float rt = static_cast<float>(top_r);
        const float hh = static_cast<float>(height) * 0.5f;
        const bool has_top = rt > 1e-6f;
        const bool has_bot = rb > 1e-6f;
        const size_t est_v = static_cast<size_t>((sides + 1) * 2 + (has_top ? sides + 2 : 0) + (has_bot ? sides + 2 : 0));
        const size_t est_i = static_cast<size_t>(sides * 6 + (has_top ? sides * 3 : 0) + (has_bot ? sides * 3 : 0));
        b.reserve_more(est_v, est_i);

        const Basis nb = xf.basis.inverse().transposed();
        const bool flip = xf.basis.determinant() < 0.0f;
        const int32_t vstart = static_cast<int32_t>(b.verts.size());

        const float slope_y = (rb - rt);
        const float slope_r = static_cast<float>(height);
        const float slen = std::sqrt(slope_y * slope_y + slope_r * slope_r);
        const float ny = (slen > 1e-6f) ? (slope_y / slen) : 0.0f;
        const float nr = (slen > 1e-6f) ? (slope_r / slen) : 1.0f;

        // Side ring: top then bottom per column
        const int32_t side_base = static_cast<int32_t>(b.verts.size());
        for (int i = 0; i <= sides; ++i) {
            const float u = static_cast<float>(i) / static_cast<float>(sides);
            const float a = kTau * u;
            const float sa = std::sin(a);
            const float ca = std::cos(a);
            const Vector3 ln(sa * nr, ny, ca * nr);
            const Vector3 wn = safe_normalized(nb.xform(ln));
            const Vector3 pt = xf.xform(Vector3(sa * rt, hh, ca * rt));
            const Vector3 pb = xf.xform(Vector3(sa * rb, -hh, ca * rb));
            b.verts.push_back(pt);
            b.norms.push_back(wn);
            b.uvs.push_back(Vector2(u, 0.0f));
            b.colors.push_back(color);
            b.track_y(pt.y);

            b.verts.push_back(pb);
            b.norms.push_back(wn);
            b.uvs.push_back(Vector2(u, 1.0f));
            b.colors.push_back(color);
            b.track_y(pb.y);
        }
        for (int i = 0; i < sides; ++i) {
            const int32_t t0 = side_base + i * 2;
            const int32_t b0 = t0 + 1;
            const int32_t t1 = t0 + 2;
            const int32_t b1 = t0 + 3;
            emit_tri_idx(b.indices, t0, t1, b1, flip);
            emit_tri_idx(b.indices, t0, b1, b0, flip);
        }

        if (has_top) {
            const int32_t c_idx = static_cast<int32_t>(b.verts.size());
            const Vector3 wn = safe_normalized(nb.xform(Vector3(0, 1, 0)));
            const Vector3 pc = xf.xform(Vector3(0, hh, 0));
            b.verts.push_back(pc);
            b.norms.push_back(wn);
            b.uvs.push_back(Vector2(0.5f, 0.5f));
            b.colors.push_back(color);
            b.track_y(pc.y);
            for (int i = 0; i <= sides; ++i) {
                const float a = kTau * static_cast<float>(i) / static_cast<float>(sides);
                const float sa = std::sin(a);
                const float ca = std::cos(a);
                const Vector3 p = xf.xform(Vector3(sa * rt, hh, ca * rt));
                b.verts.push_back(p);
                b.norms.push_back(wn);
                b.uvs.push_back(Vector2(0.5f + sa * 0.5f, 0.5f + ca * 0.5f));
                b.colors.push_back(color);
                b.track_y(p.y);
            }
            for (int i = 0; i < sides; ++i) {
                emit_tri_idx(b.indices, c_idx, c_idx + 1 + i + 1, c_idx + 1 + i, flip);
            }
        }

        if (has_bot) {
            const int32_t c_idx = static_cast<int32_t>(b.verts.size());
            const Vector3 wn = safe_normalized(nb.xform(Vector3(0, -1, 0)));
            const Vector3 pc = xf.xform(Vector3(0, -hh, 0));
            b.verts.push_back(pc);
            b.norms.push_back(wn);
            b.uvs.push_back(Vector2(0.5f, 0.5f));
            b.colors.push_back(color);
            b.track_y(pc.y);
            for (int i = 0; i <= sides; ++i) {
                const float a = kTau * static_cast<float>(i) / static_cast<float>(sides);
                const float sa = std::sin(a);
                const float ca = std::cos(a);
                const Vector3 p = xf.xform(Vector3(sa * rb, -hh, ca * rb));
                b.verts.push_back(p);
                b.norms.push_back(wn);
                b.uvs.push_back(Vector2(0.5f + sa * 0.5f, 0.5f + ca * 0.5f));
                b.colors.push_back(color);
                b.track_y(p.y);
            }
            for (int i = 0; i < sides; ++i) {
                emit_tri_idx(b.indices, c_idx, c_idx + 1 + i, c_idx + 1 + i + 1, flip);
            }
        }

        b.push_color_run(static_cast<int32_t>(b.verts.size()) - vstart, color);
    }

    void add_sphere(int bucket_id, const Transform3D &xf, const Vector3 &scale, int radial_seg, int rings, const Color &color) {
        if (radial_seg < 4) radial_seg = 4;
        if (rings < 2) rings = 2;
        Bucket &b = get_bucket(bucket_id);
        const int rows = rings + 1;
        const int cols = radial_seg + 1;
        b.reserve_more(static_cast<size_t>((rows + 1) * cols), static_cast<size_t>(rows * radial_seg * 6));
        const Transform3D sxf(xf.basis.scaled(scale), xf.origin);
        const Basis nb = sxf.basis.inverse().transposed();
        const bool flip = sxf.basis.determinant() < 0.0f;
        const int32_t base = static_cast<int32_t>(b.verts.size());

        for (int r = 0; r <= rows; ++r) {
            const float v = static_cast<float>(r) / static_cast<float>(rows);
            const float theta = kPi * v;
            const float st = std::sin(theta);
            const float ct = std::cos(theta);
            for (int s = 0; s <= radial_seg; ++s) {
                const float u = static_cast<float>(s) / static_cast<float>(radial_seg);
                const float phi = kTau * u;
                const Vector3 lp(st * std::sin(phi), ct, st * std::cos(phi));
                const Vector3 wp = sxf.xform(lp);
                const Vector3 wn = safe_normalized(nb.xform(lp));
                b.verts.push_back(wp);
                b.norms.push_back(wn);
                b.uvs.push_back(Vector2(u, v));
                b.colors.push_back(color);
                b.track_y(wp.y);
            }
        }
        for (int r = 0; r < rows; ++r) {
            for (int s = 0; s < radial_seg; ++s) {
                const int32_t a = base + r * cols + s;
                const int32_t d = a + cols;
                emit_tri_idx(b.indices, a, a + 1, d + 1, flip);
                emit_tri_idx(b.indices, a, d + 1, d, flip);
            }
        }
        b.push_color_run(static_cast<int32_t>(b.verts.size()) - base, color);
    }

    void add_triangles(int bucket_id, const Transform3D &xf, const PackedVector3Array &verts,
                       const PackedVector2Array &uvs, const Color &color, bool reverse_winding) {
        const int n = verts.size();
        if (n < 3) return;
        const int tri_verts = (n / 3) * 3;
        Bucket &b = get_bucket(bucket_id);
        b.reserve_more(static_cast<size_t>(tri_verts), static_cast<size_t>(tri_verts));
        const bool has_uv = uvs.size() >= tri_verts;
        const bool flip = xf.basis.determinant() < 0.0f;
        const Vector3 *vp = verts.ptr();
        const Vector2 *up = has_uv ? uvs.ptr() : nullptr;
        const int32_t vstart = static_cast<int32_t>(b.verts.size());

        for (int i = 0; i < tri_verts; i += 3) {
            const int i0 = i;
            const int i1 = reverse_winding ? (i + 2) : (i + 1);
            const int i2 = reverse_winding ? (i + 1) : (i + 2);
            const Vector3 p0 = xf.xform(vp[i0]);
            const Vector3 p1 = xf.xform(vp[i1]);
            const Vector3 p2 = xf.xform(vp[i2]);
            Vector3 n = safe_normalized((p2 - p0).cross(p1 - p0));
            if (flip) n = -n;
            const int32_t base = static_cast<int32_t>(b.verts.size());
            b.verts.push_back(p0);
            b.verts.push_back(p1);
            b.verts.push_back(p2);
            b.norms.push_back(n);
            b.norms.push_back(n);
            b.norms.push_back(n);
            b.uvs.push_back(has_uv ? up[i0] : Vector2(0.0f, 0.0f));
            b.uvs.push_back(has_uv ? up[i1] : Vector2(0.0f, 0.0f));
            b.uvs.push_back(has_uv ? up[i2] : Vector2(0.0f, 0.0f));
            b.colors.push_back(color);
            b.colors.push_back(color);
            b.colors.push_back(color);
            b.track_y(p0.y);
            b.track_y(p1.y);
            b.track_y(p2.y);
            emit_tri_idx(b.indices, base, base + 1, base + 2, flip);
        }
        b.push_color_run(static_cast<int32_t>(b.verts.size()) - vstart, color);
    }

    void add_quad(int bucket_id, const Transform3D &xf, const Vector3 &a, const Vector3 &b_pt,
                  const Vector3 &c, const Vector3 &d, const Color &color) {
        Bucket &b = get_bucket(bucket_id);
        b.reserve_more(6, 6);
        const bool flip = xf.basis.determinant() < 0.0f;
        const Vector3 wa = xf.xform(a);
        const Vector3 wb = xf.xform(b_pt);
        const Vector3 wc = xf.xform(c);
        const Vector3 wd = xf.xform(d);
        // Match _quad -> _triangles([a,b,c, a,c,d]) which reverses each tri to (0, 2, 1).
        const Vector3 tris[2][3] = {{wa, wc, wb}, {wa, wd, wc}};
        const int32_t vstart = static_cast<int32_t>(b.verts.size());
        for (int t = 0; t < 2; ++t) {
            const Vector3 &p0 = tris[t][0];
            const Vector3 &p1 = tris[t][1];
            const Vector3 &p2 = tris[t][2];
            Vector3 n = safe_normalized((p2 - p0).cross(p1 - p0));
            if (flip) n = -n;
            const int32_t base = static_cast<int32_t>(b.verts.size());
            b.verts.push_back(p0);
            b.verts.push_back(p1);
            b.verts.push_back(p2);
            b.norms.push_back(n);
            b.norms.push_back(n);
            b.norms.push_back(n);
            b.uvs.push_back(Vector2(0, 0));
            b.uvs.push_back(Vector2(0, 0));
            b.uvs.push_back(Vector2(0, 0));
            b.colors.push_back(color);
            b.colors.push_back(color);
            b.colors.push_back(color);
            b.track_y(p0.y);
            b.track_y(p1.y);
            b.track_y(p2.y);
            emit_tri_idx(b.indices, base, base + 1, base + 2, flip);
        }
        b.push_color_run(static_cast<int32_t>(b.verts.size()) - vstart, color);
    }

    void add_raw_indexed(int bucket_id, const Transform3D &xf, const PackedVector3Array &verts,
                         const PackedVector3Array &norms, const PackedVector2Array &uvs,
                         const PackedInt32Array &indices, const Color &color) {
        const int vn = verts.size();
        if (vn <= 0) return;
        Bucket &b = get_bucket(bucket_id);
        const int in = indices.size();
        const size_t icount = in > 0 ? static_cast<size_t>(in) : static_cast<size_t>(vn);
        b.reserve_more(static_cast<size_t>(vn), icount);
        const Basis nb = xf.basis.inverse().transposed();
        const bool flip = xf.basis.determinant() < 0.0f;
        const bool has_norm = norms.size() == vn;
        const bool has_uv = uvs.size() == vn;
        const Vector3 *vp = verts.ptr();
        const Vector3 *np = has_norm ? norms.ptr() : nullptr;
        const Vector2 *up = has_uv ? uvs.ptr() : nullptr;
        const int32_t base = static_cast<int32_t>(b.verts.size());
        for (int i = 0; i < vn; ++i) {
            const Vector3 wp = xf.xform(vp[i]);
            b.verts.push_back(wp);
            b.norms.push_back(has_norm ? safe_normalized(nb.xform(np[i])) : Vector3(0, 1, 0));
            b.uvs.push_back(has_uv ? up[i] : Vector2(0, 0));
            b.colors.push_back(color);
            b.track_y(wp.y);
        }
        if (in > 0) {
            const int32_t *ip = indices.ptr();
            for (int i = 0; i + 2 < in; i += 3) {
                emit_tri_idx(b.indices, base + ip[i], base + ip[i + 1], base + ip[i + 2], flip);
            }
        } else {
            for (int i = 0; i + 2 < vn; i += 3) {
                emit_tri_idx(b.indices, base + i, base + i + 1, base + i + 2, flip);
            }
        }
        b.push_color_run(vn, color);
    }

    void add_resonance_panel(const Transform3D &frame, const Vector3 &at, const Vector2 &size_val, int part, double phase) {
        const Vector2 half = size_val * 0.5f;
        const Vector3 a = frame.xform(at + Vector3(-half.x, -half.y, 0.0f));
        const Vector3 b = frame.xform(at + Vector3(half.x, -half.y, 0.0f));
        const Vector3 c = frame.xform(at + Vector3(half.x, half.y, 0.0f));
        const Vector3 d = frame.xform(at + Vector3(-half.x, half.y, 0.0f));
        const float ph = static_cast<float>(phase);
        push_res_tri_internal(a, b, c, part, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), ph);
        push_res_tri_internal(a, c, d, part, Vector2(0, 1), Vector2(1, 0), Vector2(0, 0), ph);
    }

    void add_resonance_diamond(const Transform3D &frame, const Vector3 &at, const Vector2 &size_val, int part, double phase) {
        const Vector3 a = frame.xform(at + Vector3(-size_val.x, 0.0f, 0.0f));
        const Vector3 b = frame.xform(at + Vector3(0.0f, -size_val.y, 0.0f));
        const Vector3 c = frame.xform(at + Vector3(size_val.x, 0.0f, 0.0f));
        const Vector3 d = frame.xform(at + Vector3(0.0f, size_val.y, 0.0f));
        const float ph = static_cast<float>(phase);
        push_res_tri_internal(a, b, c, part, Vector2(0, 0), Vector2(0, 0), Vector2(0, 0), ph);
        push_res_tri_internal(a, c, d, part, Vector2(0, 0), Vector2(0, 0), Vector2(0, 0), ph);
    }

    void add_resonance_tri(const Vector3 &a, const Vector3 &b, const Vector3 &c, int part,
                           const Vector2 &uv0, const Vector2 &uv1, const Vector2 &uv2, double phase) {
        push_res_tri_internal(a, b, c, part, uv0, uv1, uv2, static_cast<float>(phase));
    }

    void add_resonance_attic_pane(const Vector3 &center, const Vector2i &side, double radius) {
        const Vector3 tangent(static_cast<float>(side.y), 0.0f, -static_cast<float>(side.x));
        const float r = static_cast<float>(radius);
        for (int q = 0; q < 4; ++q) {
            for (int seg = 0; seg < 5; ++seg) {
                const float a = static_cast<float>(q) * kPi * 0.5f + 0.10f + (kPi * 0.5f - 0.20f) * static_cast<float>(seg) / 5.0f;
                const float b = static_cast<float>(q) * kPi * 0.5f + 0.10f + (kPi * 0.5f - 0.20f) * static_cast<float>(seg + 1) / 5.0f;
                const Vector3 aa = center + (tangent * std::cos(a) + Vector3(0, 1, 0) * std::sin(a)) * r;
                const Vector3 bb = center + (tangent * std::cos(b) + Vector3(0, 1, 0) * std::sin(b)) * r;
                push_res_tri_internal(center, bb, aa, 0, Vector2(0, 0), Vector2(0, 0), Vector2(0, 0), 0.0f);
            }
        }
    }

    Dictionary bake() const {
        Dictionary out_buckets;
        std::vector<int> keys;
        keys.reserve(buckets_.size());
        for (const auto &kv : buckets_) {
            if (!kv.second.verts.empty()) keys.push_back(kv.first);
        }
        std::sort(keys.begin(), keys.end());

        for (int key : keys) {
            const Bucket &b = buckets_.at(key);
            const size_t vn = b.verts.size();
            const size_t in = b.indices.size();
            PackedVector3Array pv;
            PackedVector3Array pn;
            PackedVector2Array pu;
            PackedColorArray pc;
            PackedInt32Array pi;
            pv.resize(static_cast<int64_t>(vn));
            pn.resize(static_cast<int64_t>(vn));
            pu.resize(static_cast<int64_t>(vn));
            pc.resize(static_cast<int64_t>(vn));
            pi.resize(static_cast<int64_t>(in));
            if (vn > 0) {
                std::copy(b.verts.begin(), b.verts.end(), pv.ptrw());
                std::copy(b.norms.begin(), b.norms.end(), pn.ptrw());
                std::copy(b.uvs.begin(), b.uvs.end(), pu.ptrw());
                std::copy(b.colors.begin(), b.colors.end(), pc.ptrw());
            }
            if (in > 0) {
                std::copy(b.indices.begin(), b.indices.end(), pi.ptrw());
            }
            Array arrays;
            arrays.resize(kArrayMax);
            arrays[kArrayVertex] = pv;
            arrays[kArrayNormal] = pn;
            arrays[kArrayColor] = pc;
            arrays[kArrayTexUV] = pu;
            arrays[kArrayIndex] = pi;

            PackedInt32Array runs;
            runs.resize(static_cast<int64_t>(b.color_runs.size()));
            if (!b.color_runs.empty()) {
                std::copy(b.color_runs.begin(), b.color_runs.end(), runs.ptrw());
            }

            Dictionary entry;
            entry["arrays"] = arrays;
            entry["color_runs"] = runs;
            entry["min_y"] = b.min_y;
            entry["max_y"] = b.max_y;
            entry["vcount"] = static_cast<int64_t>(vn);
            entry["triangles"] = static_cast<int64_t>(in / 3);
            out_buckets[key] = entry;
        }

        Array res_arrays;
        AABB res_aabb;
        if (!res_verts_.empty()) {
            const size_t rvn = res_verts_.size();
            PackedVector3Array pv;
            PackedVector3Array pn;
            PackedVector2Array pu;
            PackedColorArray pc;
            PackedInt32Array pi;
            pv.resize(static_cast<int64_t>(rvn));
            pn.resize(static_cast<int64_t>(rvn));
            pu.resize(static_cast<int64_t>(rvn));
            pc.resize(static_cast<int64_t>(rvn));
            pi.resize(static_cast<int64_t>(rvn));
            std::copy(res_verts_.begin(), res_verts_.end(), pv.ptrw());
            std::copy(res_norms_.begin(), res_norms_.end(), pn.ptrw());
            std::copy(res_uvs_.begin(), res_uvs_.end(), pu.ptrw());
            std::copy(res_colors_.begin(), res_colors_.end(), pc.ptrw());
            std::copy(res_indices_.begin(), res_indices_.end(), pi.ptrw());
            res_arrays.resize(kArrayMax);
            res_arrays[kArrayVertex] = pv;
            res_arrays[kArrayNormal] = pn;
            res_arrays[kArrayColor] = pc;
            res_arrays[kArrayTexUV] = pu;
            res_arrays[kArrayIndex] = pi;
            res_aabb = AABB(res_min_, res_max_ - res_min_);
        }

        Dictionary result;
        result["buckets"] = out_buckets;
        result["resonance"] = res_arrays;
        result["resonance_aabb"] = res_aabb;
        return result;
    }
};

void register_house_mesh_baker() {
    ClassDB::register_class<CityHouseMeshBaker>();
}
