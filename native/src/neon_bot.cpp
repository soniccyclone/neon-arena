#include "neon_bot.h"
#include "neon_names.h"
#include "neon_perf.h"

#include <godot_cpp/classes/physics_direct_space_state3d.hpp>
#include <godot_cpp/classes/world3d.hpp>
#include <godot_cpp/core/class_db.hpp>

using namespace godot;

namespace {
const int64_t REFRESH_TICKS = 64;
const Vector3 UP(0, 1, 0);
const Vector3 DOWN(0, -1, 0);
// As in bot_nav.gd, bot_ground.gd, bot_roam.gd, bot_senses.gd.
const double EDGE_SEC = 0.22;
const double EDGE_METRES = 0.35;
const double CALM_SPEED = 9.6;
const double CALM_SEC = 0.1;
const double CELL = 0.5;
const double WATCH_RADIUS = 2.5;
const double SIDESTEP_SEC = 0.6;
const double PERIPHERAL_GRACE = 0.26;
const double TOUCH_RANGE = 1.6;

double number(const Object *of, const StringName &name) { return double(of->get(name)); }
bool is(const Object *of, const StringName &name) { return bool(of->get(name)); }
} // namespace

void NeonBot::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "brain", "game", "kill_zone", "blade_slot"), &NeonBot::setup);
	ClassDB::bind_method(D_METHOD("refresh"), &NeonBot::refresh);
	ClassDB::bind_method(D_METHOD("set_switches", "think_when_due"), &NeonBot::set_switches);
	ClassDB::bind_method(D_METHOD("tick", "now", "delta", "net"), &NeonBot::tick);
	ClassDB::bind_method(D_METHOD("follow"), &NeonBot::follow);
	ClassDB::bind_method(D_METHOD("look_round", "eye", "facing", "sight_range", "half_view", "team"), &NeonBot::look_round);
}

void NeonBot::setup(Object *p_brain, Object *p_game, Object *p_kill_zone, int64_t p_blade_slot) {
	brain = p_brain;
	game = p_game;
	kill_zone = p_kill_zone;
	blade_slot = p_blade_slot;
	body = Object::cast_to<CharacterBody3D>(brain->get("character"));
	intent = body->get("intent");
	weapons = body->get("weapons");
	stamina = body->get("stamina");
	world = brain->get("world");
	ground = world->get("ground");
	senses = brain->get("senses");
	aim = brain->get("aim");
	gun = brain->get("gun");
	nav = brain->get("nav");
	vault = nav->get("vault");
	agent = Object::cast_to<NavigationAgent3D>(nav->get("agent"));
	roam = brain->get("_roam");
	rng = brain->get("rng");
	down.instantiate();
	down->set_collision_mask(1); // Layers.WORLD
	refresh();
}

void NeonBot::refresh() {
	refresh_in = REFRESH_TICKS;
	const Object *from = brain->get("skill");
#define NUMBER(name) name = double(from->get(StringName(#name)))
	NUMBER(turn_rate_deg);
	NUMBER(turn_gain);
	NUMBER(tracking);
	NUMBER(recoil_control);
	NUMBER(first_error_scale);
	NUMBER(settle_sec);
	NUMBER(aim_error_deg);
	NUMBER(error_per_metre);
	NUMBER(error_per_angular_speed);
	NUMBER(scope_error_scale);
	NUMBER(rifle_error_scale);
	NUMBER(vault_use);
	NUMBER(hear_steps_range);
	NUMBER(hear_guns_range);
	from = brain->get("tuning");
	NUMBER(look_turn_rate_deg);
	NUMBER(stuck_sec);
	NUMBER(separation_radius);
	NUMBER(sprint_min_distance);
	NUMBER(role_sprint_distance);
	NUMBER(stamina_reserve);
	NUMBER(stamina_resume);
	from = brain->get("personality");
	NUMBER(error_scale);
	from = body->get("tuning");
	NUMBER(gravity);
	NUMBER(stand_height);
	NUMBER(crouch_height);
	NUMBER(stamina_max);
#undef NUMBER
}

