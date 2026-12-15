#!/usr/bin/env bash
# T5-3 — 대조군: #1 이 같은 대기를 await 하고 응답 → GAP 초 뒤 #2
# 사용: AWS_PROFILE=<개인 프로필> ./scripts/22-aws-await.sh
set -euo pipefail
source "$(dirname "$0")/lib-aws.sh"
GAP="${GAP:-10}"; DELAY_MS="${DELAY_MS:-2000}"
guard_account; fresh_env
start="$(now_ms)"
section "T5-3 호출"
invoke "#1 await" "{\"mode\":\"await\",\"delayMs\":${DELAY_MS}}"
sleep "${GAP}"
invoke "#2 ping" '{"mode":"ping"}'
show_logs "$start"
