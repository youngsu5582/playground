# 로컬 실험과 같은 핸들러(app/index.mjs)를 관리형 런타임 nodejs22.x 에 올린다
data "archive_file" "fn" {
  type        = "zip"
  source_dir  = "${path.module}/../app"
  excludes    = ["Dockerfile", "slow.mjs"] # index.mjs + lib-leak 모드용 node_modules
  output_path = "${path.module}/build/function.zip"
}

resource "aws_iam_role" "fn" {
  name = "${var.function_name}-role"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "lambda.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy_attachment" "logs" {
  role       = aws_iam_role.fn.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# 로그 그룹을 먼저 만들어 보존 기간을 1일로 묶는다 (destroy 때 함께 지워진다)
resource "aws_cloudwatch_log_group" "fn" {
  name              = "/aws/lambda/${var.function_name}"
  retention_in_days = 1
}

resource "aws_lambda_function" "fn" {
  function_name    = var.function_name
  role             = aws_iam_role.fn.arn
  runtime          = "nodejs22.x"
  handler          = "index.handler"
  architectures    = ["arm64"]
  memory_size      = 256
  timeout          = 30
  filename         = data.archive_file.fn.output_path
  source_code_hash = data.archive_file.fn.output_base64sha256

  # 실험마다 이 값을 바꿔 새 환경으로 시작한다 (scripts/lib-aws.sh fresh_env)
  environment {
    variables = { RUN = "init" }
  }

  depends_on = [aws_iam_role_policy_attachment.logs, aws_cloudwatch_log_group.fn]

  lifecycle {
    ignore_changes = [environment]
  }
}

# 웹 요청 실험의 상대 — delayMs 만큼 붙잡았다가 200 으로 답한다 (app/slow.mjs, 공개 함수 URL)
data "archive_file" "slow" {
  type        = "zip"
  source_file = "${path.module}/../app/slow.mjs"
  output_path = "${path.module}/build/slow.zip"
}

resource "aws_cloudwatch_log_group" "slow" {
  name              = "/aws/lambda/${var.function_name}-slow"
  retention_in_days = 1
}

resource "aws_lambda_function" "slow" {
  function_name    = "${var.function_name}-slow"
  role             = aws_iam_role.fn.arn
  runtime          = "nodejs22.x"
  handler          = "slow.handler"
  architectures    = ["arm64"]
  memory_size      = 128
  timeout          = 30
  filename         = data.archive_file.slow.output_path
  source_code_hash = data.archive_file.slow.output_base64sha256

  depends_on = [aws_iam_role_policy_attachment.logs, aws_cloudwatch_log_group.slow]
}

resource "aws_lambda_function_url" "slow" {
  function_name      = aws_lambda_function.slow.function_name
  authorization_type = "NONE"
}

# 2025-10 부터 인증 없는(NONE) 함수 URL 도 두 권한이 모두 있어야 한다 (Lambda 문서 urls-auth)
resource "aws_lambda_permission" "slow_url" {
  statement_id           = "FunctionURLAllowPublicAccess"
  action                 = "lambda:InvokeFunctionUrl"
  function_name          = aws_lambda_function.slow.function_name
  principal              = "*"
  function_url_auth_type = "NONE"
}

resource "aws_lambda_permission" "slow_invoke" {
  statement_id             = "FunctionURLInvokeAllowPublicAccess"
  action                   = "lambda:InvokeFunction"
  function_name            = aws_lambda_function.slow.function_name
  principal                = "*"
  invoked_via_function_url = true
}
