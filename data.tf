# Información de la cuenta AWS actual
data "aws_caller_identity" "current" {}

# Información de la región AWS actual
data "aws_region" "current" {}

# Archivo ZIP del log processor
data "archive_file" "log_processor_zip" {
  count = local.config.enable_log_processor ? 1 : 0

  type        = "zip"
  output_path = "/tmp/log_processor_${var.function_name}.zip"

  source {
    content  = local.log_processor_code
    filename = "lambda_function.py"
  }
}