variable "aws_profile" {
  description = "개인 계정 프로필 이름 (회사 계정 금지)"
  type        = string
}

variable "region" {
  type    = string
  default = "ap-northeast-2"
}

variable "function_name" {
  type    = string
  default = "lambda-freeze-playground"
}
