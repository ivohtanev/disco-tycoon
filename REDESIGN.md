# Visual Redesign - Neon Noir Atmosphere

Branch: `redesign/visual-atmosphere`

## 1. Design brief

The venue should read as a dark nightclub drawn with light, not as flat colored
boxes:

- the floor is pure or near-pure black;
- the venue boundary is clearly drawn so the play space is obvious;
- the bar, tables, VIP booths and DJ equipment have black / near-black fills;
- objects are recognised by glowing outlines, lines and minimal light accents;
- outline color and shape carry each object's character;
- upgrades may add richer light and color effects without heavy textures.

Outlines are not technical borders - they are the main visual language of the
bar, tables, DJ zone and everything else.

Atmosphere reference: **Animal Well** (dark layered lighting, limited palette,
rim-lit silhouettes, dithering, bloom, subtle CRT).

## 2. Skill check

The currently installed skills are `opencode` and `report`. Neither covers game
art direction or visual design, so no skill is loaded for this task; research
and implementation are done directly.

## 3. Research findings

### 3.1 Neon-noir UI principles

Sources:

- Cyberpunk Neon Noir design notes - <https://designmd.app/library/cyberpunk-neon-noir>
- Cyberpunk UI - <https://designmd.app/library/cyberpunk-ui>
- Neon-Noir UI skill notes - <https://hostedmcp.org/skills/izynu/ochrelle-cyberpunk>
- Neo-Tokyo 2099 style guide - <https://designbycurio.com/learn/neo-tokyo-2099-cyberpunk>
- Cyberpunk 2077 screen UI analysis - <https://designbycurio.com/learn/cyberpunk-2077-screen>

Key rules:

1. **Darkness is the canvas.** At least ~90% of the view is near-black. Neon is
   the exception, not the fill.
2. **Brutal palette limit.** Two or three neon accents per view, not a rainbow.
   Cyan reads as signal/information, magenta as action/heat/danger, yellow as
   key data, lime as success/growth.
3. **Neon is light, not paint.** Hairline borders, status dots, key labels and
   one glowing element per region. Large neon fills are rare and small.
4. **Surfaces are layered near-blacks**, usually with a blue cast
   (`#0B0F14`, `#121821`, `#1A2230`), never random grays.
5. **Glow is expensive.** Glow on everything removes contrast and looks cheap.
   Body text never glows. Glow is for accents, active/hover states and edges.
6. **Contrast floor.** Body text must stay >= 4.5:1; muted text has an absolute
   floor. Neon must not be the only carrier of meaning.
7. **Effects stay quiet under content.** Scanlines/grain at 3-4%, no flicker
   above 3 flashes/sec, no continuous glitch loops.
8. **Square or chamfered geometry.** Sharp, technical, L-bracket corner marks;
   rounded cards read as consumer software.
9. **Motion:** 150-250 ms ease-out for state changes; glow pulses 3 s+ or
   static.

Common failure modes to avoid: neon rainbow, glow everywhere, gray-on-dark
walls of text, effects over legibility, looping glitch/flicker.

### 3.2 Animal Well atmosphere

Sources:

- Billy Basso interview excerpts (Unity discussion) -
  <https://discussions.unity.com/t/animal-well-graphics-breakdown-reflective-textures-for-sprites/938047>
- PlayStation Blog rendering breakdown -
  <https://blog.playstation.com/2022/07/20/how-animal-well-taps-into-ps5-hardware-to-elevate-2d-pixel-art-platforming/>
- Game Developer: home-brewed engine -
  <https://www.gamedeveloper.com/design/why-animal-well-s-home-brewed-engine-was-key-to-its-success>
- Game Developer: pixel art and animation -
  <https://www.gamedeveloper.com/art/creature-feature-the-surreal-pixel-art-and-animation-of-animal-well>
- How a frame of Animal Well is rendered (YouTube, FibbWare) -
  <https://www.youtube.com/watch?v=HtaleVLNws8>

Techniques that matter for us:

- **Limited palette** built around purples, greens and blues. New effects are
  forced back into the same few colors.
- **Thresholded lighting, no smooth gradients.** Dithering is used to suggest
  more colors than actually exist.