void NeonBot::tick(double p_now, double delta, bool net) {
	ERR_FAIL_NULL(brain);
	const NeonNames &n = *NeonNames::all;
	now = p_now;
	NeonParts part(ZONE_STATE);
	if (--refresh_in <= 0) {
		refresh();
	}
	if (now >= number(senses, n.due)) {
		part.next(ZONE_SENSE);
		brain->call(n._sense);
		part.next(ZONE_STATE);
	}
	if (brain->get(n.target).operator Object *() != nullptr) {
		brain->call(n._check_target);
	}
	if (now >= number(brain, n._next_think)) {
		part.next(ZONE_DECIDE);
		brain->call(n._decide);
		part.next(ZONE_STATE);
	}
	move = Vector3();
	sprint = false;
	crouch = false;
	intent->set(n.fire, false);
	intent->set(n.aim, false);
	part.next(ZONE_ACT);
	act(delta);
	part.next(ZONE_STATE);
	if (now >= number(gun, n.next_blade_check) && brain->get(n.target).operator Object *() == nullptr) {
		part.next(ZONE_BLADE);
		const Array carried = weapons->get(n.weapons);
		const Object *last = carried.is_empty() ? nullptr : carried[carried.size() - 1].operator Object *();
		const Object *def = last == nullptr ? nullptr : last->get(n.def).operator Object *();
		// Without a melee weapon to use: none, or a spent one (which `pick_up_blade` looks at more closely).
		if (think_when_due || def == nullptr || int64_t(def->get(n.slot)) != blade_slot ||
				(int64_t(last->get(n.magazine)) <= 0 && int64_t(def->get(n.magazine_size)) > 0)) {
			gun->call(n.pick_up_blade);
		}
	}
	part.next(ZONE_AIM);
	turn_view(delta);

	part.next(ZONE_STEER);
	Vector3 direction = adjust(move);
	if (net) {
		direction = nav->call(n.keep_apart, direction);
	}
	direction = keep_ashore(direction);
	const Vector3 roll = brain->get(n._roll);
	if (roll != Vector3()) {
		intent->set(n.dodge, true);
		direction = roll;
		brain->set(n._roll, Vector3());
	} else {
		intent->set(n.dodge, false);
	}
	if (double(direction.length_squared()) < 0.09) {
		intent->set(n.move, Vector2());
	} else { // CharacterIntent.move_towards
		const Vector3 local = Basis(UP, -number(intent, n.yaw)).xform(Vector3(direction.x, 0.0, direction.z));
		intent->set(n.move, Vector2(local.x, -local.z).normalized() * 1.0);
	}
	intent->set(n.sprint, sprint);
	intent->set(n.crouch, crouch);
	intent->set(n.jump, now < number(brain, n._jump_until));
}

// What the behaviour does in every tick.
void NeonBot::act(double delta) {
	const NeonNames &n = *NeonNames::all;
	Object *behaviour = brain->get(n.behaviour);
	if (behaviour == roam) {
		do_roam();
		return;
	}
	brain->set(n.move, move);
	brain->set(n.sprint, false);
	brain->set(n.crouch, false);
	behaviour->call(n.tick, delta);
	move = brain->get(n.move);
	sprint = is(brain, n.sprint);
	crouch = is(brain, n.crouch);
}

// --- BotRoam --------------------------------------------------------------------------------------

void NeonBot::do_roam() {
	const NeonNames &n = *NeonNames::all;
	const bool arrived = is(roam, n._arrived);
	const bool flanking = is(roam, n._flanking);
	double glance;
	if (now >= number(roam, n._next_glance)) {
		roam->set(n._next_glance, now + rng->randf_range(0.7, 2.0));
		glance = rng->randf_range(-1.0, 1.0) * (arrived ? 2.2 : 0.6);
		roam->set(n._glance, glance);
	} else {
		glance = number(roam, n._glance);
	}
	if (!arrived || !(get_distance_left() < WATCH_RADIUS)) {
		move = follow();
	}
	brain->set(n.sprint, false);
	if (move == Vector3()) {
		if (!keep_watch(glance, flanking)) {
			brain->set(n.move, move);
			brain->set(n.crouch, false);
			roam->call(n._keep_watch);
			move = brain->get(n.move);
			crouch = is(brain, n.crouch);
		}
		return;
	}
	if (get_distance_left() > (flanking ? role_sprint_distance : sprint_min_distance)) {
		sprint_to_travel();
	}
	if (flanking && now - number(brain, n._last_hurt) < 1.5) {
		sprint = true;
	}
	look_along(move.rotated(UP, glance * (sprint ? 0.5 : 1.0)));
}

