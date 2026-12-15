#!/usr/bin/env bash
# T5-6 — 실제 Lambda 에서: #1 이 느린 상대(SLOW_MS 뒤 응답)에게 웹 요청을 보내고 기다리지 않고 응답
#        → (Lambda 가 얼림) → GAP 초 뒤 #2 · #3. 녹은 뒤 콜백이 응답을 받나 오류를 받나 본다
# 케이스: A1 보내자마자 응답 · A2 요청을 다 보낸 뒤 응답
#        B 보내자마자 응답 + 연결 뒤부터 재는 타임아웃 · C 보내자마자 응답 + 보낸 순간부터 재는 타임아웃 (둘 다 TIMEOUT_MS)
# 사용: AWS_PROFILE=<개인 프로필> ./scripts/25-aws-http.sh [A1 A2 B C]
#      환경변수: GAP(기본 10) · SLOW_MS(기본 3000) · TIMEOUT_MS(기본 5000)
set -euo pipefail
source "$(dirname "$0")/lib-aws.sh"
GAP="${GAP:-10}"; SLOW_MS="${SLOW_MS:-3000}"; TIMEOUT_MS="${TIMEOUT_MS:-5000}"
CASES=("$@"); [ ${#CASES[@]} -eq 0 ] && CASES=(A1 A2 B C)
guard_account
SLOW_FN="$(cd "${ROOT}/terraform" && terraform output -raw slow_function_name)"
URL="$(cd "${ROOT}/terraform" && terraform output -raw slow_url)?delayMs=${SLOW_MS}"

for c in "${CASES[@]}"; do
  case "$c" in
    A1) to_label="없음"; payload="{\"mode\":\"http-leak\",\"url\":\"${URL}\"}" ;;
    A2) to_label="없음"; payload="{\"mode\":\"http-leak\",\"url\":\"${URL}\",\"returnAfter\":\"sent\"}" ;;
    B)  to_label="연결 뒤 ${TIMEOUT_MS}ms"; payload="{\"mode\":\"http-leak\",\"url\":\"${URL}\",\"timeoutMs\":${TIMEOUT_MS}}" ;;
    C)  to_label="보낸 순간부터 ${TIMEOUT_MS}ms"; payload="{\"mode\":\"http-leak\",\"url\":\"${URL}\",\"wallTimeoutMs\":${TIMEOUT_MS}}" ;;
    *)  echo "알 수 없는 케이스 $c (A1 · A2 · B · C)" >&2; exit 1 ;;
  esac
  fresh_env
  # 상대를 먼저 데워 둔다 — 콜드 스타트가 SLOW_MS 에 끼지 않게
  ${AWSC} lambda invoke --function-name "${SLOW_FN}" --cli-binary-format raw-in-base64-out \
    --payload '{"queryStringParameters":{"delayMs":"0"}}' /dev/null >/dev/null
  start="$(now_ms)"
  section "T5-6 ${c} 호출 (상대 ${SLOW_MS}ms · 타임아웃 ${to_label} · 간격 ${GAP}초)"
  invoke "#1 http-leak ${c}" "${payload}"
  echo "$(now)  ${GAP}초 대기 — 실제 Lambda 가 알아서 얼린다"
  sleep "${GAP}"
  invoke "#2 ping" '{"mode":"ping"}'
  invoke "#3 ping" '{"mode":"ping"}'
  show_logs "$start"
  LOG_WAIT=0 show_logs "$start" "${SLOW_FN}"
done
