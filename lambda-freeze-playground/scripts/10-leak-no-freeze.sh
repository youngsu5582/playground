#!/usr/bin/env bash
# T1 — 기다리지 않은 콜백, 얼리지 않음 (로컬 에뮬레이터 기본 동작)
# #1 이 2초 뒤 터지는 타이머를 남기고 응답 → 얼리지 않고 GAP 초 대기 → #2 호출
# 사용: ./scripts/10-leak-no-freeze.sh
# 환경변수: GAP(기본 10) · DELAY_MS(기본 2000)
set -euo pipefail
source "$(dirname "$0")/lib.sh"
GAP="${GAP:-10}"; DELAY_MS="${DELAY_MS:-2000}"

fresh_start
since="$(since_mark)"
section "T1 호출"
invoke "#1 leak" "{\"mode\":\"leak\",\"delayMs\":${DELAY_MS}}"
echo "$(now)  얼리지 않고 ${GAP}초 기다린다 — 타이머는 이 사이(요청이 없는 동안)에 터질 수 있다"
sleep "${GAP}"
invoke "#2 ping" '{"mode":"ping"}'
show_logs "$since"