// Facing the enemy side between two sidesteps. False: the script has to do it.
bool NeonBot::keep_watch(double glance, bool flanking) {
	const NeonNames &n = *NeonNames::all;
	const double next = number(roam, n._next_sidestep);
	if (flanking || now >= next) {
		return false;
	}
	const Vector3 axis = world->get(n._axis);
	const Vector3 front = int64_t(body->get(n.team)) == 0 ? axis : -axis;
	look_along(front.rotated(UP, glance * 0.45));
	if (now > next - SIDESTEP_SEC) {
		move = roam->get(n._sidestep);
	}
	return true;
}

void NeonBot::sprint_to_travel() {
	const NeonNames &n = *NeonNames::all;
	const double left = number(stamina, n.value) / stamina_max;
	bool saving = is(brain, n._saving_stamina);
	if (left <= stamina_reserve) {
		saving = true;
		brain->set(n._saving_stamina, true);
	} else if (left >= stamina_resume) {
		saving = false;
		brain->set(n._saving_stamina, false);
	}
	sprint = !saving;
}

// --- BotAim ---------------------------------------------------------------------------------------

Vector3 NeonBot::get_eye() const {
	const NeonNames &n = *NeonNames::all;
	return body->get_global_position() + UP * (number(body, n.eye_height) + number(body, n.view_step_offset));
}

void NeonBot::look_along(const Vector3 &direction) {
	if (double(direction.length_squared()) > 0.0001) {
		const NeonNames &n = *NeonNames::all;
		aim->set(n._contact, Variant());
		aim->set(n._look_point, get_eye() + direction.normalized() * 12.0);
	}
}

void NeonBot::turn_view(double delta) {
	const NeonNames &n = *NeonNames::all;
	const Object *contact = aim->get(n._contact);
	Object *who = contact != nullptr ? contact->get(n.who).get_validated_object() : nullptr;
	Vector3 point;
	if (who == nullptr) {
		point = aim->get(n._look_point);
	} else if (!is(contact, n.visible)) {
		point = Vector3(contact->get(n.position)) + UP * 1.2;
	} else if (is(contact, n.head_only) || is(aim, n._aims_at_head)) {
		point = who->call(n.get_head_position);
	} else {
		point = who->call(n.get_aim_point);
	}
	const Vector3 d = point - get_eye();
	const double distance = d.length();
	aim->set(n._distance, distance);
	if (distance < 0.05) {
		return;
	}
	Vector2 want = Vector2(Math::atan2(-double(d.x), -double(d.z)), Math::atan2(double(d.y), double(Vector2(d.x, d.z).length())));
	const double yaw = number(intent, n.yaw);
	const double pitch = number(intent, n.pitch);
	double rate;
	Vector2 remaining;
	Vector2 turn;
	if (who != nullptr) {
		rate = Math::deg_to_rad(turn_rate_deg);
		update_target_rate(want, delta);
		update_error(contact, distance, delta);
		want += Vector2(aim->get(n._error));
		want.y = double(want.y) - double(Vector2(weapons->get(n.recoil)).y) * recoil_control;
		remaining = Vector2(Math::wrapf(double(want.x) - yaw, -Math::PI, Math::PI), double(want.y) - pitch);
		turn = remaining * turn_gain + Vector2(aim->get(n._target_rate)) * tracking;
	} else {
		rate = Math::deg_to_rad(look_turn_rate_deg);
		remaining = Vector2(Math::wrapf(double(want.x) - yaw, -Math::PI, Math::PI), double(want.y) - pitch);
		turn = remaining * 5.0;
	}
	aim->set(n._remaining, remaining);
	intent->set(n.yaw, Math::wrapf(yaw + CLAMP(double(turn.x), -rate, rate) * delta, -Math::PI, Math::PI));
	intent->set(n.pitch, CLAMP(pitch + CLAMP(double(turn.y), -rate, rate) * delta, -1.4, 1.4));
}

void NeonBot::update_target_rate(const Vector2 &want, double delta) {
	const NeonNames &n = *NeonNames::all;
	const Vector2 last = aim->get(n._last_want);
	if (last.is_finite()) {
		const Vector2 raw = Vector2(Math::wrapf(double(want.x) - double(last.x), -Math::PI, Math::PI), double(want.y) - double(last.y)) / delta;
		aim->set(n._target_rate, Vector2(aim->get(n._target_rate)).lerp(raw.limit_length(6.0), MIN(1.0, 7.0 * delta)));
	}
	aim->set(n._last_want, want);
}

