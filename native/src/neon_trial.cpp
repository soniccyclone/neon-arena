#include "neon_trial.h"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <chrono>

using namespace godot;

namespace {
double now_usec() {
	return std::chrono::duration<double, std::micro>(std::chrono::steady_clock::now().time_since_epoch()).count();
}
const float SMALL = 1e-4f;

bool apart(const Vector3 &low, const Vector3 &high, const Vector3 &other_low, const Vector3 &other_high) {
	return low.x > other_high.x || high.x < other_low.x || low.y > other_high.y || high.y < other_low.y || low.z > other_high.z || high.z < other_low.z;
}

// From when to when `at + way * t` is on the inner side of `limit`; false if never.
bool clip(float outside, float change, float &enter, float &leave, bool &later) {
	later = false;
	if (Math::abs(change) < 1e-9f) {
		return outside < 0.0f;
	}
	const float t = -outside / change;
	if (change < 0.0f) {
		later = t > enter;
		enter = MAX(enter, t);
	} else {
		leave = MIN(leave, t);
	}
	return enter < leave;
}
} // namespace

void NeonTrial::_bind_methods() {
	ClassDB::bind_static_method("NeonTrial", D_METHOD("steps", "mode", "body", "shape", "radius", "height", "max_slope", "from", "velocity", "grounded", "normal", "calls"),
			&NeonTrial::steps);
	ClassDB::bind_method(D_METHOD("add_block", "points"), &NeonTrial::add_block);
	ClassDB::bind_method(D_METHOD("add_triangles", "corners"), &NeonTrial::add_triangles);
	ClassDB::bind_method(D_METHOD("build"), &NeonTrial::build);
	ClassDB::bind_method(D_METHOD("sweep", "from", "motion", "radius", "height", "calls"), &NeonTrial::sweep);
	ClassDB::bind_method(D_METHOD("take_counts"), &NeonTrial::take_counts);
}

PackedFloat64Array NeonTrial::steps(int64_t mode, CharacterBody3D *body, const Ref<Shape3D> &shape, double radius, double height, double max_slope,
		const Vector3 &from, const Vector3 &velocity, bool grounded, const Vector3 &normal, int64_t calls) {
	ERR_FAIL_NULL_V(body, PackedFloat64Array());
	const double delta = 1.0 / 64.0;
	NeonMover mover;
	mover.setup(body, shape->get_rid(), radius, max_slope);
	mover.note_place(from);
	Vector3 to = from;
	bool moved = false;
	double spent = 0.0;
	const bool was_on_floor = body->is_on_floor();
	for (int64_t i = 0; i < calls; i++) {
		mover.note_floor(normal);
		const double began = now_usec();
		moved = mode != ENGINE && mover.move(from, velocity, grounded, height, delta, to);
		if (!moved && mode != MOVER) {
			body->set_velocity(velocity);
			body->move_and_slide();
			to = body->get_global_position();
		}
		spent += now_usec() - began;
		if (!moved && mode != MOVER) {
			// Back to where it was, on the floor or not as it was: the next one is to be the same step.
			body->set_global_position(from);
			if (was_on_floor && !body->is_on_floor()) {
				body->set_velocity(Vector3());
				body->move_and_slide();
				body->set_global_position(from);
			}
		}
	}
	return PackedFloat64Array({ spent / double(calls), double(moved), to.x, to.y, to.z });
}

void NeonTrial::add_block(const PackedVector3Array &points) {
	Block block;
	block.low = block.high = points[0];
	for (const Vector3 &p : points) {
		block.low = block.low.min(p);
		block.high = block.high.max(p);
	}
	bool upright = true;
	std::vector<Vector2> below, above;
	for (const Vector3 &p : points) {
		if (p.y < block.low.y + SMALL) {
			below.push_back(Vector2(p.x, p.z));
		} else if (p.y > block.high.y - SMALL) {
			above.push_back(Vector2(p.x, p.z));
		} else {
			upright = false;
		}
	}
	upright = upright && below.size() == above.size();
	for (const Vector2 &a : below) {
		upright = upright && std::any_of(above.begin(), above.end(), [&](const Vector2 &b) { return a.distance_to(b) < 2.0f * SMALL; });
	}
	if (upright) {
		Vector2 middle;
		for (const Vector2 &p : below) {
			middle += p / float(below.size());
		}
		std::sort(below.begin(), below.end(), [&](const Vector2 &a, const Vector2 &b) { return (a - middle).angle() < (b - middle).angle(); });
		block.ring = below;
	} else {
		// Few corners: every plane through three of them that has all the others on one side is a face.
		for (int64_t a = 0; a < points.size(); a++) {
			for (int64_t b = a + 1; b < points.size(); b++) {
				for (int64_t c = b + 1; c < points.size(); c++) {
					Vector3 n = (points[b] - points[a]).cross(points[c] - points[a]);
					if (n.length() < 1e-6f) {
						continue;
					}
					n.normalize();
					for (const Vector3 &way : { n, -n }) {
						const float d = way.dot(points[a]);
						bool all = true;
						for (const Vector3 &p : points) {
							all = all && way.dot(p) < d + 1e-3f;
						}
						if (all && std::none_of(block.faces.begin(), block.faces.end(), [&](const Face &f) { return f.normal.dot(way) > 0.99999f; })) {
							block.faces.push_back({ way, d });
						}
					}
				}
			}
		}
	}
	blocks.push_back(block);
}

