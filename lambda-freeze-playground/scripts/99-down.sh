#!/usr/bin/env bash
# 목적: 정리 — 컨테이너와 이 실험이 만든 이미지를 지운다 (AWS 베이스 이미지는 남는다)
# 사용: ./scripts/99-down.sh
set -euo pipefail
source "$(dirname "$0")/lib.sh"

docker unpause "${CONTAINER}" >/dev/null 2>&1 || true
${COMPOSE} down --rmi local