void NeonBot::update_error(const Object *contact, double distance, double delta) {
	const NeonNames &n = *NeonNames::all;
	if (is(contact, n.visible)) {
		aim->set(n._on_target_time, number(aim, n._on_target_time) + delta);
	}
	if (now >= number(aim, n._next_error)) {
		aim->set(n._next_error, now + rng->randf_range(0.15, 0.35));
		const double across = rng->randfn();
		const double along = rng->randfn() * 0.7;
		aim->set(n._error_goal, Vector2(across, along) * get_error_size(distance));
	}
	aim->set(n._error, Vector2(aim->get(n._error)).lerp(aim->get(n._error_goal), MIN(1.0, 9.0 * delta)));
}

double NeonBot::get_error_size(double distance) const {
	const NeonNames &n = *NeonNames::all;
	const double settle = Math::lerp(1.0, first_error_scale, Math::exp(-number(aim, n._on_target_time) / settle_sec));
	double degrees = aim_error_deg * error_scale * settle;
	degrees *= 1.0 + distance * error_per_metre;
	degrees += MIN(Math::rad_to_deg(double(Vector2(aim->get(n._target_rate)).length())) * error_per_angular_speed, 4.0);
	const Object *def = weapons->get(n.current).operator Object *()->get(n.def);
	if (is(def, n.scope)) {
		degrees *= scope_error_scale;
	} else if (is(def, n.bots_aim)) {
		degrees *= rifle_error_scale;
	}
	return Math::deg_to_rad(degrees);
}

// --- BotNav ---------------------------------------------------------------------------------------

double NeonBot::get_distance_left() const {
	const NeonNames &n = *NeonNames::all;
	return is(nav, n.has_goal) ? double(body->get_global_position().distance_to(nav->get(n.goal))) : 0.0;
}

Vector3 NeonBot::follow() {
	NeonZone zone(ZONE_FOLLOW, NeonPerf::deep);
	const NeonNames &n = *NeonNames::all;
	if (!is(nav, n.has_goal) || is(nav, n.failed)) {
		return Vector3();
	}
	now = number(brain, n.now);
	const Vector3 me = body->get_global_position();
	const bool near = double(me.distance_to(nav->get(n.goal))) < number(nav, n._tolerance) + 0.3;
	if (near && is(nav, n._told)) {
		return Vector3();
	}
	if (near || think_when_due || is(vault, n.active) || (now >= number(vault, n._next_look) && vault_use > 0.0)) {
		return nav->call(n._follow);
	}
	nav->set(n._followed_at, now);
	Vector3 next;
	{
		NeonAsk ask(ASK_PATH);
		next = agent->get_next_path_position();
	}
	if (agent->is_navigation_finished()) { // The goal is off the mesh or cut off.
		nav->set(n.failed, true);
		brain->call(n.think_soon);
		return Vector3();
	}
	Vector3 to = next - me;
	to.y = 0.0;
	return to.normalized();
}

Vector3 NeonBot::adjust(const Vector3 &wish) {
	const NeonNames &n = *NeonNames::all;
	if (number(nav, n._thrown_at) >= 0.0 || is(vault, n.active)) {
		return adjust_in_script(wish);
	}
	if (wish == Vector3()) {
		nav->set(n._check_at, now + stuck_sec);
		nav->set(n._check_from, body->get_global_position());
		if (now >= number(nav, n._next_separation)) {
			separate();
		}
		return nav->get(n._separation);
	}
	if (now >= number(nav, n._check_at)) {
		return adjust_in_script(wish);
	}
	if (now < number(nav, n._sidestep_until)) {
		return nav->get(n._sidestep);
	}
	if (now >= number(nav, n._next_separation)) {
		separate();
	}
	Vector3 push = nav->get(n._separation);
	if (push == Vector3()) {
		return wish.normalized();
	}
	push -= wish * MIN(0.0, double(push.dot(wish)));
	return (wish + push).normalized();
}

Vector3 NeonBot::adjust_in_script(const Vector3 &wish) {
	const NeonNames &n = *NeonNames::all;
	brain->set(n.sprint, sprint);
	brain->set(n.crouch, crouch);
	const Vector3 way = nav->call(n.adjust, wish);
	sprint = is(brain, n.sprint);
	crouch = is(brain, n.crouch);
	return way;
}

