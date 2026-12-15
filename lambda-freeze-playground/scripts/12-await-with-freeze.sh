#!/usr/bin/env bash
# T3 — 대조군: 같은 대기를 await 하고 응답 + 얼리기
# 사용: ./scripts/12-await-with-freeze.sh
# 환경변수: GAP(기본 10) · DELAY_MS(기본 2000)
set -euo pipefail
source "$(dirname "$0")/lib.sh"
GAP="${GAP:-10}"; DELAY_MS="${DELAY_MS:-2000}"

fresh_start
since="$(since_mark)"
section "T3 호출"
invoke "#1 await" "{\"mode\":\"await\",\"delayMs\":${DELAY_MS}}"
freeze
sleep "${GAP}"
out="$(mktemp)"
invoke "#2 ping" '{"mode":"ping"}' > "$out" &
pid=$!
sleep 1
unfreeze
wait "$pid"
cat "$out"; rm -f "$out"
show_logs "$since"
