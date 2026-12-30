#!/bin/bash
# Test de blueprint in een echte Home Assistant met proeflampen: home-assistant/proef.sh 2026.12.4
set -euo pipefail
cd "$(dirname "$0")"; V="${1:-2026.12.4}"; W="$(mktemp -d)"
python3 -m venv "$W/ha" && . "$W/ha/bin/activate" && pip -q install uv
uv pip install -q "homeassistant==$V" $([[ $V == 2024.* ]] && echo 'josepy<2')
python proef.py "$W"