void NeonBot::separate() {
	NeonZone zone(ZONE_SEPARATE, NeonPerf::deep);
	const NeonNames &n = *NeonNames::all;
	nav->set(n._next_separation, now + 0.1);
	Vector3 sum;
	const Array characters = game->get(n.characters);
	const int64_t team = body->get(n.team);
	const Vector3 me = body->get_global_position();
	for (int64_t i = 0; i < characters.size(); i++) {
		const Node3D *c = Object::cast_to<Node3D>(characters[i]);
		if (c == body || int64_t(c->get(n.team)) != team || !is(c, n.alive)) {
			continue;
		}
		Vector3 away = me - c->get_global_position();
		if (Math::abs(double(away.y)) > 1.5) {
			continue;
		}
		away.y = 0.0;
		double distance = away.length();
		if (distance >= separation_radius) {
			continue;
		}
		if (distance < 0.05) {
			away = Vector3(1, 0, 0).rotated(UP, double(rng->randf()) * Math::TAU);
			distance = 1.0;
		}
		sum += away / distance * (1.0 - MIN(distance, separation_radius) / separation_radius + 0.3);
	}
	nav->set(n._separation, sum);
}

Vector3 NeonBot::keep_ashore(const Vector3 &direction) {
	NeonZone zone(ZONE_ASHORE, NeonPerf::deep);
	const NeonNames &n = *NeonNames::all;
	const bool grounded = body->is_on_floor();
	const Vector3 here = body->get_global_position();
	double floor;
	double ashore_until = 0.0;
	if (grounded) {
		floor = here.y;
		nav->set(n._ground, floor);
		nav->set(n._leaping, false);
		ashore_until = number(nav, n._ashore_until);
		if (now < ashore_until && floor > number(nav, n._ashore_low) && floor < number(nav, n._ashore_high)) {
			return direction;
		}
	} else {
		floor = number(nav, n._ground);
	}
	const double drop_level = number(kill_zone, n.drop_level);
	if (drop_level == -INFINITY || number(nav, n._thrown_at) >= 0.0 || (!grounded && is(nav, n._leaping)) || is(body, n.dodging)) {
		return direction;
	}
	const Vector3 velocity = body->get_velocity();
	const Vector3 way = Vector3(velocity.x, 0.0, velocity.z);
	Vector3 ahead = way * EDGE_SEC + direction * EDGE_METRES;
	if (!grounded) {
		const double up = velocity.y;
		const double above = MAX(0.0, double(here.y) - floor);
		ahead = way * (up + Math::sqrt(MAX(0.0, up * up + 2.0 * gravity * above))) / gravity;
	} else if (now >= ashore_until && double(way.length_squared()) < CALM_SPEED * CALM_SPEED) {
		nav->set(n._ashore_until, now + CALM_SEC);
		Vector2 calm = Vector2(-INFINITY, INFINITY);
		int64_t square = 0;
		if (!chart()) {
			calm = ground->call(n.get_level_around, here);
		} else if (find_square(here, square)) {
			calm = wide.ptr()[square];
		}
		if (double(calm.x) > MAX(floor - 1.0, drop_level) && double(calm.y) < floor + 1.0) {
			nav->set(n._ashore_low, double(calm.y) - 1.0);
			nav->set(n._ashore_high, double(calm.x) + 1.0);
		} else {
			nav->set(n._ashore_low, INFINITY);
		}
	}
	if (!is_drop(here + ahead, ahead, floor, drop_level)) {
		return direction;
	}
	brain->set(n.crouch, crouch);
	const Vector3 back = nav->call(n._turn_back, direction, way, ahead, grounded);
	crouch = is(brain, n.crouch); // Giving up a way over something gets the bot up.
	return back;
}

bool NeonBot::is_drop(const Vector3 &place, const Vector3 &way, double floor, double drop_level) {
	const NeonNames &n = *NeonNames::all;
	const double lowest = MAX(floor - 1.0, drop_level);
	int64_t square = 0;
	if (!chart()) {
		if (bool(ground->call(n.is_floor_below, place, lowest))) {
			return false;
		}
	} else if (find_square(place, square)) {
		const Vector2 level = floors.ptr()[square];
		if (double(level.x) > lowest && double(level.y) < double(place.y) + 1.0) {
			return false;
		}
	}
	PhysicsDirectSpaceState3D *space = body->get_world_3d()->get_direct_space_state();
	for (int i = 0; i < 2; i++) {
		const Vector3 from = i == 0 ? place : place + way.normalized() * 0.6;
		down->set_from(from + UP);
		down->set_to(from + DOWN * 40.0);
		Dictionary hit;
		{
			NeonAsk ask(ASK_EDGE);
			hit = space->intersect_ray(down);
		}
		if (hit.is_empty()) {
			return true;
		}
		const double height = Vector3(hit["position"]).y;
		if (height < drop_level) {
			return true;
		}
		if (height > floor - 1.0 || double(Vector3(hit["normal"]).y) > 0.7) {
			return false;
		}
	}
	return false;
}

