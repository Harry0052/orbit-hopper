class_name Pal
extends RefCounted
## Orbit Hopper colour tokens (from the blueprint) and the shades derived from them.

const MIDNIGHT := Color("101629")
const BLUE := Color("7DD5FF")
const GOLD := Color("F8C66C")
const LAVENDER := Color("C6AAFF")
## Derived.
const INK := Color("070B17")
const SURFACE := Color("1B2444")
const SURFACE_ALT := Color("27325C")
const OUTLINE := Color("3D4E86")
const TEXT := Color("F4F7FF")
const TEXT_DIM := Color("A9B6D8")
const DANGER := Color("FF6F6F")
const MINT := Color("8FE3B0")


static func ui() -> Dictionary:
	return {
		"bg": MIDNIGHT, "surface": SURFACE, "surface_alt": SURFACE_ALT,
		"primary": GOLD, "on_primary": Color("2B1D02"),
		"accent": BLUE, "on_accent": Color("04202E"),
		"text": TEXT, "text_dim": TEXT_DIM,
		"danger": DANGER, "success": MINT, "outline": OUTLINE,
	}


static func hex(value: Variant) -> Color:
	return Color(str(value))
