# Передача арта (Codex → Claude Code)

| id | папка | размер кадра | anchor | действия + FPS | путь к Godot-экспорту | статус |
|---|---|---|---|---|---|---|
| bahlan | art/pixellab/bahlan/v5/ (вариант A) | 76–84 × 88–92 | низ по центру | idle, walk, run (кадры 1–8), jump, hurt, strike, throw (9 кадров); 80 мс; только east | data/hero_sprites.json | подключён |
| gvozdev | art/pixellab/gvozdev/v5/ (вариант B) | 84×84 | низ по центру | idle, walk, run (кадры 1–8), jump, hurt, strike, throw (9 кадров); 80 мс; только east | data/hero_sprites.json | подключён |
| objects | art/pixellab/objects/ (raw, calib, anim) → art/objects/ | разный, обрезано по содержимому | data/object_sprites.json | статичные; рычаг 2 состояния, мышь 4 кадра | data/object_sprites.json | подключён |
| foreman / auditor / boss | art/pixellab/enemies/ → art/enemies/ | 46×44 / 48×39 / 84×90 | низ по центру (аудитор — центр) | см. art/pixellab/enemies.json; 80 мс | data/object_sprites.json | подключён |
| backgrounds | art/pixellab/backgrounds/ → art/backgrounds/ | 328–340×176–192, ×2 в игре | — | — | data/backgrounds.json | подключён |
