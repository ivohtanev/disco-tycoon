extends RefCounted

## Procedural HD glow, guest aura, sparkle and icon textures for the venue.
## All textures are white-on-alpha so they can be tinted additively at runtime.

const P = preload("res://scripts/ui/visuals/ClubPaint.gd")


static func guest_aura_texture(size_px: int = 64) -> ImageTexture:
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var half := float(size_px) * 0.5
	for y in size_px:
		for x in size_px:
			var px := (float(x) + 0.5 - half) / half
			var py := (float(y) + 0.5 - half) / half
			var r := sqrt(px * px + py * py)
			if r > 1.0:
				continue
			var ang := atan2(py, px)
			# Crisp neon orbit ring with four brighter cardinal nodes.
			var ring := smoothstep(0.085, 0.015, absf(r - 0.74))
			var ring_halo := exp(-pow((r - 0.74) / 0.17, 2.0)) * 0.38
			var nodes := ring * maxf(0.0, cos(ang * 4.0 + 0.78)) * 0.75
			# Dashed inner arc segments add motion-friendly detail.
			var dashes := smoothstep(0.04, 0.01, absf(r - 0.54)) * maxf(0.0, sin(ang * 6.0)) * 0.55
			# Soft inner pool of light under the guest.
			var pool := pow(clampf(1.0 - r / 0.72, 0.0, 1.0), 1.7) * 0.30
			var a := clampf(ring * 0.92 + ring_halo + nodes + dashes + pool, 0.0, 1.0)
			# Keep the very rim of the quad clean so the ring never clips.
			a *= 1.0 - smoothstep(0.90, 1.0, r)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


static func vip_halo_texture(size_px: int = 96) -> ImageTexture:
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var half := float(size_px) * 0.5
	for y in size_px:
		for x in size_px:
			var px := (float(x) + 0.5 - half) / half
			var py := (float(y) + 0.5 - half) / half
			var r := sqrt(px * px + py * py)
			if r > 1.0:
				continue
			var ang := atan2(py, px)
			# Outer thin ring + rotating dotted crown ring.
			var outer := smoothstep(0.04, 0.012, absf(r - 0.80))
			var outer_halo := exp(-pow((r - 0.80) / 0.10, 2.0)) * 0.30
			var crown := 0.0
			for i in 8:
				var a := float(i) * TAU / 8.0
				var d := Vector2(px - cos(a) * 0.80, py - sin(a) * 0.80).length()
				crown += exp(-d * d * 900.0) * 0.95
			var inner := smoothstep(0.045, 0.012, absf(r - 0.58)) * (0.35 + 0.45 * maxf(0.0, sin(ang * 3.0)))
			# Four diagonal rays (star sparkles) outside the crown.
			var rays := 0.0
			for i in 4:
				var a := float(i) * TAU / 4.0 + PI * 0.25
				var dir := Vector2(cos(a), sin(a))
				var along := px * dir.x + py * dir.y
				var across := absf(-px * dir.y + py * dir.x)
				if along > 0.80 and along < 0.99:
					rays += exp(-across * across * 900.0) * (1.0 - smoothstep(0.86, 0.99, along))
			var soft := pow(clampf(1.0 - r / 0.72, 0.0, 1.0), 2.0) * 0.22
			var a_total := clampf(outer * 0.85 + outer_halo + crown + inner + rays * 0.9 + soft, 0.0, 1.0)
			a_total *= 1.0 - smoothstep(0.92, 1.0, r)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a_total))
	return ImageTexture.create_from_image(img)


static func guest_backdrop_texture(size_px: int = 48) -> ImageTexture:
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var half := float(size_px) * 0.5
	for y in size_px:
		for x in size_px:
			var px := (float(x) + 0.5 - half) / half
			var py := (float(y) + 0.5 - half) / half
			var r := sqrt(px * px + py * py)
			if r > 1.0:
				continue
			# Soft contact shadow that keeps emoji faces readable over light.
			var body := 1.0 - smoothstep(0.38, 0.96, r)
			var a := pow(body, 1.25) * 0.92
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


