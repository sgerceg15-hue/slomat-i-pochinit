# PixelLab MCP — tool recon (2026-12-09)

Account: Tier 1 (Pixel Apprentice), 2000 generations / cycle, reset 2027-01-07, max 8 concurrent jobs.
Prices below are from the tools' own descriptions and `search_help` (free). "gen" = generations.

## Standalone objects / props (transparent background)

| Tool | Sizes | View | Style controls | Colour limit / palette | Style reference | Cost | Notes |
|---|---|---|---|---|---|---|---|
| **create_map_object** (used for calib) | 32–400 px per side, any WxH (basic mode); area cap 400x400 | `side`, `low top-down`, `high top-down` | outline: single color / selective / lineless; shading: flat / basic / medium / detailed; detail: low / medium / high | none | no style image. `background_image` = a piece of a MAP to inpaint INTO (style-match mode, area cap 192x192), not a reference | **1 gen** (32 and 48, confirmed by receipts / help) | ~20–30 s. Transparent bg. No seed, no n variants (1 image). Returns an ordinary object id → `animate_object` works on it |
| create_1_direction_object | square 16–256 | `sidescroller` / `top-down` | — | `max_colors` 2–64, `palette` | `style_images` (up to 8 at ≤85 px) — e.g. a hero east.png | 10 or 15 gen per call | Makes a SHEET of candidates (≤42 px → 64 candidates, ≤85 → 16, ≤170 → 4); `item_descriptions` gives different items in one call → good for a whole prop pack in one style. Review → `select_object_frames` |
| create_object_pro_flash | 16–256, multiples of 4 | side / low / high top-down | via style image | `max_colors`, `palette` | `style_image` (must fit inside canvas) + `style_options` (palette/outline/detail/shading) | 1 direction: 5 gen ≤96 px, 6 ≤208, 9 ≤256 | `seed`. First frame always faces south (viewer) |
| create_8_direction_object | 24–168 square | side / top-down | — | `max_colors`, `palette` | `style_image_base64` or `style_object_id` | 10 / 15 / 25 gen | 8 rotations; overkill for a side-view platformer |
| create_object_state | — | — | edit text | palette | — | 10 gen (1-dir) | Same object in another state (open/broken/lit) |

## Freeform images (props, icons, BACKGROUNDS)

| Tool | Sizes | Controls | Cost | Notes |
|---|---|---|---|---|
| **create_image_pixen** | 16–768 per side, multiples of 4, total area ≤ 512x512 (e.g. **640x360**, 768x340 OK) | view, direction, outline, detail (weak hints), `no_background` (≤256x256 area), seed | **1 gen** | Best cheap option for a **large background / scene** (256–640 px wide) |
| create_image_pixflux | 16–400 per side, area ≤400x400 | view, direction, outline, shading, detail, isometric, `no_background`, seed, `color_image` (forced palette from an image), init_image (img2img) | 1 gen | img2img over our own sprites; forced palette |
| create_image_pro | up to ~0.25 MP (512x512, 688x384 16:9) | `style_image` + `style_copy`, up to 4 labelled `reference_images`, `palette`, `max_colors`, seed, no_background | 10 / 15 / 25 gen per CALL; small canvas → many candidates (32 px: 64, 48: 25, 64: 16, 128: 4, ≥171: 1) | Best quality; good for a big painted background (e.g. 344x192 = 10 gen) |
| create_image_pro_from_style | square = largest style image | 1–4 style images, style_description, palette, max_colors | 10 / 15 / 25 per call | "New enemies in the style of our hero" |
| create_image_pro_flash | 16–256, ×4 | `style_image` + `style_options`, palette, max_colors, seed | 5 ≤96, 6 ≤208, 9 ≤256 | One image |

## Characters

| Tool | Notes | Cost |
|---|---|---|
| **create_character** mode `v3` (used for enemies) | text → humanoid, always 8 directions, up to 256 px; view side/low/high top-down; outline/detail hints (shading ignored in v3); no seed, no style image | 2 gen (16–90 px), 3 (91–128), 4 (129–156)… |
| create_character mode `standard` | 4 or 8 dirs, ≤128 px, outline/shading/detail/proportions | **1 gen at any size** (cheapest) |
| create_character mode `pro` | `style_character_id` (copy our hero's style!), `style_image_url`, palette, max_colors, ≤128 | 10 / 15 / 25 |
| create_character_pro_flash | `n_directions=2` = sidescroller east+west; `style_image` (hero sprite as anchor); `template_id=custom` for non-humanoids (bat!) | ~6–7 gen total |

Non-humanoid bodies (a bat): v3/standard from text always draw two arms + two legs. For a real bat body use create_character_pro_flash(template_id="custom") or draw it with create_image_* and rotate.

## Animation

| Tool | For | Cost |
|---|---|---|
| **animate_object** | any object (incl. create_map_object results) — 1-direction objects animate their one facing; v3 4–16 frames (even), pixminimax up to 40 | v3: ceil(W·H·frames/65536), min **1 gen** (32x32 or 48x48 × 8 frames = 1) |
| animate_image | any loose PNG (≤256), first/last frame pinning | ~1 gen for 64x64×8 |
| animate_character | characters (as used for heroes v5) | 1 gen per 64 px animation |

So: **objects CAN be animated** (lamp swinging, barrel fuse sparkle, winch drum turning) for ~1 gen per animation.

## Tiles / UI / other
- create_sidescroller_tileset: standard 1 gen (16/32 px tiles), pro 15/25 gen with `style_image_url` (paint tiles in our style).
- create_tiles_pro, create_topdown_tileset, create_isometric_tile — not needed for side view.
- create_ui_asset: UI panels 192–688 px, 10/15/25 gen, style image supported.
- Free tools: pixelart_workbench (draw/edit/inspect pixels), reduce_colors, remove_background, wait_for_jobs, search_help, get_balance.

## Recommendation
- Props: **create_map_object, view=side** — 1 gen each, fast, transparent. If a whole prop pack must share one look, try create_1_direction_object with `item_descriptions` + `style_images=[hero east.png]` (10 gen for many items).
- Big backgrounds: **create_image_pixen** (1 gen, up to 640x360) for drafts, create_image_pro 344x192 (10 gen) for a final.
- Enemies matching heroes: v3 (cheap) or `pro` with `style_character_id` = Bahlan's character id for a guaranteed style match.
