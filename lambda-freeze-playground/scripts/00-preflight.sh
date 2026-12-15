#!/usr/bin/env bash
# 목적: 실험 전 준비물 확인 — docker 데몬 · curl · python3 · 포트
# 사용: ./scripts/00-preflight.sh
# 환경변수: LAMBDA_PORT(기본 9000)
set -euo pipefail
source "$(dirname "$0")/lib.sh"

docker info --format 'docker {{.ServerVersion}} ({{.Architecture}})'
command -v curl >/dev/null && echo "curl OK"
command -v python3 >/dev/null && echo "python3 OK"
if lsof -nP -iTCP:"${LAMBDA_PORT}" -sTCP:LISTEN >/dev/null 2>&1; then
  if docker ps --format '{{.Names}}' | grep -qx "${CONTAINER}"; then
    echo "포트 ${LAMBDA_PORT}: 이미 ${CONTAINER} 가 쓰는 중 (괜찮다)"
  else
    echo "포트 ${LAMBDA_PORT} 를 다른 프로세스가 쓴다 — LAMBDA_PORT=9001 처럼 바꿔서 실행한다" >&2; exit 1
  fi
else
  echo "포트 ${LAMBDA_PORT}: 비어 있음"
fi
