#!/usr/bin/env bash
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${REA_SMOKE_DIR:-/tmp/rea-smoke}"
ENV_FILE="${REA_ARENA_WORK:-/tmp/rea-arena}/env.sh"
[[ -f "$ENV_FILE" ]] || { echo "FATAL: $ENV_FILE not found; run bash tools/arena-setup.sh first" >&2; exit 1; }
source "$ENV_FILE"
cd "$REPO"

rm -rf "$OUT" && mkdir -p "$OUT/electron-boundary"
node --input-type=module -e "import { writeElectronBoundaryFixture } from './tests/fixtures/electronBoundaryApplication.ts'; await writeElectronBoundaryFixture('$OUT/electron-boundary');" 2>/dev/null

node scripts/rea.mjs analyze-javascript-application "$OUT/electron-boundary" --detail complete --json >"$OUT/evidence.json" 2>"$OUT/analyze.err"

python3 - "$OUT/evidence.json" <<'PY'
import json, sys
from collections import Counter
d = json.load(open(sys.argv[1]))
g = d["normalized_result"]["graph"]
print("evidence_id:", d["evidence_id"])
print("nodes:", len(g["nodes"]), "| kinds:", dict(Counter(n["kind"] for n in g["nodes"]).most_common()))
print("integrity_contradictions:", d["normalized_result"].get("integrity_contradictions"))
PY
echo "evidence written to $OUT/evidence.json"