- **Layered lighting.** Foreground and background are tinted separately; light
  layers composite into the final image.
- **Rim light shader.** Everything sits in shadow but the edges are highlighted.
  This single effect defined the look: silhouettes read against the dark.
- **Normal maps on background art** give flat 2D surfaces a 3D response to
  moving lights.
- **Fluid simulation** for smoke and water, particles for sparkle, bloom on the
  brightest pixels, and a subtle CRT pass (chromatic offset, slight blur,
  scanlines that affect bright pixels the least).
- **Darkness as mystery.** Large parts of the frame are obscured; black may hide
  something.

### 3.4 Godot 4.8 implementation notes

Sources:

- CanvasItem shader reference -
  <https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/canvas_item_shader.html>
- Godot forum: bloom on Line2D -
  <https://forum.godotengine.org/t/can-i-add-a-bloom-effect-on-a-line-2d/128011>
- Godot Shaders: Laser Blaster Glow -
  <https://godotshaders.com/shader/laser-blaster-glow/>
- How 2 Glow in 2D (forum) -
  <https://godotforums.org/d/37660-how-2-glow-in-2d-looking-at-the-2d-glow-demo-project>
- Pixel Dreamer Studio VFX notes -
  <https://www.pixeldreamerstudio.com/learn/>
- GDQuest outline / x-ray shaders -
  <https://deepwiki.com/gdquest-demos/godot-shaders/3.1.3-outline-and-x-ray-effects>
- GradientTexture2D -
  <https://docs.godotengine.org/en/stable/classes/class_gradienttexture2d.html>

For this project:

- **2D bloom** needs a `WorldEnvironment` with Glow enabled, its Background
  Mode set to **Canvas**, and `rendering/viewport/hdr_2d = true` so drawn colors
  can exceed 1.0. Colors with raw values > 1.0 (HDR) bloom.
- In `fragment()`, `COLOR` already contains `TEXTURE * vertex color * modulate`,
  so a shader can post-process without re-sampling the texture.
- `Line2D` + a gradient + `CanvasItemMaterial` with additive blend is a cheap
  neon tube; a glow shader can be applied on top.
- Outline shaders sample the alpha of neighbouring pixels; growing the quad in
  `vertex()` avoids clipping the outline at the texture edges.
- One shared `ShaderMaterial` plus per-object **instance uniforms** gives each
  sign its own color and flicker seed without duplicating materials.
- Shadows/drop shadows are the wrong lighting model: dark panels step up from
  black and active elements emit outer glow.

### 3.5 How a neon tube is built (color technique)

Sources:

- Three-layer neon glow - <https://andrewdetwiler.com/sdf/notes/three-layer-glow/>
- How to draw a neon effect - <https://gambitstudiotech.com/en/guides/how-to-draw-neon-effect/>
- How to draw neon in Procreate - <https://www.styleframe.ai/blog/how-to-draw-neon-in-procreate>
- Adobe: neon text effect - <https://www.adobe.com/learn/illustrator/web/create-neon-text>
- Neon glow in After Effects - <https://olafmotion.com/tutorials/how-to-create-a-neon-glow-effect-in-after-effects/>

A believable neon element is **three glow layers plus a crisp edge**, not one
blur:

1. **Wide ambient bath** - radius ~4r, gain ~0.4. This is the room being lit by
   the sign, not the sign itself.
2. **Tube halo** - radius ~1r, gain ~2. The part a viewer would point at.
3. **Hot core** - radius ~0.3r, gain ~6, deliberately clipping above 1.0.
4. **Crisp edge** - a thin fixed-width stroke that keeps the geometry readable
   after the glow.

Color rules:

- Never `mix(hue, white)`: it desaturates into a gray dot. Multiply the
  saturated hue by a large gain and let the tonemapper/bloom whiten the core.
  Different channels clip at different times, which is exactly the
  hue-in-halo / white-in-core look of real neon.
- The halo stays saturated; the outer bath may shift toward a neighbouring hue.
- One or two hues per sign. Six colors read as a coloring book.
- The halo fades out; it never ends on a hard line.
- Keep the background dark but never pure black - light needs something to
  spill onto.
- Wide dim layers band in 8-bit output; dither before the final write if we
  add them procedurally.

