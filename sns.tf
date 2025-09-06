# Tópico SNS para alertas
resource "aws_sns_topic" "lambda_alerts" {
  name = var.sns_topic_name != null ? var.sns_topic_name : "${var.function_name}-alerts"
  tags = var.tags
}

# Suscripciones por email
resource "aws_sns_topic_subscription" "email_notifications" {
  for_each  = toset(var.sns_email_endpoints)
  topic_arn = aws_sns_topic.lambda_alerts.arn
  protocol  = "email"
  endpoint  = each.value
}

# Política para permitir que CloudWatch publique en SNS
resource "aws_sns_topic_policy" "lambda_alerts_policy" {
  arn = aws_sns_topic.lambda_alerts.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "cloudwatch.amazonaws.com"
        }
        Action = [
          "SNS:Publish"
        ]
        Resource = aws_sns_topic.lambda_alerts.arn
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
        }
      }
    ]
  })
}