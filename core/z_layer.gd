class_name Z_LAYER
extends RefCounted

const SEA_BACK := 0
const SCENERY := 1
const HULL_BACK := 2
const CABIN_WALL := 4
const SEAM := 5
const STRUCTURE_BACK := 6
const BULKHEAD_V := 8
const WALL_FACILITY := 9
const FURNITURE := 10
const PORTAL := 13
const LEAK_DECAL := 14
const CREW := 15
const ATMOSPHERE := 16
const OUTAGE := 17
const COMPARTMENT_WATER := 18
const LEAK := 19
const HULL_FORE := 20
const FEEDBACK := 21
const BUBBLE := 22
const SEA_FRONT := 23
const UI_PREVIEW := 30
const HAZARD := 31
const WATER_LABEL := 32
const FOCUS := 33
const BREAKER := 35
const POWER := 38
const PROMPT := 40
const BARK := 60
const MODAL := 100


static func facility(definition: BlockDefinition) -> int:
	if definition.structure_back:
		return STRUCTURE_BACK
	if definition.portal_link.enabled:
		return PORTAL
	if definition.wall_mounted or definition.slot_layer == GridModel.SLOT_WALL_MOUNT \
			or definition.traits.has("wall_mounted") or definition.traits.has("main_breaker"):
		return WALL_FACILITY
	return FURNITURE
