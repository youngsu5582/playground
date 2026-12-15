#!/usr/bin/env bash
# 실제 Lambda 실험 공통 함수 — 2x-*.sh 가 source 한다
# 환경변수: AWS_PROFILE(필수, 개인 계정) · AWS_REGION(기본 ap-northeast-2) · FN(기본 lambda-freeze-playground)

: "${AWS_PROFILE:?AWS_PROFILE 을 개인 계정 프로필로 지정한다 (예: AWS_PROFILE=xxx ./scripts/20-aws-up.sh)}"
AWS_REGION="${AWS_REGION:-ap-northeast-2}"
FN="${FN:-lambda-freeze-playground}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FORBIDDEN_ACCOUNTS="${FORBIDDEN_ACCOUNTS:-}"   # 리소스를 만들면 안 되는 계정 번호 (공백으로 구분, 예: 회사 계정) — 비우면 검사하지 않는다

AWSC="aws --profile ${AWS_PROFILE} --region ${AWS_REGION}"

now() { python3 -c 'import datetime;print(datetime.datetime.now().strftime("%H:%M:%S.%f")[:-3])'; }
now_ms() { python3 -c 'import time;print(int(time.time()*1000))'; }
section() { printf '\n── %s ──────────────────────────────\n' "$1"; }

guard_account() {
  local acct
  acct="$(${AWSC} sts get-caller-identity --query Account --output text)"
  if [ -n "${FORBIDDEN_ACCOUNTS}" ]; then
    case " ${FORBIDDEN_ACCOUNTS} " in
      *" ${acct} "*) echo "계정 ${acct} 은 금지 목록에 있다 — 중단" >&2; exit 1 ;;
    esac
  fi
  echo "계정 ${acct} (${AWS_PROFILE}) · ${AWS_REGION} · 함수 ${FN}"
}

# 함수 설정을 바꿔 기존 환경을 버리고 새 환경으로 시작한다 (counter · /tmp 초기화)
fresh_env() {
  ${AWSC} lambda update-function-configuration --function-name "${FN}" \
    --environment "Variables={RUN=$(date +%s)}" >/dev/null
  ${AWSC} lambda wait function-updated --function-name "${FN}"
  echo "$(now)  새 환경으로 시작 (설정 갱신)"
}

# invoke <라벨> <JSON> — 동기 호출. 상태 · 본문 + 그 호출의 로그 꼬리(최대 4KB)
invoke() {
  local label="$1" payload="$2" out meta
  out="$(mktemp)"
  meta="$(${AWSC} lambda invoke --function-name "${FN}" --cli-binary-format raw-in-base64-out \
    --payload "${payload}" --log-type Tail "${out}" --output json)"
  python3 - "$label" "$out" "$meta" <<'PY'
import base64, datetime, json, sys
label, out, meta = sys.argv[1], sys.argv[2], json.loads(sys.argv[3])
now = datetime.datetime.now().strftime("%H:%M:%S.%f")[:-3]
status = f"{meta.get('StatusCode')} {meta.get('FunctionError', '')}".strip()
print(f"{now}  [{label}] {status}  {open(out).read()}")
for line in base64.b64decode(meta.get("LogResult", "")).decode(errors="replace").splitlines():
    if line.strip():
        print(f"      │ {line}")
PY
  rm -f "${out}"
}

# show_logs <시작 epoch ms> [함수 이름] — CloudWatch 의 그 뒤 로그 전체 (KST, 로그 스트림 끝 6자리 = 실행 환경)
show_logs() {
  local fn="${2:-${FN}}"
  section "CloudWatch 로그 · ${fn} (스트림 끝 6자리 = 실행 환경)"
  sleep "${LOG_WAIT:-8}"
  # 끝 시각을 붙인다 — 0건인 구간을 끝 없이 찾으면 빈 페이지를 몇 분씩 넘긴다
  ${AWSC} logs filter-log-events --log-group-name "/aws/lambda/${fn}" --start-time "$1" --end-time "$(now_ms)" --output json \
    | python3 "${ROOT}/scripts/fmt-logs.py"
}
