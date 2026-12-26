class_name Callsigns
extends RefCounted
## Names for bots.

const NAMES: Array[String] = [
	"Vector", "Halcyon", "Ferrite", "Quasar", "Lumen", "Onyx", "Parallax", "Solstice",
	"Kestrel", "Nimbus", "Cipher", "Tessera", "Vantage", "Mistral", "Cobalt", "Ember",
	"Zephyr", "Axiom", "Riptide", "Sable", "Photon", "Juniper", "Gantry", "Orrery",
	"Basalt", "Sextant", "Voltaic", "Marlin", "Pylon", "Corvid", "Isobar", "Talus",
]


## `count` distinct names, none equal to `taken`.
static func pick(count: int, taken: String = "") -> Array[String]:
	var pool: Array[String] = NAMES.duplicate()
	pool.erase(taken)
	pool.shuffle()
	while pool.size() < count:
		pool.append("Unit-%d" % pool.size())
	return pool.slice(0, count)
