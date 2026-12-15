#!/usr/bin/env bash
# T5-2 — 실제 Lambda 에서: #1 이 타이머를 남기고 응답 → (Lambda 가 얼림) → GAP 초 뒤 #2
# 사용: AWS_PROFILE=<개인 프로필> ./scripts/21-aws-leak.sh   환경변수: GAP(기본 10) · DELAY_MS(기본 2000)
set -euo pipefail
source "$(dirname "$0")/lib-aws.sh"
GAP="${GAP:-10}"; DELAY_MS="${DELAY_MS:-2000}"
guard_account; fresh_env
start="$(now_ms)"
section "T5-2 호출"
invoke "#1 leak" "{\"mode\":\"leak\",\"delayMs\":${DELAY_MS}}"
echo "$(now)  ${GAP}초 대기 — 실제 Lambda 가 알아서 얼린다"
sleep "${GAP}"
invoke "#2 ping" '{"mode":"ping"}'
invoke "#3 ping" '{"mode":"ping"}'
show_logs "$start"
