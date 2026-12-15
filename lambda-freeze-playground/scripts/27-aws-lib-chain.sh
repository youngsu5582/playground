#!/usr/bin/env bash
# T5-8 — 실제 Lambda 에서: #1 이 사건과 같은 웹훅 라이브러리로 보내고 기다리지 않고 응답 → 짧은 요청을 GAP 초 간격으로 계속 보낸다.
#        녹을 때마다 시도가 한 걸음씩 나아가고, 10초 타이머가 다음 녹는 순간 시도를 끊는다 → 3번을 다 쓰면 콜백이 err 로 불려 그때의 요청이 죽는다
# 대상:  TARGET=slack(기본, 실제 웹훅 — URL 은 파일에서 읽고 출력하지 않는다) | slow(상대 함수, SLOW_MS 뒤 응답)
# 사용: AWS_PROFILE=<개인 프로필> [TARGET=slow] ./scripts/27-aws-lib-chain.sh   환경변수: GAP(기본 12) · MAX(기본 8)
set -euo pipefail
source "$(dirname "$0")/lib-aws.sh"
GAP="${GAP:-12}"; MAX="${MAX:-8}"; SLOW_MS="${SLOW_MS:-0}"; TARGET="${TARGET:-slack}"
guard_account
case "$TARGET" in
  slow)  URL="$(cd "${ROOT}/terraform" && terraform output -raw slow_url)?delayMs=${SLOW_MS}"; target_label="상대 함수 ${SLOW_MS}ms" ;;
  slack) f="${SLACK_WEBHOOK_FILE:-$HOME/.config/lambda-freeze/slack-webhook-url}"
         [ -r "$f" ] || { echo "웹훅 파일이 없다: $f" >&2; exit 1; }
         URL="$(tr -d '[:space:]' < "$f" | sed -E 's/^(export)?URL=//; s/^["'\'']//; s/["'\'']$//')"
         case "$URL" in https://hooks.slack.com/*) ;; *) echo "웹훅 파일 내용이 https://hooks.slack.com/ 으로 시작하지 않는다" >&2; exit 1 ;; esac
         target_label="실제 Slack 웹훅" ;;
  *)     echo "TARGET 은 slow | slack" >&2; exit 1 ;;
esac
fresh_env
start="$(now_ms)"
section "T5-8 호출 (대상 ${target_label} · 간격 ${GAP}초 · 짧은 요청 최대 ${MAX}개)"
invoke "#1 lib-leak" "{\"mode\":\"lib-leak\",\"url\":\"${URL}\"}"
died=""
for i in $(seq 2 $((MAX + 1))); do
  sleep "${GAP}"
  out="$(invoke "#${i} ping" '{"mode":"ping"}')"
  echo "$out"
  if [ -n "$died" ]; then break; fi
  case "$out" in *Runtime.ExitError*) died="#${i}"; echo "$(now)  ${died} 가 죽었다 — 한 번 더 보내 새 프로세스인지 본다" ;; esac
done
[ -z "$died" ] && echo "$(now)  ${MAX}개 동안 죽은 요청 없음"
show_logs "$start"