static func sparkle_texture(size_px: int = 32) -> ImageTexture:
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var half := float(size_px) * 0.5
	for y in size_px:
		for x in size_px:
			var px := (float(x) + 0.5 - half) / half
			var py := (float(y) + 0.5 - half) / half
			var r := sqrt(px * px + py * py)
			if r > 1.0:
				continue
			var streak_h := exp(-absf(py) * 16.0 - absf(px) * 2.6)
			var streak_v := exp(-absf(px) * 16.0 - absf(py) * 2.6)
			var core := exp(-(px * px + py * py) * 26.0)
			var a := clampf(streak_h * 0.8 + streak_v * 0.8 + core * 1.2, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


static func payment_ring_texture(size_px: int = 96) -> ImageTexture:
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var half := float(size_px) * 0.5
	for y in size_px:
		for x in size_px:
			var px := (float(x) + 0.5 - half) / half
			var py := (float(y) + 0.5 - half) / half
			var r := sqrt(px * px + py * py)
			if r > 1.0:
				continue
			var ang := atan2(py, px)
			var ring := smoothstep(0.07, 0.015, absf(r - 0.78))
			var halo := exp(-pow((r - 0.78) / 0.12, 2.0)) * 0.45
			var inner := pow(clampf(1.0 - r / 0.75, 0.0, 1.0), 2.0) * 0.18
			var ticks := smoothstep(0.09, 0.02, absf(r - 0.62)) * maxf(0.0, sin(ang * 8.0)) * 0.55
			var a := clampf(ring + halo + inner + ticks, 0.0, 1.0)
			a *= 1.0 - smoothstep(0.92, 1.0, r)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


static func particle_dot_texture(size_px: int = 24) -> ImageTexture:
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var half := float(size_px) * 0.5
	for y in size_px:
		for x in size_px:
			var px := (float(x) + 0.5 - half) / half
			var py := (float(y) + 0.5 - half) / half
			var r := sqrt(px * px + py * py)
			if r > 1.0:
				continue
			var core := exp(-r * r * 18.0)
			var halo := pow(1.0 - r, 2.0) * 0.55
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(core + halo, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


static func bokeh_texture(size_px: int = 32) -> ImageTexture:
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var half := float(size_px) * 0.5
	for y in size_px:
		for x in size_px:
			var px := (float(x) + 0.5 - half) / half
			var py := (float(y) + 0.5 - half) / half
			var r := sqrt(px * px + py * py)
			if r > 1.0:
				continue
			var disc := smoothstep(1.0, 0.80, r) * (0.42 + 0.20 * smoothstep(0.2, 0.85, r))
			var rim := exp(-pow((r - 0.84) / 0.07, 2.0)) * 0.45
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(disc + rim, 0.0, 0.85)))
	return ImageTexture.create_from_image(img)


