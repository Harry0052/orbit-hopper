class_name SpaceArt
extends RefCounted
## Original art drawn from shapes: micro-planets, asteroids, the hopper,
## trails and small icons. Everything is drawn in the caller's coordinates.


static func _hash(a: int, b: int) -> float:
	var h: int = (a * 374761393 + b * 668265263 + 1013904223) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	return float((h ^ (h >> 16)) & 0xFFFF) / 65536.0


## A horizontal band of a disc between heights y0 and y1 (relative to the centre).
static func _band(ci: CanvasItem, c: Vector2, r: float, y0: float, y1: float, color: Color) -> void:
	y0 = clampf(y0, -r, r)
	y1 = clampf(y1, -r, r)
	if y1 - y0 < 0.5:
		return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var steps := 6
	for i in steps + 1:
		var y := lerpf(y0, y1, float(i) / float(steps))
		var half := sqrt(maxf(0.0, r * r - y * y))
		left.append(c + Vector2(-half, y))
		right.append(c + Vector2(half, y))
	right.reverse()
	left.append_array(right)
	ci.draw_colored_polygon(left, color)


## One micro-planet. `spin` turns its surface features; `seed_i` varies details
## between planets of the same kind. `known` false draws a mystery silhouette.
static func planet(ci: CanvasItem, c: Vector2, r: float, kind: Dictionary, spin: float = 0.0, seed_i: int = 0, known: bool = true) -> void:
	var base := Pal.hex(kind.get("base", "9FB4C7"))
	var accent := Pal.hex(kind.get("accent", "6E8294"))
	var look := str(kind.get("look", "craters"))
	if not known:
		ci.draw_circle(c, r + 3.0, Pal.INK)
		ci.draw_circle(c, r, Pal.SURFACE_ALT)
		ci.draw_arc(c, r * 0.55, 0.0, TAU, 24, Draw.alpha(Pal.TEXT_DIM, 0.35), 2.0, true)
		return
	if look == "ring":  # far half of the ring, behind the planet
		_ring(ci, c, r, accent, true)
	Draw.glow(ci, c, r * 1.9, Draw.alpha(base, 0.22), 20)
	ci.draw_circle(c, r + 3.0, Pal.INK)
	ci.draw_circle(c, r, base)
	match look:
		"craters":
			for k in 5:
				var a := spin + TAU * float(k) / 5.0 + _hash(seed_i, k) * 0.8
				var d := r * (0.25 + 0.4 * _hash(seed_i, k + 9))
				var p := c + Vector2(cos(a), sin(a)) * d
				var cr := r * (0.12 + 0.1 * _hash(seed_i, k + 20))
				ci.draw_circle(p, cr, accent)
				ci.draw_circle(p + Vector2(cr * 0.2, cr * 0.2), cr * 0.7, Draw.darken(accent, 0.18))
		"patches":
			for k in 4:
				var a2 := spin + TAU * float(k) / 4.0 + _hash(seed_i, k) * 1.1
				var p2 := c + Vector2(cos(a2), sin(a2)) * r * (0.2 + 0.36 * _hash(seed_i, k + 5))
				Draw.ellipse(ci, p2, Vector2(r * 0.34, r * 0.24), accent, 14)
				Draw.ellipse(ci, p2 + Vector2(r * 0.16, -r * 0.1), Vector2(r * 0.2, r * 0.15), accent, 12)
		"stripes":
			var shift := sin(spin * 0.7) * r * 0.06
			_band(ci, c, r, -r * 0.62 + shift, -r * 0.36 + shift, accent)
			_band(ci, c, r, -r * 0.08 - shift, r * 0.1 - shift, Draw.lighten(base, 0.22))
			_band(ci, c, r, r * 0.34 + shift, r * 0.62 + shift, accent)
			Draw.ellipse(ci, c + Vector2(cos(spin) * r * 0.3, r * 0.22), Vector2(r * 0.2, r * 0.1), Draw.darken(accent, 0.12), 12)
		"caps":
			_band(ci, c, r, -r, -r * 0.62, accent)
			_band(ci, c, r, r * 0.68, r, accent)
			for k in 3:
				var wy := -r * 0.25 + r * 0.3 * float(k)
				var wx := cos(spin + float(k) * 1.9) * r * 0.3
				ci.draw_arc(c + Vector2(wx, wy), r * 0.22, PI * 1.15, PI * 1.85, 8, Draw.alpha(accent, 0.8), 2.0, true)
		"cracks":
			for k in 4:
				var a3 := spin + TAU * float(k) / 4.0 + _hash(seed_i, k)
				var p0 := c + Vector2(cos(a3), sin(a3)) * r * 0.15
				var p1 := c + Vector2(cos(a3 + 0.35), sin(a3 + 0.35)) * r * 0.55
				var p2b := c + Vector2(cos(a3 + 0.1), sin(a3 + 0.1)) * r * 0.86
				ci.draw_polyline(PackedVector2Array([p0, p1, p2b]), accent, 2.6, true)
			ci.draw_circle(c, r * 0.2, Draw.alpha(accent, 0.85))
		"dots":
			for k in 9:
				var a4 := spin + TAU * float(k) / 9.0
				var d4 := r * (0.3 + 0.42 * _hash(seed_i, k + 3))
				ci.draw_circle(c + Vector2(cos(a4), sin(a4)) * d4, 1.9 + 1.2 * _hash(seed_i, k), accent)
		"swirl":
			for k in 3:
				var rr := r * (0.3 + 0.22 * float(k))
				ci.draw_arc(c, rr, spin + float(k) * 1.3, spin + float(k) * 1.3 + PI * 1.1, 16, Draw.alpha(accent, 0.75), 3.0, true)
		"frost":
			_band(ci, c, r, -r, -r * 0.3, Draw.lighten(base, 0.5))
			for k in 4:
				var a5 := spin + TAU * float(k) / 4.0
				var p5 := c + Vector2(cos(a5), sin(a5)) * r * 0.45
				Draw.star(ci, p5, r * 0.16, accent, r * 0.05, 4, a5)
		"hex":
			for k in 6:
				var a6 := spin + TAU * float(k) / 6.0
				Draw.regular_polygon(ci, c + Vector2(cos(a6), sin(a6)) * r * 0.52, r * 0.2, 6, accent, a6)
			Draw.regular_polygon(ci, c, r * 0.22, 6, Draw.darken(accent, 0.1), spin)
		"ring":
			_band(ci, c, r, -r * 0.2, r * 0.05, Draw.lighten(base, 0.3))
			_band(ci, c, r, r * 0.3, r * 0.5, Draw.darken(base, 0.18))
	# light from the upper left: highlight and a soft terminator
	ci.draw_arc(c, r - 3.5, PI * 1.05, PI * 1.6, 14, Draw.alpha(Color.WHITE, 0.4), 3.0, true)
	ci.draw_arc(c, r - 2.5, -PI * 0.1, PI * 0.55, 16, Draw.alpha(Pal.INK, 0.28), 5.0, true)
	if look == "ring":
		_ring(ci, c, r, accent, false)
	_rim_props(ci, c, r, look, accent, spin, seed_i)


