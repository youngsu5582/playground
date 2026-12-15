#!/usr/bin/env bash
# 목적: 개인 계정에 만든 실험 리소스를 전부 지운다
# 사용: AWS_PROFILE=<개인 프로필> ./scripts/98-aws-down.sh
set -euo pipefail
source "$(dirname "$0")/lib-aws.sh"
guard_account
cd "${ROOT}/terraform"
terraform destroy -input=false -auto-approve -var "aws_profile=${AWS_PROFILE}" -var "region=${AWS_REGION}" -var "function_name=${FN}"
