#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>

#include <algorithm>
#include <cmath>
#include <functional>
#include <limits>
#include <queue>
#include <utility>
#include <vector>

using namespace godot;

class CityServiceRoutes : public RefCounted {
    GDCLASS(CityServiceRoutes, RefCounted)
    struct Edge {
        int target;
        double cost;
        double length;
    };
    using Graph = std::vector<std::vector<Edge>>;

    static void append_tree(Array &trees, const Graph &graph, int root) {
        PackedInt32Array parent;
        parent.resize(graph.size());
        parent.fill(-1);
        auto *parents = parent.ptrw();
        PackedFloat64Array lengths;
        lengths.resize(graph.size());
        lengths.fill(std::numeric_limits<double>::infinity());
        double *walking = lengths.ptrw();
        walking[root] = 0.0;
        std::vector<double> best(graph.size(), std::numeric_limits<double>::infinity());
        using Step = std::pair<double, int>;
        std::priority_queue<Step, std::vector<Step>, std::greater<Step>> pending;
        best[root] = 0.0;
        parents[root] = root;
        pending.emplace(0.0, root);
        while (!pending.empty()) {
            const auto [cost, at] = pending.top();
            pending.pop();
            if (cost > best[at]) continue;
            for (const Edge &edge : graph[at]) {
                const double candidate = cost + edge.cost;
                if (candidate >= best[edge.target]) continue;
                best[edge.target] = candidate;
                parents[edge.target] = at;
                walking[edge.target] = walking[at] + edge.length;
                pending.emplace(candidate, edge.target);
            }
        }
        trees.append(parent);
        trees.append(lengths);
    }

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("prepare", "offsets", "targets", "costs", "lengths", "roots"), &CityServiceRoutes::prepare);
    }

public:
    Array prepare(const PackedInt32Array &offsets, const PackedInt32Array &targets,
                  const PackedFloat64Array &costs, const PackedFloat64Array &lengths,
                  const PackedInt32Array &roots) const {
        Array trees;
        if (offsets.size() < 2 || offsets[0] != 0 || targets.size() != costs.size() || targets.size() != lengths.size() ||
            offsets[offsets.size() - 1] != targets.size()) return {};
        const int count = offsets.size() - 1;
        Graph outgoing(count), incoming(count);
        for (int at = 0; at < count; ++at) {
            if (offsets[at] > offsets[at + 1] || offsets[at + 1] > targets.size()) return {};
            for (int e = offsets[at]; e < offsets[at + 1]; ++e) {
                int to = targets[e];
                if (to < 0 || to >= count || !std::isfinite(costs[e]) || costs[e] < 0) return {};
                if (!std::isfinite(lengths[e]) || lengths[e] < 0) return {};
                outgoing[at].push_back({to, costs[e], lengths[e]});
                incoming[to].push_back({at, costs[e], lengths[e]});
            }
        }
        for (int root : roots) {
            if (root < 0 || root >= count) return {};
            append_tree(trees, outgoing, root);
            append_tree(trees, incoming, root);
        }
        return trees;
    }
};

class CityTerrainProtection : public RefCounted {
    GDCLASS(CityTerrainProtection, RefCounted)

    static inline double smoothstep_d(double edge0, double edge1, double x) {
        if (edge0 == edge1) return x < edge0 ? 0.0 : 1.0;
        double t = (x - edge0) / (edge1 - edge0);
        if (t <= 0.0) return 0.0;
        if (t >= 1.0) return 1.0;
        return t * t * (3.0 - 2.0 * t);
    }

    static inline double seg_dist(double px, double py, double ax, double ay, double bx, double by) {
        // Match Godot Geometry2D::get_closest_point_to_segment(Vector2(px, py), Vector2(ax, ay), Vector2(bx, by))
        // Note Godot Vector2 uses 32-bit float in default single-precision builds!
        const float pxf = static_cast<float>(px);
        const float pyf = static_cast<float>(py);
        const float axf = static_cast<float>(ax);
        const float ayf = static_cast<float>(ay);
        const float bxf = static_cast<float>(bx);
        const float byf = static_cast<float>(by);
        const float vx = bxf - axf;
        const float vy = byf - ayf;
        const float l2 = vx * vx + vy * vy;
        float cx = axf, cy = ayf;
        if (l2 > 0.0f) {
            float t = ((pxf - axf) * vx + (pyf - ayf) * vy) / l2;
            if (t < 0.0f) t = 0.0f;
            else if (t > 1.0f) t = 1.0f;
            cx = axf + vx * t;
            cy = ayf + vy * t;
        }
        const float dx = pxf - cx;
        const float dy = pyf - cy;
        return static_cast<double>(std::sqrt(dx * dx + dy * dy));
    }