static func _ring(ci: CanvasItem, c: Vector2, r: float, color: Color, back: bool) -> void:
	var pts := PackedVector2Array()
	var a0 := PI if back else 0.0
	for i in 21:
		var a := a0 + PI * float(i) / 20.0
		pts.append(c + Vector2(cos(a) * r * 1.75, sin(a) * r * 0.5).rotated(-0.35))
	ci.draw_polyline(pts, Pal.INK, 9.0, true)
	ci.draw_polyline(pts, color, 5.0, true)


## Tiny landmarks on the rim: the "charming alien geography".
static func _rim_props(ci: CanvasItem, c: Vector2, r: float, look: String, accent: Color, spin: float, seed_i: int) -> void:
	match look:
		"patches":
			for k in 3:
				var a := spin * 0.5 + TAU * float(k) / 3.0 + _hash(seed_i, 40 + k)
				var foot := c + Vector2(cos(a), sin(a)) * (r + 1.0)
				var top := c + Vector2(cos(a), sin(a)) * (r + 8.0)
				ci.draw_line(foot, top, Pal.INK, 2.4)
				ci.draw_circle(top, 4.6, Pal.INK)
				ci.draw_circle(top, 3.2, Draw.lighten(accent, 0.25))
		"craters":
			var a2 := spin * 0.5 + 4.0 + _hash(seed_i, 41)
			var foot2 := c + Vector2(cos(a2), sin(a2)) * (r + 1.0)
			var top2 := c + Vector2(cos(a2), sin(a2)) * (r + 12.0)
			var side := Vector2(-sin(a2), cos(a2))
			ci.draw_line(foot2, top2, Pal.TEXT, 2.0)
			Draw.triangle(ci, top2, top2 + side * 8.0 - (top2 - foot2).normalized() * 3.0, top2 - (top2 - foot2).normalized() * 6.0, Pal.GOLD)
		"dots":
			for k in 2:
				var a3 := spin * 0.5 + 1.0 + PI * float(k) + _hash(seed_i, 42 + k)
				var base_p := c + Vector2(cos(a3), sin(a3)) * (r + 4.0)
				var out := Vector2(cos(a3), sin(a3))
				var side3 := Vector2(-out.y, out.x)
				ci.draw_colored_polygon(PackedVector2Array([base_p - side3 * 4.0 - out * 3.5, base_p + side3 * 4.0 - out * 3.5, base_p + side3 * 4.0 + out * 4.0, base_p - side3 * 4.0 + out * 4.0]), Pal.INK)
				ci.draw_circle(base_p, 1.8, accent)
		"cracks":
			var a4 := spin * 0.5 + 2.2
			var vent := c + Vector2(cos(a4), sin(a4)) * (r + 2.0)
			ci.draw_circle(vent + Vector2(cos(a4), sin(a4)) * 5.0, 3.4, Draw.alpha(accent, 0.75))
			ci.draw_circle(vent + Vector2(cos(a4), sin(a4)) * 10.0, 2.2, Draw.alpha(accent, 0.45))
		"frost":
			for k in 3:
				var a5 := spin * 0.5 + TAU * float(k) / 3.0 + 0.6
				var out5 := Vector2(cos(a5), sin(a5))
				var side5 := Vector2(-out5.y, out5.x)
				var foot5 := c + out5 * (r + 0.5)
				Draw.triangle(ci, foot5 - side5 * 3.4, foot5 + side5 * 3.4, foot5 + out5 * 9.0, Pal.INK)
				Draw.triangle(ci, foot5 - side5 * 2.0, foot5 + side5 * 2.0, foot5 + out5 * 6.5, Draw.lighten(accent, 0.3))


