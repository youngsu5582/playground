#!/usr/bin/env bash
# 목적: 개인 계정에 실험용 Lambda 를 만든다 (IAM 역할 · 로그 그룹 1일 보존 · 함수)
# 사용: AWS_PROFILE=<개인 프로필> ./scripts/20-aws-up.sh
set -euo pipefail
source "$(dirname "$0")/lib-aws.sh"
guard_account
cd "${ROOT}/terraform"
terraform init -input=false >/dev/null
terraform apply -input=false -auto-approve -var "aws_profile=${AWS_PROFILE}" -var "region=${AWS_REGION}" -var "function_name=${FN}"
