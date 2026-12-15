output "function_name" { value = aws_lambda_function.fn.function_name }
output "log_group" { value = aws_cloudwatch_log_group.fn.name }
output "slow_function_name" { value = aws_lambda_function.slow.function_name }
output "slow_url" { value = aws_lambda_function_url.slow.function_url }