void NeonTrial::add_triangles(const PackedVector3Array &corners) {
	for (int64_t i = 0; i + 2 < corners.size(); i += 3) {
		Block block;
		const Vector3 v[3] = { corners[i], corners[i + 1], corners[i + 2] };
		block.low = v[0].min(v[1]).min(v[2]);
		block.high = v[0].max(v[1]).max(v[2]);
		Vector3 n = (v[2] - v[0]).cross(v[1] - v[0]); // Outwards, by Godot's winding.
		if (n.length() < 1e-9f) {
			continue;
		}
		n.normalize();
		block.faces.push_back({ n, n.dot(v[0]) });
		block.faces.push_back({ -n, -n.dot(v[0]) });
		for (int k = 0; k < 3; k++) {
			Vector3 side = (v[(k + 1) % 3] - v[k]).cross(n).normalized();
			if (side.dot(v[(k + 2) % 3] - v[k]) > 0.0f) {
				side = -side;
			}
			block.faces.push_back({ side, side.dot(v[k]) });
		}
		blocks.push_back(block);
	}
}

void NeonTrial::grow(std::vector<int32_t> &order, size_t begin, size_t end) {
	const size_t here = nodes.size();
	nodes.push_back(Node());
	Vector3 low = blocks[order[begin]].low, high = blocks[order[begin]].high;
	for (size_t i = begin; i < end; i++) {
		low = low.min(blocks[order[i]].low);
		high = high.max(blocks[order[i]].high);
	}
	nodes[here].low = low;
	nodes[here].high = high;
	if (end - begin == 1) {
		nodes[here].block = order[begin];
		return;
	}
	const int axis = int((high - low).max_axis_index());
	const size_t half = (begin + end) / 2;
	std::nth_element(order.begin() + begin, order.begin() + half, order.begin() + end,
			[&](int32_t a, int32_t b) { return blocks[a].low[axis] + blocks[a].high[axis] < blocks[b].low[axis] + blocks[b].high[axis]; });
	grow(order, begin, half);
	nodes[here].right = int32_t(nodes.size());
	grow(order, half, end);
}

void NeonTrial::build() {
	nodes.clear();
	std::vector<int32_t> order;
	for (size_t i = 0; i < blocks.size(); i++) {
		order.push_back(int32_t(i));
	}
	if (!order.empty()) {
		grow(order, 0, order.size());
	}
}

