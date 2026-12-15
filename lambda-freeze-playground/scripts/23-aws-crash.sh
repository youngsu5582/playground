#!/usr/bin/env bash
# T5-4 — 실제 Lambda 에서 크래시 전후의 전역 변수 · /tmp
# 사용: AWS_PROFILE=<개인 프로필> ./scripts/23-aws-crash.sh
set -euo pipefail
source "$(dirname "$0")/lib-aws.sh"
guard_account; fresh_env
start="$(now_ms)"
section "T5-4 호출"
invoke "#1 tmp-write" '{"mode":"tmp-write"}'
invoke "#2 tmp-write" '{"mode":"tmp-write"}'
invoke "#3 crash"     '{"mode":"crash"}'
invoke "#4 ping"      '{"mode":"ping"}'
show_logs "$start"
