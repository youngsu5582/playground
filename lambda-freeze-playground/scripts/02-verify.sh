#!/usr/bin/env bash
# 목적: 장치 확인 — ① 핸들러가 응답하는가 ② 얼린 채 보낸 요청이 녹인 뒤 처리되는가
#       (실험 결과가 아니라 "실험 장치가 동작하는지"만 본다)
# 사용: ./scripts/02-verify.sh
set -euo pipefail
source "$(dirname "$0")/lib.sh"

fresh_start
section "① 기본 호출"
invoke "ping" '{"mode":"ping"}'

section "② 얼린 동안 보낸 요청이 녹인 뒤 처리되는가"
freeze
out="$(mktemp)"
invoke "ping(얼린 채 보냄)" '{"mode":"ping"}' > "$out" &
pid=$!
sleep 2
unfreeze
wait "$pid"
cat "$out"; rm -f "$out"
echo
echo "두 호출 모두 HTTP 200 이면 장치 OK"