### 3.6 Gradients, textures and light animation in Godot

- `draw_polyline_colors()` and `draw_multiline_colors()` take per-point colors,
  so a neon tube can shift hue along its length with one draw call.
- `Gradient.sample(offset)` gives the color at any point; `GradientTexture2D`
  with `FILL_RADIAL` and `use_hdr = true` is the engine-native way to make a
  soft radial glow texture without importing an asset. The same texture is the
  standard `PointLight2D` falloff.
- A radial glow texture drawn with a per-object modulate is a cheap "pool of
  light" on the floor; no heavy textures are needed.
- `CanvasModulate` tints the whole canvas for a night pass; `PointLight2D` adds
  real light where a texture reaches.
- Animate light with slow pulses (3-5 s), a travelling highlight along a tube,
  or event-driven flickers - never a continuous fast flicker.
- Cache generated textures and gradients; do not rebuild them per frame.

### 3.7 Chosen object techniques

| Element | Technique |
| --- | --- |
| Bar | Gradient tube along the counter + bottle ticks + standing-slot dots + floor pool |
| Table | Gradient ellipse ring + seat dots from `SeatingGeometry` + centre lamp |
| VIP | Magenta-violet ellipse + diamond lattice + slower halo pulse |
| DJ | Violet-cyan booth frame + animated equalizer bars with gradient |
| Boundary | HDR outline + corner brackets (done) |
| Floor light | Cached radial `GradientTexture2D`, tinted per object |


## 4. Visual grammar

### 4.1 Hierarchy (highest to lowest light budget)

1. **Venue boundary** - the space must always be readable.
2. **Interactive objects** - bar, tables, VIP, DJ.
3. **Guests and payment feedback**.
4. **Grid, access points, debug overlays**.

### 4.2 Object identities

| Object | Outline color | Shape language | Accent |
| --- | --- | --- | --- |
| Venue boundary | cool white-blue `#8FD8FF` | thin frame + corner brackets | faint outer haze |
| Bar | cyan `#2DE2E6` | long horizontal frame, double top line | glass ticks / bottle dots |
| Table | lime `#A3E635` | rounded ring / rectangle | seat ticks from seating geometry |
| VIP booth | magenta `#FF2A6D` | chamfered corners, inner diamond | slow halo pulse |
| DJ zone | violet `#A78BFA` | vertical equalizer bars | animated waveform |
| Entrance | mint `#4ADE80` | chevrons pointing inward | soft floor glow |
| Guest | warm off-white, wealth tint | small silhouette icon | gold pulse when paying |

### 4.3 Palette tokens

```text
floor            #04050A
floor_grid       #0B1020  (very low alpha)
panel            #0D1019
panel_border     #1D2433
ink              #E8F0F2
muted            #8FA3B0
cyan             #2DE2E6
magenta          #FF2A6D
lime             #A3E635
violet           #A78BFA
gold             #FACC15
mint             #4ADE80
```

Neon surface coverage target: under 10% of the venue pixels. Most of the frame
is black.

### 4.4 Glow budget

- Core outline: 2 px, full color.
- Soft halo: 1-2 wider strokes at 15-25% alpha, or HDR color picked up by bloom.
- One accent animation per object at most.
- No glow on labels or body text.

### 4.5 Motion

- Object accents breathe on a 3-5 s sine, never faster.
- Payment popups: pop-settle-float-fade (already implemented with Tween).
- Guest walking: existing AnimationLibrary clips.
- No flicker loops; a rare, short flicker only on an event (e.g. upgrade bought).

## 5. Implementation plan

- [x] **R1 - Dark stage and venue boundary.** Near-black floor, dim grid, clear
      boundary frame with corner brackets, entrance chevrons.
- [x] **R2 - Object wireframes.** Black fills, per-type glowing outlines with
      layered strokes, type-specific interior accents.
- [x] **R3 - 2D bloom.** Enable HDR 2D, add a `WorldEnvironment` with Canvas
      background glow, tune threshold/intensity so only outlines bloom.
- [ ] **R4 - Guests and payments.** Wealth rim light, payment pulse, popup
      polish; keep icons readable.
- [ ] **R5 - Atmosphere pass.** Palette-limited background haze, vignette,
      optional dither/scanline shader at very low strength.
