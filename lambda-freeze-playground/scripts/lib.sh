#!/usr/bin/env bash
# 공통 함수 — 각 NN-*.sh 가 source 한다 (직접 실행하지 않는다)
# 환경변수: CONTAINER(기본 lambda-freeze) · LAMBDA_PORT(기본 9000)

CONTAINER="${CONTAINER:-lambda-freeze}"
LAMBDA_PORT="${LAMBDA_PORT:-9000}"
URL="http://localhost:${LAMBDA_PORT}/2015-03-31/functions/function/invocations"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE="docker compose -f ${ROOT}/docker-compose.yml"

# 사람이 읽는 시각 (밀리초까지)
now() { python3 -c 'import datetime;print(datetime.datetime.now().strftime("%H:%M:%S.%f")[:-3])'; }
# docker logs --since 용 RFC3339 (UTC)
since_mark() { python3 -c 'import datetime;print((datetime.datetime.now(datetime.timezone.utc)-datetime.timedelta(seconds=1)).strftime("%Y-%m-%dT%H:%M:%S.%fZ"))'; }

section() { printf '\n── %s ──────────────────────────────\n' "$1"; }

# invoke <라벨> <JSON> — 호출 한 번. 시각 · HTTP 코드 · 응답 본문을 한 줄로 찍는다
invoke() {
  local label="$1" payload="$2" tmp code
  tmp="$(mktemp)"
  code="$(curl -s -o "$tmp" -w '%{http_code}' -X POST "$URL" -d "$payload" || echo 'curl-fail')"
  printf '%s  [%s] HTTP %s  %s\n' "$(now)" "$label" "$code" "$(cat "$tmp")"
  rm -f "$tmp"
}

# 에뮬레이터가 요청을 받을 수 있을 때까지 기다린다 (핸들러를 호출하지 않는다 — counter 를 건드리지 않기 위해)
wait_ready() {
  local i
  for i in $(seq 1 30); do
    if curl -s -m 1 -o /dev/null "http://localhost:${LAMBDA_PORT}/"; then return 0; fi
    sleep 1
  done
  echo "에뮬레이터가 30초 안에 뜨지 않았다 — docker logs ${CONTAINER} 를 본다" >&2
  return 1
}

# 새 컨테이너로 시작한다 — counter · /tmp 를 깨끗하게 (restart 는 /tmp 가 남으므로 recreate)
fresh_start() {
  ${COMPOSE} up -d --force-recreate >/dev/null 2>&1
  wait_ready
  echo "$(now)  새 컨테이너로 시작"
}

freeze()   { docker pause "${CONTAINER}" >/dev/null;   echo "$(now)  ❄ freeze (docker pause)"; }
unfreeze() { docker unpause "${CONTAINER}" >/dev/null; echo "$(now)  ☀ thaw   (docker unpause)"; }

show_logs() {
  section "컨테이너 로그 (RIE + 런타임)"
  docker logs --since "$1" "${CONTAINER}" 2>&1 | sed -E 's/^/  /'
}
