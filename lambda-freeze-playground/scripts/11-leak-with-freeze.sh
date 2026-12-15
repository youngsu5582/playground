#!/usr/bin/env bash
# T2 — 기다리지 않은 콜백 + 얼리기 (Lambda 동작 흉내)
# #1 이 2초 뒤 터지는 타이머를 남기고 응답 → 즉시 얼림 → GAP 초 뒤 #2 를 보내며 녹임
# 사용: ./scripts/11-leak-with-freeze.sh
# 환경변수: GAP(기본 10) · DELAY_MS(기본 2000)
set -euo pipefail
source "$(dirname "$0")/lib.sh"
GAP="${GAP:-10}"; DELAY_MS="${DELAY_MS:-2000}"

fresh_start
since="$(since_mark)"
section "T2 호출"
invoke "#1 leak" "{\"mode\":\"leak\",\"delayMs\":${DELAY_MS}}"
freeze
echo "$(now)  얼린 채 ${GAP}초 — 타이머 시각(${DELAY_MS}ms)은 이미 지나간다"
sleep "${GAP}"
out="$(mktemp)"
invoke "#2 ping" '{"mode":"ping"}' > "$out" &
pid=$!
sleep 1
unfreeze
wait "$pid"
cat "$out"; rm -f "$out"
show_logs "$since"