- [ ] **R6 - Upgrade-driven richness.** Object glow intensity/extra accents
      follow upgrade levels.
- [ ] **R7 - UI theme alignment.** Panels, shop and HUD to the same near-black
      blue-cast palette.
- [ ] **R8 - Verification.** Headless suites + captured screenshots of the
      menu, developer mode and running game.

## 6. Progress log

### R1/R2/R3 - Dark stage, wireframes and bloom (done)

- `VenueCanvas` palette moved to near-black (`#04050A` floor, `#070912` venue)
  with a dim blue-gray grid.
- Venue boundary: layered HDR stroke + 18 px corner brackets in `#8FD8FF`.
- Entrance: mint outline, soft fill and inward chevrons.
- Objects: black fill, layered halo/core outline per type, inner accent ring,
  plus type-specific interior detail:
  - bar: double top line and glass/bottle ticks;
  - table: inner ellipse;
  - VIP: ellipse plus diamond;
  - DJ: animated equalizer bars driven by `_anim_time`.
- Object type colors: bar cyan, table lime, VIP magenta, DJ violet.
- `WorldEnvironment` with Glow enabled, Canvas background and additive blend;
  `rendering/viewport/hdr_2d=true` in project settings so HDR outlines bloom.
- The existing neon vignette shader stays on the canvas.

### R2 refinement - gradients, textures and light layers (done)

Following the neon-tube research in 3.5/3.6:

- Per-type `Gradient` resources built in code: bar cyan -> ice blue -> violet,
  table lime -> mint, VIP magenta -> pink -> violet, DJ violet -> cyan.
- One reusable radial `GradientTexture2D` (HDR, 128x128) is tinted per object and
  drawn as a soft floor light pool at 13% alpha - a texture without importing
  an asset.
- Every neon element is drawn in pass order: wide ambient bath (alpha 5%),
  tube halo (30%), hot HDR core (>1.0, picked up by bloom).
- `draw_polyline_colors()` carries the gradient along each tube; the bar counter,
  shelf and table rings are separate tubes.
- Bar interior: overhang line, bottle shelf with varying bottle heights, tap
  dots, stool dots and the individual standing-slot positions.
- Table/VIP interior: ellipse ring, one tick + dot per real seat from
  `SeatingGeometry`, a pulsing centre lamp and a VIP diamond.
- DJ: seven animated equalizer bars with a gradient and a booth deck line.
- Palette stays within the tokens in 4.3; no new hues were introduced.
- Verified with real 1680x960 captures at 60 FPS.

### R2c - Textures, animated color flow and table redesign (done)

- Generated all textures procedurally with engine types (no downloaded assets):
  - `FastNoiseLite` -> `NoiseTexture2D` for floor grain and a large-scale haze;
  - an 8x8 Bayer matrix baked into an `ImageTexture` for ordered dithering.
- The floor gets haze, grain and a faint dither layer; the boundary gets
  dithered edge strips; object interiors get tinted grain + dither.
- 48 deterministic dust motes drift slowly inside the venue.
- Outlines now **flow**: each gradient is sampled at
  `fposmod(t + _anim_time * speed, 1)`, so colors travel along the tubes at
  per-object speeds (bar 0.10, table 0.13, VIP 0.07, DJ 0.16). Gradients are
  cyclic (first stop == last stop) to avoid a wrap jump.
- A marquee pass draws moving bright dashes along every frame, adding a
  second, animated outline texture on top of the tube.
- Frames are chamfered octagons instead of sharp rectangles, subdivided for a
  smooth gradient.
- Tables were redesigned from scratch: no centre circle, no seat markers.
  They are now a layered chamfered frame with nested inner frames, an X inlay,
  corner brackets, surface sparkles and a tinted grain surface.
- VIP adds a backrest with slats, side arms and a small low table; DJ adds two
  speaker stacks with cones; the bar keeps its shelf, bottles, counter, taps and
  glasses.
- The vignette shader now quantizes its falloff through a Bayer 4x4 dither and
  adds a very light CRT scanline that affects bright pixels least.
- Verified with real captures at 60 FPS.

## 7. Design evolution (Design 2-4)

