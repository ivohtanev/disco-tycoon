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