// Whether the chart of the ground is at hand. While it is being made the script is asked, which also notices when it is there.
bool NeonBot::chart() {
	if (!charted) {
		const NeonNames &n = *NeonNames::all;
		width = ground->get(n._width);
		if (width <= 0) {
			return false;
		}
		depth = ground->get(n._depth);
		from_x = ground->get(n._from_x);
		from_z = ground->get(n._from_z);
		floors = ground->get(n._floors);
		wide = ground->get(n._wide);
		charted = true;
	}
	return true;
}

bool NeonBot::find_square(const Vector3 &place, int64_t &square) const {
	const int64_t x = int64_t(Math::floor(double(place.x) / CELL)) - from_x;
	const int64_t z = int64_t(Math::floor(double(place.z) / CELL)) - from_z;
	if (x < 0 || z < 0 || x >= width || z >= depth) {
		return false;
	}
	square = z * width + x;
	return true;
}

// --- BotSenses ------------------------------------------------------------------------------------

void NeonBot::look_round(const Vector3 &eye, const Vector3 &facing, double sight_range, double half_view, int64_t team) {
	NeonZone zone(ZONE_LOOK, NeonPerf::deep);
	const NeonNames &n = *NeonNames::all;
	const Array characters = game->get(n.characters);
	const Dictionary noises = world->get(n._noise);
	Dictionary contacts = senses->get(n.contacts);
	Dictionary heard_of = senses->get(n._heard);
	for (int64_t i = 0; i < characters.size(); i++) {
		CharacterBody3D *c = Object::cast_to<CharacterBody3D>(characters[i]);
		if (int64_t(c->get(n.team)) == team) {
			continue;
		}
		const Variant id = int64_t(c->get_instance_id());
		Variant noise_kept = noises.get(id, Variant());
		if (noise_kept.get_type() == Variant::NIL) {
			noise_kept = world->call(n.noise_of, c);
		}
		const Object *noise = noise_kept;
		Variant contact_kept = contacts.get(id, Variant()); // Keeps it while the script may drop it.
		const Object *contact = contact_kept;
		const bool alive = is(c, n.alive);
		if (contact != nullptr && (!alive || contact->get(n.life) != noise->get(n.life))) {
			contacts.erase(id);
			contact = nullptr;
		}
		const int64_t shots = noise->get(n.shots);
		if (!alive) {
			heard_of[id] = shots;
			continue;
		}
		const Vector3 at = c->get_global_position();
		const bool crouching = is(c, n.crouching);
		const Vector3 chest = at + UP * (crouching ? crouch_height : stand_height) * 0.65;
		const bool was_visible = contact != nullptr && is(contact, n.visible);
		const Vector3 to = chest - eye;
		const double away = to.length();
		bool look = was_visible;
		if (!look && away < sight_range) {
			// Not in view so far: neither out of the cone nor behind it is there anything to look at.
			look = double(facing.angle_to(to)) < half_view || away < TOUCH_RANGE;
		}
		if (look) {
			senses->call(n._look, c, id, contact != nullptr ? contact_kept : Variant(), noise_kept, eye, chest, facing, sight_range, half_view);
		}
		const int64_t heard = heard_of.get(id, -1);
		const bool fired = heard >= 0 && heard != shots;
		if (heard != shots) {
			heard_of[id] = shots;
		}
		const double distance = eye.distance_to(at);
		bool audible = fired && distance < hear_guns_range;
		if (!audible && distance < hear_steps_range && (!crouching || is(c, n.sliding) || is(c, n.dodging))) {
			const Vector3 speed = c->get_velocity();
			audible = double(Vector2(speed.x, speed.z).length()) > 4.0;
		}
		if (audible) {
			senses->call(n._hear, c, distance);
		}
	}
}
