# Run animation options in PixelLab (checked 2026-12-09, round 2)

Source: `search_help(tool="animate_character")` (the tool's full reference, free).

## What exists
| Way | How | Cost (our sizes) | Custom start frame? | Notes |
|---|---|---|---|---|
| **template** | `template_animation_id`: `running-4-frames` (4), `running-6-frames` (6), `running-8-frames` (8); also `running-jump` (8), `running-slide` (6) | 1 gen / direction | no (uses the character's own rotation) | Fixed skeleton motion redrawn onto the character. `ai_freedom` 0-900 lets poses drift from the template. Frame count fixed. |
| **template_action** | `template_action="running"` or `"full sprinting"` on mode v3 or pixminimax | priced like a custom 8-frame clip: 1 gen at 64px | not documented (we used the rotation) | The website's run/sprint presets, the motion text is written by PixelLab for each direction. |
| **skeleton-v3** | `template_animation_id="running-8-frames"` + `motion_adjustments` sliders: `stride` 0-1.5, `arm_swing` 0-1.5, `leg_extension` 0-1, `posture` 0-1 | 3 gen / direction | no | The template on the character's own skeleton, every frame redrawn, colours hold closer. The only way with a real "stronger motion" knob (stride 1.5, leg_extension 1). Also custom poses / library move `{"name":"run","energy":1.4}`. |
| **v3 text** | `action_description` | 1 gen at 64px, 8 or 12 frames | yes | What rounds 1 used. frame_count 4-16 even. |
| **pixminimax** | `action_description`, frames multiple of 4 | 1 gen for 4/8 frames at 64px | yes | Not tried here. |

## Held items
Nothing in the docs promises that a template keeps a held item. Templates and skeleton-v3
follow a generic humanoid skeleton; there is no weapon field ("a held weapon: place the hand
that holds it — there is no weapon field, and nothing is drawn for you"). The character's
held item is part of its picture, so it can survive, shrink or vanish; must be checked frame
by frame. Template and skeleton-v3 cannot take a custom start frame, so Gvozdev starts from
his own east rotation (where the hammer is less clear than in the v5 custom start).

## Tried in round 2 (see fix2.json, sheet_run2.png)
- template `running-8-frames` — both characters
- `template_action="full sprinting"` on v3 — both
- skeleton-v3 `running-8-frames`, stride 1.5, leg_extension 1, arm_swing 0.3 (Gvozdev) / 0.6 (foreman) — both
- v3 text, 8 frames and 12 frames — both
