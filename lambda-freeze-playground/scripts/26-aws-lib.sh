#!/usr/bin/env bash
# T5-7 — 실제 Lambda 에서: #1 이 사건과 같은 웹훅 라이브러리(slack-node 0.1.8 · 타임아웃 10초 · 3번 시도 · 지연 0)로
#        보내고 기다리지 않고 응답 → (Lambda 가 얼림) → GAP 초 뒤 #2 · #3. 녹은 뒤 재시도가 끼는지 본다
# 케이스: D1 #2 가 짧은 요청(ping) · D2 #2 가 2초 걸리는 요청(await)
# 대상:  TARGET=slow(기본, 상대 함수 · SLOW_MS 뒤 응답) | slack(실제 웹훅 — URL 은 파일에서 읽고 출력하지 않는다)
# 사용: AWS_PROFILE=<개인 프로필> [TARGET=slack] ./scripts/26-aws-lib.sh [D1 D2]
#      환경변수: GAP(기본 12) · SLOW_MS(기본 0) · SLACK_WEBHOOK_FILE(기본 ~/.config/lambda-freeze/slack-webhook-url)
set -euo pipefail
source "$(dirname "$0")/lib-aws.sh"
GAP="${GAP:-12}"; SLOW_MS="${SLOW_MS:-0}"; TARGET="${TARGET:-slow}"
CASES=("$@"); [ ${#CASES[@]} -eq 0 ] && CASES=(D1 D2)
guard_account
SLOW_FN="$(cd "${ROOT}/terraform" && terraform output -raw slow_function_name)"
case "$TARGET" in
  slow)  URL="$(cd "${ROOT}/terraform" && terraform output -raw slow_url)?delayMs=${SLOW_MS}"; target_label="상대 함수 ${SLOW_MS}ms" ;;
  slack) f="${SLACK_WEBHOOK_FILE:-$HOME/.config/lambda-freeze/slack-webhook-url}"
         [ -r "$f" ] || { echo "웹훅 파일이 없다: $f" >&2; exit 1; }
         # URL 한 줄 또는 URL=… · 따옴표로 감싼 값도 받는다
         URL="$(tr -d '[:space:]' < "$f" | sed -E 's/^(export)?URL=//; s/^["'\'']//; s/["'\'']$//')"
         case "$URL" in https://hooks.slack.com/*) ;; *) echo "웹훅 파일 내용이 https://hooks.slack.com/ 으로 시작하지 않는다" >&2; exit 1 ;; esac
         target_label="실제 Slack 웹훅" ;;
  *)     echo "TARGET 은 slow | slack" >&2; exit 1 ;;
esac

for c in "${CASES[@]}"; do
  case "$c" in
    D1) second='{"mode":"ping"}'; second_label="#2 ping" ;;
    D2) second='{"mode":"await","delayMs":2000}'; second_label="#2 await 2s" ;;
    *)  echo "알 수 없는 케이스 $c (D1 · D2)" >&2; exit 1 ;;
  esac
  fresh_env
  if [ "$TARGET" = slow ]; then
    ${AWSC} lambda invoke --function-name "${SLOW_FN}" --cli-binary-format raw-in-base64-out \
      --payload '{"queryStringParameters":{"delayMs":"0"}}' /dev/null >/dev/null
  fi
  start="$(now_ms)"
  section "T5-7 ${c} 호출 (대상 ${target_label} · 간격 ${GAP}초 · ${second_label})"
  invoke "#1 lib-leak ${c}" "{\"mode\":\"lib-leak\",\"url\":\"${URL}\"}"
  echo "$(now)  ${GAP}초 대기 — 실제 Lambda 가 알아서 얼린다"
  sleep "${GAP}"
  invoke "${second_label}" "${second}"
  invoke "#3 ping" '{"mode":"ping"}'
  show_logs "$start"
  if [ "$TARGET" = slow ]; then LOG_WAIT=0 show_logs "$start" "${SLOW_FN}"; fi
done
