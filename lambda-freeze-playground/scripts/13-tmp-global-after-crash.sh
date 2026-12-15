#!/usr/bin/env bash
# T4 — 크래시 전후의 전역 변수 · /tmp
# #1 · #2 가 /tmp 에 표식을 남기고 → #3 이 요청 안에서 크래시 → #4 에서 counter · pid · /tmp 확인
# 사용: ./scripts/13-tmp-global-after-crash.sh
set -euo pipefail
source "$(dirname "$0")/lib.sh"

fresh_start
since="$(since_mark)"
section "T4 호출"
invoke "#1 tmp-write" '{"mode":"tmp-write"}'
invoke "#2 tmp-write" '{"mode":"tmp-write"}'
invoke "#3 crash"     '{"mode":"crash"}'
invoke "#4 ping"      '{"mode":"ping"}'
show_logs "$since"
