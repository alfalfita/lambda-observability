# Lambda Function Principal
resource "aws_lambda_function" "this" {
  count = var.create_lambda ? 1 : 0

  filename         = var.lambda_zip_path
  function_name    = var.function_name
  role             = aws_iam_role.lambda_role[0].arn
  handler          = var.handler
  runtime          = var.runtime
  timeout          = var.timeout
  memory_size      = var.memory_size
  source_code_hash = filebase64sha256(var.lambda_zip_path)

  dynamic "environment" {
    for_each = length(var.environment_variables) > 0 ? [1] : []
    content {
      variables = var.environment_variables
    }
  }

  depends_on = [
    aws_iam_role_policy_attachment.lambda_basic[0],
    aws_cloudwatch_log_group.lambda_logs[0]
  ]

  tags = var.tags
}

# IAM Role para Lambda
resource "aws_iam_role" "lambda_role" {
  count = var.create_lambda ? 1 : 0

  name = "${var.function_name}-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

# Política básica para Lambda
resource "aws_iam_role_policy_attachment" "lambda_basic" {
  count = var.create_lambda ? 1 : 0

  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
  role       = aws_iam_role.lambda_role[0].name
}

# CloudWatch Log Group
resource "aws_cloudwatch_log_group" "lambda_logs" {
  count = var.create_lambda ? 1 : 0

  name              = "/aws/lambda/${var.function_name}"
  retention_in_days = var.log_retention_days
  tags              = var.tags
}

# ===================================================================
# LOG PROCESSOR LAMBDA
# ===================================================================

# Lambda para procesar logs
resource "aws_lambda_function" "log_processor" {
  count = local.config.enable_log_processor ? 1 : 0

  filename      = data.archive_file.log_processor_zip[0].output_path
  function_name = "${var.function_name}-log-processor"
  role          = aws_iam_role.log_processor_role[0].arn
  handler       = "lambda_function.lambda_handler"
  runtime       = "python3.9"
  timeout       = 60
  memory_size   = 256

  source_code_hash = data.archive_file.log_processor_zip[0].output_base64sha256

  environment {
    variables = {
      SNS_TOPIC_ARN = aws_sns_topic.lambda_alerts.arn
      FUNCTION_NAME = var.function_name
    }
  }

  tags = var.tags
}

# Rol IAM para la Lambda procesadora
resource "aws_iam_role" "log_processor_role" {
  count = local.config.enable_log_processor ? 1 : 0

  name = "${var.function_name}-log-processor-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

# Políticas para la Lambda procesadora
resource "aws_iam_role_policy_attachment" "log_processor_basic" {
  count = local.config.enable_log_processor ? 1 : 0

  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
  role       = aws_iam_role.log_processor_role[0].name
}

resource "aws_iam_role_policy" "log_processor_policy" {
  count = local.config.enable_log_processor ? 1 : 0

  name = "${var.function_name}-log-processor-policy"
  role = aws_iam_role.log_processor_role[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "sns:Publish"
        ]
        Resource = aws_sns_topic.lambda_alerts.arn
      },
      {
        Effect = "Allow"
        Action = [
          "cloudwatch:DescribeAlarms"
        ]
        Resource = "*"
      }
    ]
  })
}

# Permiso para que CloudWatch Logs invoque la Lambda
resource "aws_lambda_permission" "allow_cloudwatch_logs" {
  count = local.config.enable_log_processor ? 1 : 0

  statement_id  = "AllowExecutionFromCloudWatchLogs"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.log_processor[0].function_name
  principal     = "logs.amazonaws.com"
  source_arn    = var.create_lambda ? "${aws_cloudwatch_log_group.lambda_logs[0].arn}:*" : "arn:aws:logs:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/${var.function_name}:*"
}

# Subscription filter que envía a la Lambda procesadora
resource "aws_cloudwatch_log_subscription_filter" "lambda_error_subscription" {
  count = local.config.enable_log_processor ? 1 : 0

  name            = "${var.function_name}-error-subscription"
  log_group_name  = var.create_lambda ? aws_cloudwatch_log_group.lambda_logs[0].name : "/aws/lambda/${var.function_name}"
  filter_pattern  = "ERROR"
  destination_arn = aws_lambda_function.log_processor[0].arn

  depends_on = [aws_lambda_permission.allow_cloudwatch_logs]
}