bool NeonTrial::meet(const Block &block, const Vector3 &from, const Vector3 &motion, float radius, float height, float &share, Vector3 &normal) const {
	float enter = -INFINITY, leave = INFINITY;
	bool later = false;
	Vector3 face;
	if (!block.ring.empty()) {
		if (!clip(from.y - block.high.y, motion.y, enter, leave, later)) {
			return false;
		}
		if (later) {
			face = Vector3(0, 1, 0);
		}
		if (!clip(block.low.y - height - from.y, -motion.y, enter, leave, later)) {
			return false;
		}
		if (later) {
			face = Vector3(0, -1, 0);
		}
		const Vector2 at(from.x, from.z), way(motion.x, motion.z);
		const size_t n = block.ring.size();
		// Grown face by face first: most end here.
		float flat_enter = enter, flat_leave = leave;
		for (size_t i = 0; i < n; i++) {
			const Vector2 along = (block.ring[(i + 1) % n] - block.ring[i]).normalized();
			const Vector2 out(along.y, -along.x);
			if (!clip(out.dot(at - block.ring[i]) - radius, out.dot(way), flat_enter, flat_leave, later)) {
				return false;
			}
		}
		if (flat_enter >= share || flat_leave <= 0.0f) {
			return false;
		}
		// The grown block seen from above is the faces moved out by the radius and a circle at every corner: the first and the last touch of any of them.
		float first = INFINITY, last = -INFINITY;
		Vector2 side;
		const float square = way.length_squared();
		bool within = true;
		for (size_t i = 0; i < n; i++) {
			const Vector2 a = block.ring[i], b = block.ring[(i + 1) % n];
			const float length = a.distance_to(b);
			const Vector2 along = (b - a) / length;
			const Vector2 out(along.y, -along.x);
			const float gap = out.dot(at - a) - radius, change = out.dot(way);
			within = within && gap + radius <= 0.0f;
			if (Math::abs(change) > 1e-9f) {
				const float t = -gap / change;
				const float reach = along.dot(at + way * t - a);
				if (reach >= 0.0f && reach <= length) {
					if (t < first) {
						first = t;
						side = out;
					}
					last = MAX(last, t);
				}
			}
			const Vector2 off = at - a;
			const float half = off.dot(way), rest = off.length_squared() - radius * radius;
			if (square > 1e-12f) {
				const float root = half * half - square * rest;
				if (root > 0.0f) {
					const float s = Math::sqrt(root);
					const float t = (-half - s) / square;
					if (t < first) {
						first = t;
						side = (off + way * t).normalized();
					}
					last = MAX(last, (-half + s) / square);
				}
			} else {
				within = within || rest < 0.0f || (gap < 0.0f && gap + radius > 0.0f && along.dot(at - a) >= 0.0f && along.dot(at - a) <= length);
			}
		}
		if (square <= 1e-12f) {
			if (!within) {
				return false;
			}
		} else {
			if (first > enter) {
				enter = first;
				face = Vector3(side.x, 0, side.y);
			}
			leave = MIN(leave, last);
		}
	} else {
		const Vector3 low = block.low - Vector3(radius, height, radius), high = block.high + Vector3(radius, 0, radius);
		for (int axis = 0; axis < 3; axis++) {
			Vector3 n;
			n[axis] = 1.0f;
			if (!clip(from[axis] - high[axis], motion[axis], enter, leave, later)) {
				return false;
			}
			if (later) {
				face = n;
			}
			if (!clip(low[axis] - from[axis], -motion[axis], enter, leave, later)) {
				return false;
			}
			if (later) {
				face = -n;
			}
		}
		for (const Face &f : block.faces) {
			const float more = radius * Math::sqrt(f.normal.x * f.normal.x + f.normal.z * f.normal.z) + MAX(0.0f, -f.normal.y) * height;
			if (!clip(f.normal.dot(from) - f.distance - more, f.normal.dot(motion), enter, leave, later)) {
				return false;
			}
			if (later) {
				face = f.normal;
			}
		}
	}
	// Already touching or inside counts from the start, unless on the way out.
	if (enter >= share || leave <= 0.0f || enter >= leave || (enter < 0.0f && enter > -INFINITY && face.dot(motion) >= 0.0f)) {
		return false;
	}
	share = MAX(enter, 0.0f);
	normal = face;
	return true;
}

PackedFloat64Array NeonTrial::sweep(const Vector3 &from, const Vector3 &motion, double radius, double height, int64_t calls) const {
	float share = 1.0f;
	Vector3 normal;
	const double began = now_usec();
	for (int64_t call = 0; call < calls; call++) {
		share = 1.0f;
		normal = Vector3();
		const Vector3 to = from + motion;
		const Vector3 low = from.min(to) - Vector3(radius, 0, radius), high = from.max(to) + Vector3(radius, height, radius);
		int32_t waiting[64];
		int32_t count = 0;
		int32_t at = nodes.empty() ? -1 : 0;
		while (at >= 0) {
			const Node &node = nodes[at];
			int32_t next = -1;
			if (!apart(low, high, node.low, node.high)) {
				if (node.block >= 0) {
					looked++;
					meet(blocks[node.block], from, motion, float(radius), float(height), share, normal);
				} else {
					waiting[count++] = node.right;
					next = at + 1;
				}
			}
			at = next >= 0 ? next : count > 0 ? waiting[--count] : -1;
		}
		swept++;
	}
	return PackedFloat64Array({ (now_usec() - began) / double(calls), share, normal.x, normal.y, normal.z });
}

PackedFloat64Array NeonTrial::take_counts() {
	const double each = swept > 0 ? double(looked) / double(swept) : 0.0;
	looked = 0;
	swept = 0;
	int64_t upright = 0;
	for (const Block &block : blocks) {
		upright += int64_t(!block.ring.empty());
	}
	return PackedFloat64Array({ each, double(blocks.size()), double(upright) });
}