## A jagged rock. The spiky outline is the hazard cue, not just the colour.
static func asteroid(ci: CanvasItem, c: Vector2, r: float, seed_i: int, spin: float = 0.0) -> void:
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for k in 10:
		var a := spin + TAU * float(k) / 10.0
		var rr := r * (0.78 + 0.36 * _hash(seed_i, k)) * (1.12 if k % 2 == 0 else 0.92)
		outer.append(c + Vector2(cos(a), sin(a)) * (rr + 3.0))
		inner.append(c + Vector2(cos(a), sin(a)) * rr)
	Draw.glow(ci, c, r * 2.4, Draw.alpha(Pal.DANGER, 0.22), 16)
	ci.draw_colored_polygon(outer, Pal.INK)
	ci.draw_colored_polygon(inner, Color("7C6F8F"))
	ci.draw_circle(c + Vector2(-r * 0.25, -r * 0.15), r * 0.22, Color("5E5372"))
	ci.draw_circle(c + Vector2(r * 0.3, r * 0.25), r * 0.15, Color("5E5372"))
	outer.append(outer[0])
	ci.draw_polyline(outer, Draw.alpha(Pal.DANGER, 0.9), 1.6, true)


## The astronaut, seen from the side, flying head-first along `facing` (radians).
static func hopper(ci: CanvasItem, c: Vector2, facing: float, suit: Dictionary, clock: float, scale: float = 1.0, thrust: bool = false) -> void:
	var body := Pal.hex(suit.get("suit", "F4F7FF"))
	var visor := Pal.hex(suit.get("visor", "7DD5FF"))
	var pack := Pal.hex(suit.get("pack", "C6AAFF"))
	ci.draw_set_transform(c, facing, Vector2(scale, scale))
	if thrust:
		var flick := 0.75 + 0.25 * sin(clock * 40.0)
		Draw.triangle(ci, Vector2(-11, -3.5), Vector2(-11, 3.5), Vector2(-11 - 13.0 * flick, 0), Pal.GOLD)
		Draw.triangle(ci, Vector2(-11, -2.0), Vector2(-11, 2.0), Vector2(-11 - 7.0 * flick, 0), Pal.TEXT)
	# backpack, legs, body, helmet (x forward)
	Draw.rounded_rect(ci, Rect2(-10.5, -6.5, 8, 13), Pal.INK, 3.0)
	Draw.rounded_rect(ci, Rect2(-9.2, -5.2, 5.5, 10.4), pack, 2.0)
	var kick := sin(clock * 5.0) * 1.6
	Draw.capsule(ci, Vector2(-5, 3.2), Vector2(-11.5, 5.2 + kick), 5.6, Pal.INK)
	Draw.capsule(ci, Vector2(-5, 3.2), Vector2(-11.5, 5.2 + kick), 3.0, body)
	Draw.capsule(ci, Vector2(-5, -3.2), Vector2(-11.5, -5.2 - kick), 5.6, Pal.INK)
	Draw.capsule(ci, Vector2(-5, -3.2), Vector2(-11.5, -5.2 - kick), 3.0, body)
	Draw.capsule(ci, Vector2(-5.5, 0), Vector2(2, 0), 13.0, Pal.INK)
	Draw.capsule(ci, Vector2(-5.5, 0), Vector2(2, 0), 10.2, body)
	ci.draw_circle(Vector2(4.5, 0), 8.6, Pal.INK)
	ci.draw_circle(Vector2(4.5, 0), 7.0, body)
	Draw.ellipse(ci, Vector2(6.6, 0), Vector2(3.6, 4.8), Pal.INK, 14)
	Draw.ellipse(ci, Vector2(6.8, 0), Vector2(2.6, 3.8), visor, 14)
	ci.draw_circle(Vector2(7.6, -1.6), 1.0, Draw.alpha(Color.WHITE, 0.8))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Trail behind the hopper. `points` oldest first.
