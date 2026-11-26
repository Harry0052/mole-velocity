class_name Glyph
extends Control
## Small drawn glyphs used in the menus: a gem, a fossil, the fuel can, the ore symbol, the drill.

var kind: String = "ore"
var data: Dictionary = {}


func _init(p_kind: String = "ore", p_size: float = 26.0, p_data: Dictionary = {}) -> void:
	kind = p_kind
	data = p_data
	custom_minimum_size = Vector2(p_size, p_size)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	var faded := bool(data.get("faded", false))
	match kind:
		"ore":
			DigArt.symbol(self, c, r * 0.8, "ore", Pal.EMERALD)
		"gem":
			var info := GameData.find("gems", str(data.get("id", "quartz")))
			if faded:
				info = {"color": "5A4A44", "shape": info.get("shape", "diamond")}
			DigArt.gem(self, c, r * 0.8, info)
		"fossil":
			DigArt.fossil(self, c, r * 0.85, str(data.get("id", "fern")), Color("5A4A44") if faded else Pal.CREAM)
		"fuel":
			DigArt.fuel_can(self, c + Vector2(0, r * 0.1), r * 0.62)
		"drill":
			DigArt.drill(self, c, r * 1.9, Vector2i(0, 1), 0.2, false, 0.0, true)
		"flame":
			DigArt.symbol(self, c, r * 0.8, "flame", Pal.LAVA)
		"bolt":
			DigArt.symbol(self, c, r * 0.8, "bolt", Pal.OCHER)
