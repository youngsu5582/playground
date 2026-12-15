#!/usr/bin/env bash
# T5-5 — 동시 요청은 환경을 늘리는가: 3초 걸리는 요청 3개를 동시에 → 이어서 하나씩 3개
# 사용: AWS_PROFILE=<개인 프로필> ./scripts/24-aws-concurrency.sh
set -euo pipefail
source "$(dirname "$0")/lib-aws.sh"
guard_account; fresh_env
start="$(now_ms)"
section "T5-5 동시 3개 (각 3초)"
tmpd="$(mktemp -d)"
for i in 1 2 3; do invoke "동시#$i" '{"mode":"await","delayMs":3000}' > "${tmpd}/$i.txt" & done
wait
cat "${tmpd}"/*.txt | grep -v '│'; rm -rf "${tmpd}"
section "이어서 하나씩 3개"
for i in 1 2 3; do invoke "순차#$i" '{"mode":"ping"}' | grep -v '│'; done
LOG_WAIT=5 show_logs "$start" | grep -E 'START|REPORT|Init Duration' || true
