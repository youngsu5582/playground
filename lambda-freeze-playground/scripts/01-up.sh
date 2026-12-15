#!/usr/bin/env bash
# 목적: 이미지를 빌드하고 컨테이너를 띄운다 (첫 실행은 AWS 베이스 이미지를 받는다)
# 사용: ./scripts/01-up.sh
set -euo pipefail
source "$(dirname "$0")/lib.sh"

${COMPOSE} build
fresh_start
docker ps --filter "name=${CONTAINER}" --format '{{.Names}}  {{.Status}}  {{.Ports}}'
