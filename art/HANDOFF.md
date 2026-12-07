# Передача арта (Codex → Claude Code)

| id | папка | размер кадра | anchor | действия + FPS | путь к Godot-экспорту | статус |
|---|---|---|---|---|---|---|
| bahlan | art/pixellab/bahlan/v3/ | 64x64 (покой); анимации 64x64 и 88x88 | низ по центру | idle_v2 9, walk 6, run 6, jump_v2 9, hurt_v2 9, pickaxe_swing 9, throw_dynamite_v2 9 кадров; 80 мс; только east (влево зеркалит код); список в art/pixellab/bahlan.json → recommended_set | data/hero_sprites.json (собирается кодом в scripts/art/HeroVisual.gd) | подключён |
