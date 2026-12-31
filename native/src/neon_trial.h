#pragma once

#include "neon_mover.h"

#include <godot_cpp/classes/character_body3d.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/shape3d.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <vector>

// Research for ticket #79, for tools/blocks_bench.gd. Nothing of the game uses it.
//
// `steps` puts the same step to the game's mover (NeonMover) and to move_and_slide, for a body of any shape.
//
// The rest is a trial of the oldest idea of all: the map as convex blocks that are asked directly, without the physics engine. An upright cylinder that
// moves in a straight line meets a block exactly when the middle of its foot meets that block grown by the cylinder; so what is tried is a line against
// slightly larger blocks, and most blocks are ruled out by their boxes or by one face. Written from that description. Upright blocks (boxes, prisms) are
// exact, corners included. Others are grown face by face and cut off square at their boxes, which makes them a little too large at sharp edges: good enough to
// learn the cost, not to play with.
class NeonTrial : public godot::RefCounted {
	GDCLASS(NeonTrial, godot::RefCounted)

protected:
	static void _bind_methods();

public:
	enum Mode { MOVER, AS_THE_GAME, ENGINE };
	// One step `calls` times from the same place. [microseconds a step, whether the mover did it, x, y, z of where it led]. For a grounded step the body has to
	// stand at `from` by its own word (is_on_floor).
	static godot::PackedFloat64Array steps(int64_t mode, godot::CharacterBody3D *body, const godot::Ref<godot::Shape3D> &shape, double radius, double height,
			double max_slope, const godot::Vector3 &from, const godot::Vector3 &velocity, bool grounded, const godot::Vector3 &normal, int64_t calls);

	// Corners of one convex block: the faces are found here.
	void add_block(const godot::PackedVector3Array &points);
	void add_triangles(const godot::PackedVector3Array &corners);
	void build();
	// A cylinder whose foot is at `from`, along `motion`, `calls` times. [microseconds a call, how far as a share of the motion, normal x, y, z]
	godot::PackedFloat64Array sweep(const godot::Vector3 &from, const godot::Vector3 &motion, double radius, double height, int64_t calls) const;
	// Blocks looked at more closely than by their boxes, per sweep since the last call; and how many there are, how many of them upright.
	godot::PackedFloat64Array take_counts();

private:
	struct Face {
		godot::Vector3 normal;
		float distance;
	};
	struct Block {
		godot::Vector3 low, high;
		std::vector<godot::Vector2> ring; // Upright ones: seen from above, counter-clockwise in (x, z).
		std::vector<Face> faces; // The others.
	};
	struct Node {
		godot::Vector3 low, high;
		int32_t right = 0; // The left child is the next one. A leaf has none, and `block` instead.
		int32_t block = -1;
	};
	std::vector<Block> blocks;
	std::vector<Node> nodes;
	mutable int64_t looked = 0;
	mutable int64_t swept = 0;

	void grow(std::vector<int32_t> &order, size_t begin, size_t end);
	bool meet(const Block &block, const godot::Vector3 &from, const godot::Vector3 &motion, float radius, float height, float &share, godot::Vector3 &normal) const;
};