    static inline double influence_at(double ax, double ay, const double *buf, int o) {
        const double kind = buf[o];
        double distance = 0.0;
        if (kind == 1.0) {
            distance = seg_dist(ax, ay, buf[o + 1], buf[o + 2], buf[o + 3], buf[o + 4]) - buf[o + 6];
        } else if (kind == 0.0) {
            const float dx = static_cast<float>(std::max(std::max(buf[o + 1] - ax, ax - buf[o + 3]), 0.0));
            const float dy = static_cast<float>(std::max(std::max(buf[o + 2] - ay, ay - buf[o + 4]), 0.0));
            distance = static_cast<double>(std::sqrt(dx * dx + dy * dy));
        } else {
            // Oriented box: [1]=cx, [2]=cy, [3]=angle, [4]=hx, [5]=hy
            const float dx0 = static_cast<float>(ax) - static_cast<float>(buf[o + 1]);
            const float dy0 = static_cast<float>(ay) - static_cast<float>(buf[o + 2]);
            const float ang = static_cast<float>(buf[o + 3]);
            const float c = std::cos(ang);
            const float s = std::sin(ang);
            const float lx = dx0 * c - dy0 * s;
            const float ly = dx0 * s + dy0 * c;
            const float hx = static_cast<float>(buf[o + 4]);
            const float hy = static_cast<float>(buf[o + 5]);
            const float ex = std::max(std::max(-hx - lx, lx - hx), 0.0f);
            const float ey = std::max(std::max(-hy - ly, ly - hy), 0.0f);
            distance = static_cast<double>(std::sqrt(ex * ex + ey * ey));
        }
        return 1.0 - smoothstep_d(0.0, buf[o + 7], distance);
    }

