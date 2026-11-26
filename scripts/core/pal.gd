class_name Pal
extends RefCounted
## Mole Velocity colour tokens (from the blueprint) and the shades derived from them.

const EARTH := Color("513B32")
const OCHER := Color("DFA552")
const EMERALD := Color("3FD0A4")
const LAVA := Color("ED6555")
## Derived.
const DARK := Color("2B1F1B")
const DEEP := Color("1C1412")
const SURFACE := Color("3B2B25")
const SURFACE_ALT := Color("513B32")
const OUTLINE := Color("7A5A4B")
const CREAM := Color("F8EEDC")
const TEXT_DIM := Color("C4AE9C")
const SKY := Color("8FD3E8")
const ICE := Color("BFE9F2")


static func ui() -> Dictionary:
	return {
		"bg": DARK, "surface": SURFACE, "surface_alt": SURFACE_ALT,
		"primary": OCHER, "on_primary": Color("3A2206"),
		"accent": EMERALD, "on_accent": Color("06281E"),
		"text": CREAM, "text_dim": TEXT_DIM,
		"danger": LAVA, "success": EMERALD, "outline": OUTLINE,
	}


static func hex(value: Variant) -> Color:
	return Color(str(value))