static func drink_icon_texture(variant: int = 0) -> ImageTexture:
	var w := 32
	var h := 40
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var palette := [
		[Color("#22d3ee"), Color("#a5f3fc"), Color("#fbbf24")],
		[Color("#ff4fa8"), Color("#ffd1e8"), Color("#a3e635")],
		[Color("#a3e635"), Color("#e8ffb0"), Color("#f472b6")],
		[Color("#fbbf24"), Color("#fff0b3"), Color("#22d3ee")],
	]
	var cols: Array = palette[variant % palette.size()]
	var liquid: Color = cols[0]
	var ice: Color = cols[1]
	var garnish: Color = cols[2]
	var cx := 16

	# Coupe bowl silhouette (wide shallow V).
	var top_y := 6
	var bowl_h := 15
	for i in bowl_h:
		var t := float(i) / float(bowl_h - 1)
		var half_w := int(round(12.0 * (1.0 - t * 0.92)))
		var y := top_y + i
		if half_w < 1:
			continue
		# Glass body
		P.fill_rect(img, cx - half_w, y, half_w * 2, 1, Color(0.82, 0.92, 1.0, 0.42))
		# Liquid fill (slightly inset, starts a few rows below the rim)
		if i >= 3:
			var lw := maxi(0, half_w - 1)
			P.fill_rect(img, cx - lw, y, lw * 2, 1, Color(liquid.r, liquid.g, liquid.b, 0.96))
			if i == 3:
				P.fill_rect(img, cx - lw, y, lw * 2, 1, ice)
			# Left highlight column
			P.fill_rect(img, cx - lw, y, maxi(1, lw / 4), 1, Color(ice.r, ice.g, ice.b, 0.55))
	# Rim highlight
	P.fill_rect(img, cx - 12, top_y, 24, 2, Color("#f4fbff"))
	P.fill_rect(img, cx - 11, top_y, 10, 1, Color(0.76, 0.95, 1.0, 0.90))
	# Stem and foot
	P.fill_rect(img, cx - 1, top_y + bowl_h, 2, 12, Color("#dbe8fa"))
	P.fill_rect(img, cx - 1, top_y + bowl_h, 1, 12, Color("#ffffff"))
	P.fill_rect(img, cx - 7, top_y + bowl_h + 12, 14, 2, Color("#d3e2f6"))
	P.fill_rect(img, cx - 5, top_y + bowl_h + 14, 10, 1, Color("#93a7c6"))
	# Bubbles
	P.fill_circle(img, cx - 4, top_y + 8, 1, Color(1, 1, 1, 0.72))
	P.fill_circle(img, cx + 3, top_y + 11, 1, Color(1, 1, 1, 0.60))
	P.fill_circle(img, cx + 6, top_y + 7, 1, Color(1, 1, 1, 0.55))
	# Cocktail pick + garnish
	P.draw_line(img, cx + 5, top_y + 6, cx + 12, top_y - 6, 1.6, Color("#f4d78c"))
	P.fill_circle(img, cx + 12, top_y - 7, 3, garnish)
	P.fill_circle(img, cx + 11, top_y - 8, 1, Color(1, 1, 1, 0.85))
	return ImageTexture.create_from_image(img)


static func disco_ball_texture(size_px: int = 56) -> ImageTexture:
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := float(size_px) * 0.5
	var radius := c - 1.5
	var facet_cols := [
		Color("#e2e8f0"), Color("#94a3b8"), Color("#67e8f9"), Color("#f0abfc"),
		Color("#fde68a"), Color("#cbd5e1"), Color("#7dd3fc"), Color("#f9a8d4"),
	]
	for y in size_px:
		for x in size_px:
			var dx := float(x) + 0.5 - c
			var dy := float(y) + 0.5 - c
			var d := sqrt(dx * dx + dy * dy)
			if d > radius + 0.7:
				continue
			var nx := clampf(dx / radius, -0.999, 0.999)
			var ny := clampf(dy / radius, -0.999, 0.999)
			var nz := sqrt(maxf(0.0, 1.0 - nx * nx - ny * ny))
			var lon := atan2(nx, nz)
			var lat := asin(clampf(ny, -1.0, 1.0))
			var gu := (lon / PI + 0.5) * 6.0
			var gv := (lat / PI + 0.5) * 8.0
			var cell := Vector2i(int(floor(gu)), int(floor(gv)))
			var col: Color = facet_cols[posmod(cell.x * 3 + cell.y * 5, facet_cols.size())]
			# Facet bevel: edges darker, centers bright.
			var fu := fposmod(gu, 1.0)
			var fv := fposmod(gv, 1.0)
			var bevel := 1.0 - 0.34 * (absf(fu - 0.5) * 2.0 + absf(fv - 0.5) * 2.0) * 0.5
			col = col * bevel
			# Spherical shading + upper-left key highlight.
			var light := clampf(0.40 + nz * 0.48 - ny * 0.20 - nx * 0.18, 0.0, 1.25)
			col = col.lightened(0.0).darkened(clampf(1.0 - light, 0.0, 0.8))
			var spec := pow(clampf(nx * -0.45 + ny * -0.55 + nz * 0.70, 0.0, 1.0), 9.0)
			col = col.lerp(Color(1, 1, 1), spec * 0.85)
			var a := clampf((radius - d) * 1.6 + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(clampf(col.r, 0.0, 1.0), clampf(col.g, 0.0, 1.0),
				clampf(col.b, 0.0, 1.0), a))
	return ImageTexture.create_from_image(img)
