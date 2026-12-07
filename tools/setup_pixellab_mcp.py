"""Подключить PixelLab MCP к Claude Code (на уровне пользователя, для всех проектов).

1. Скопируйте токен PixelLab (Ctrl+C) на https://www.pixellab.ai/mcp
2. В PowerShell запустите:
       py C:\\slomat-i-pochinit\\tools\\setup_pixellab_mcp.py
   и нажмите Enter, когда скрипт попросит.

Скрипт берёт токен из буфера обмена (на экран его не выводит), делает копию ~/.claude.json
и добавляет в него сервер "pixellab". Токен хранится только в ~/.claude.json на этом ПК,
в репозиторий он не попадает. Потом перезапустите приложение Claude.
"""
import json
import shutil
import string
import subprocess
import time
from pathlib import Path

input("Скопируйте токен PixelLab (Ctrl+C) и нажмите здесь Enter... ")
token = subprocess.run(["powershell", "-NoProfile", "-Command", "Get-Clipboard -Raw"],
                       capture_output=True, text=True, encoding="utf-8").stdout.strip()
if token.lower().startswith("bearer "):
    token = token[7:].strip()
ok = set(string.ascii_letters + string.digits + "-_.~+/=")
if len(token) < 16 or not set(token) <= ok:
    raise SystemExit("В буфере обмена не похоже на токен (пусто, слишком коротко или лишние символы). "
                     "Скопируйте токен ещё раз и повторите. Ничего не изменено.")

cfg = Path.home() / ".claude.json"
data = json.loads(cfg.read_text(encoding="utf-8")) if cfg.exists() else {}
if cfg.exists():
    backup = cfg.with_name(f".claude.json.backup-{time.strftime('%Y%m%d-%H%M%S')}")
    shutil.copy2(cfg, backup)
    print(f"Копия старого файла: {backup}")

data.setdefault("mcpServers", {})["pixellab"] = {
    "type": "http",
    "url": "https://api.pixellab.ai/mcp",
    "headers": {"Authorization": f"Bearer {token}"},
}
tmp = cfg.with_name(".claude.json.tmp-pixellab")
tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
tmp.replace(cfg)
print(f"Готово: PixelLab добавлен (токен {len(token)} символов). Перезапустите приложение Claude.")