The original neon-noir wireframe direction (Design 1, `b0a60e5`) was
iterated through four merged designs on `main`:

- **Design 2** (`e6f27f6`) - emoji guests, docked shop sidebar, warm floor
  palette. Replaced glowing wireframes with tactile sprites.
- **Design 3** (`a9beb53` + `1f4adbd`) - old slate floor with three moving
  additive RGB floor lights.
- **Design 4** (`a29bc63`) - blurred luminous RGB lights on a seamless glossy
  floor. Merged into `main` at `3b63dee`.

Design 1 read as flat neon wireframes with almost no surface contrast;
Design 4 read as very dark and moody, with blurry RGB blobs and low detail.

## 8. Design 5 - HD neon balance (branch `redesign/design5-hd-neon-balance`)

Target contrast balance is roughly **0.5** between Design 1 (0) and Design 4
(1): crisp, readable and luminous without losing the nightclub mood. Mood
inspiration is **Reactor 118** (reviewed as reference only; every asset is
original and procedurally generated in Godot, nothing copied).

### 8.1 Art direction

- **Palette:** cyan, magenta/pink, amber/gold and lime accents on near-black
  blue-violet surfaces - punchy but limited.
- **Floor:** darker seamless polished obsidian with drifting mineral cloud,
  fine wavy veins, sparse mica flecks; keeps the venue grounded without
  becoming flat.
- **HD textures:** all procedural rasters are generated at 2x resolution
  (`HD := 2`, tile size 64 px) and rendered at `HD_SCALE := 0.5` with linear
  filtering, giving crisp detail at the 32 px grid.
- **Furniture:** original raster art for bar, tables, VIP booth, DJ rig and
  entrance, combined with emissive glow layers.
- **Guest FX:** segment-tinted additive aura rings, per-guest backdrops,
  sparkling accents for wealthy/VIP guests, gold VIP halo, HD drink icons and
  expanded payment bursts/rings.

### 8.2 Modules

- `scripts/ui/visuals/ClubPaint.gd` - shared raster helpers (noise, radial
  fills, normal-map generation, tileable noise).
- `scripts/ui/visuals/ClubTileArt.gd` - HD floor/wall tileset atlas (obsidian,
  VIP carpet, dancefloor base, entrance mat, fluted velvet walls/pillars).
- `scripts/ui/visuals/ClubFurnitureArt.gd` - HD diff/spec/height/glow texture
  pairs for bar, tables, VIP booth, DJ stage, entrance runner/stanchions.
- `scripts/ui/visuals/ClubFxArt.gd` - HD FX textures: guest aura/backdrop,
  VIP halo, sparkles, payment rings, bokeh, cocktail icons, disco ball.
- `scripts/ui/visuals/ClubArtLibrary.gd` - cached facade delegating to the
  generators above and keeping fallbacks for guest/staff/emotion textures.
- `assets/shaders/reactor_orb.gdshader` - additive hot-core orb with dashed
  concentric rings, tilted orbit and travelling sparks.
- `assets/shaders/reactor_rings.gdshader` - additive tilted orbital ellipses,
  beads and pulse ripples in the four-colour palette.
- `assets/shaders/disco_floor.gdshader` - crisp chamfered cyan/magenta/amber/
  lime LED tiles, hot diamonds and beat pulse.
- `scripts/ui/visuals/VenueWorld2D.gd` - HD tileset scaling, additive glow
  layers, PointLight2D energy tuning, dancefloor rig, particles and per-guest
  FX wiring.
- `assets/shaders/club_postprocess.gdshader` - retuned bloom
  (`threshold 0.60`, `strength 0.36`, `spread 2.1`), vignette 0.20,
  chromatic aberration 0.18, scanlines 0.012.

### 8.3 Verification

- `tests/game_smoke.gd` - GAME SMOKE PASSED.
- `tests/run_game_tests.gd` - ALL GAME TESTS PASSED (239 checks).
- `tests/run_tests.gd` - ALL TESTS PASSED (1278 checks).
- `tests/capture_screens.gd` - menu, bar placement, running, full club,
  DJ shop and developer screens captured at 1680x960 and reviewed against the
  Reactor 118 mood reference; full venue renders at ~60 FPS on GL
  compatibility.