    static inline double eval_height(double ax, double ay, double raw, double default_y,
                                     const double *act, int act_n,
                                     const double *core, int core_n,
                                     const double *leg, int leg_n,
                                     const double *nat, int nat_n) {
        constexpr int STRIDE = 10;
        double h = raw;
        double hard = 0.0;
        if (act_n > 0) {
            double weight = 0.0, strength = 0.0, target = 0.0;
            for (int o = 0; o < act_n; o += STRIDE) {
                const double amount = influence_at(ax, ay, act, o);
                if (amount > 0.0) {
                    weight += amount;
                    target += (act[o + 9] > 0.5 ? act[o + 8] : default_y) * amount;
                    if (amount > strength) strength = amount;
                }
            }
            if (weight > 0.0) h = h + (target / weight - h) * strength;
            hard = strength;
        }
        if (core_n > 0) {
            double weight = 0.0, strength = 0.0, target = 0.0;
            for (int o = 0; o < core_n; o += STRIDE) {
                const double amount = influence_at(ax, ay, core, o);
                if (amount > 0.0) {
                    weight += amount;
                    target += (core[o + 9] > 0.5 ? core[o + 8] : default_y) * amount;
                    if (amount > strength) strength = amount;
                }
            }
            if (weight > 0.0) h = h + (target / weight - h) * strength;
            hard = strength;
        } else {
            hard = 0.0;
        }
        if (leg_n > 0) {
            for (int o = 0; o < leg_n; o += STRIDE) {
                const double ty = leg[o + 8];
                if (ty < h) {
                    const double amount = influence_at(ax, ay, leg, o);
                    if (amount > 0.0) h = h + (ty - h) * amount;
                }
            }
        }
        if (nat_n == 0) return h;
        const double soft_scale = 1.0 - hard;
        if (soft_scale <= 0.0) return h;
        double result = h;
        for (int o = 0; o < nat_n; o += STRIDE) {
            const double ty = nat[o + 8];
            if (ty < result) {
                const double amount = influence_at(ax, ay, nat, o) * soft_scale;
                if (amount > 0.0) {
                    const double cand = h + (std::min(h, ty) - h) * amount;
                    if (cand < result) result = cand;
                }
            }
        }
        return result;
    }

protected:
    static void _bind_methods() {
        ClassDB::bind_method(
            D_METHOD("apply_bins", "raw_v", "raw_o", "origin_x", "origin_z", "step", "cols", "rows",
                     "span", "base_y", "bin_coords", "bin_ranges",
                     "act_all", "core_all", "leg_all", "nat_all", "water_segs"),
            &CityTerrainProtection::apply_bins);
    }

public:
    Array apply_bins(const PackedFloat32Array &raw_v, const PackedFloat32Array &raw_o,
                     double origin_x, double origin_z, double step, int cols, int rows,
                     double span, double base_y,
                     const PackedInt32Array &bin_coords, const PackedInt32Array &bin_ranges,
                     const PackedFloat64Array &act_all, const PackedFloat64Array &core_all,
                     const PackedFloat64Array &leg_all, const PackedFloat64Array &nat_all,
                     const PackedFloat64Array &water_segs) const {
        PackedFloat32Array vertices = raw_v;
        PackedFloat32Array offsets = raw_o;
        const int n_bins = bin_coords.size() / 2;
        if (n_bins <= 0 || bin_ranges.size() != n_bins * 8) {
            Array out;
            out.append(vertices);
            out.append(offsets);
            return out;
        }
        const float *rv = raw_v.ptr();
        const float *ro = raw_o.ptr();
        float *vp = vertices.ptrw();
        float *op = offsets.ptrw();
        const int *coords = bin_coords.ptr();
        const int *ranges = bin_ranges.ptr();
        const double *act_p = act_all.ptr();
        const double *core_p = core_all.ptr();
        const double *leg_p = leg_all.ptr();
        const double *nat_p = nat_all.ptr();
        const double *wsegs = water_segs.ptr();
        const int wseg_n = water_segs.size();

        for (int b = 0; b < n_bins; ++b) {
            const double cx = static_cast<double>(coords[b * 2]) * span;
            const double cz = static_cast<double>(coords[b * 2 + 1]) * span;
            const int x0 = std::max(0, static_cast<int>(std::ceil((cx - origin_x) / step)));
            const int z0 = std::max(0, static_cast<int>(std::ceil((cz - origin_z) / step)));
            const int x1 = std::min(cols, static_cast<int>(std::ceil((cx + span - origin_x) / step)));
            const int z1 = std::min(rows, static_cast<int>(std::ceil((cz + span - origin_z) / step)));
            const int roff = b * 8;
            const double *act = act_p + ranges[roff + 0];
            const int act_n = ranges[roff + 1];
            const double *core = core_p + ranges[roff + 2];
            const int core_n = ranges[roff + 3];
            const double *leg = leg_p + ranges[roff + 4];
            const int leg_n = ranges[roff + 5];
            const double *nat = nat_p + ranges[roff + 6];
            const int nat_n = ranges[roff + 7];

            for (int z = z0; z < z1; ++z) {
                const double az = origin_z + static_cast<double>(z) * step;
                const double rx = 3.0 + std::sin(az * 0.17) * 0.52;
                const int row_off = z * cols;
                for (int x = x0; x < x1; ++x) {
                    const int index = row_off + x;
                    const double ax = origin_x + static_cast<double>(x) * step;
                    const double raw = static_cast<double>(rv[index]);
                    double height = eval_height(ax, az, raw, base_y, act, act_n, core, core_n, leg, leg_n, nat, nat_n);
                    if (height != raw) {
                        if (height > raw) {
                            double clearance = std::abs(ax - rx) - 2.3;
                            for (int w = 0; w < wseg_n; w += 5) {
                                const double d = seg_dist(ax, az, wsegs[w], wsegs[w + 1], wsegs[w + 2], wsegs[w + 3]) - wsegs[w + 4];
                                if (d < clearance) clearance = d;
                            }
                            const double s = smoothstep_d(-0.05, 0.35, clearance);
                            height = raw + (height - raw) * s;
                        }
                        const float hf = static_cast<float>(height);
                        vp[index] = hf;
                        op[index] = static_cast<float>(static_cast<double>(ro[index]) + static_cast<double>(hf) - raw);
                    }
                }
            }
        }
        Array out;
        out.append(vertices);
        out.append(offsets);
        return out;
    }
};

void register_house_mesh_baker();
void register_road_geometry_kernel();

static void initialize(ModuleInitializationLevel level) {
    if (level == MODULE_INITIALIZATION_LEVEL_SCENE) {
        ClassDB::register_class<CityServiceRoutes>();
        ClassDB::register_class<CityTerrainProtection>();
        register_house_mesh_baker();
        register_road_geometry_kernel();
    }
}

extern "C" GDExtensionBool GDE_EXPORT city_routes_init(
        GDExtensionInterfaceGetProcAddress api, GDExtensionClassLibraryPtr library,
        GDExtensionInitialization *init) {
    GDExtensionBinding::InitObject binding(api, library, init);
    binding.register_initializer(initialize);
    binding.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
    return binding.init();
}