static func trail(ci: CanvasItem, points: PackedVector2Array, style: Dictionary, width: float = 5.0) -> void:
	var n := points.size()
	if n < 2:
		return
	var color := Pal.hex(style.get("color", "7DD5FF"))
	match str(style.get("style", "line")):
		"beads":
			for i in range(0, n, 2):
				var k := float(i) / float(n - 1)
				ci.draw_circle(points[i], 1.2 + 2.6 * k, Draw.alpha(color, 0.15 + 0.75 * k))
		"ribbon":
			for i in n - 1:
				var k2 := float(i) / float(n - 1)
				ci.draw_line(points[i], points[i + 1], Draw.alpha(color, 0.1 + 0.6 * k2), width * (0.6 + 1.1 * k2), true)
				ci.draw_line(points[i], points[i + 1], Draw.alpha(Pal.BLUE, 0.1 + 0.5 * k2), width * 0.35 * (0.6 + 1.1 * k2), true)
		_:
			for i in n - 1:
				var k3 := float(i) / float(n - 1)
				ci.draw_line(points[i], points[i + 1], Draw.alpha(color, 0.08 + 0.72 * k3), width * (0.35 + 0.65 * k3), true)


static func fuel_icon(ci: CanvasItem, c: Vector2, r: float, filled: bool) -> void:
	var rect := Rect2(c.x - r * 0.62, c.y - r * 0.8, r * 1.24, r * 1.7)
	Draw.rounded_rect(ci, Rect2(c.x - r * 0.3, c.y - r * 1.08, r * 0.6, r * 0.4), Pal.TEXT_DIM, r * 0.12)
	Draw.rounded_rect(ci, rect, Pal.TEXT_DIM if not filled else Pal.INK, r * 0.3)
	Draw.rounded_rect(ci, rect.grow(-r * 0.16), Pal.BLUE if filled else Pal.SURFACE, r * 0.2)
	if filled:
		ci.draw_polyline(PackedVector2Array([c + Vector2(r * 0.12, -r * 0.5), c + Vector2(-r * 0.2, r * 0.1), c + Vector2(r * 0.16, r * 0.1), c + Vector2(-r * 0.12, r * 0.62)]), Pal.INK, maxf(1.6, r * 0.18), true)


static func stardust_icon(ci: CanvasItem, c: Vector2, r: float, color: Color = Pal.GOLD) -> void:
	Draw.star(ci, c, r, color, r * 0.36, 4)
	ci.draw_circle(c, r * 0.24, Draw.lighten(color, 0.4))
