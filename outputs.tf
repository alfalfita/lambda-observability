# ===================================================================
# LAMBDA FUNCTION OUTPUTS
# ===================================================================

output "lambda_function_arn" {
  description = "ARN of the Lambda function"
  value       = var.create_lambda ? aws_lambda_function.this[0].arn : null
}

output "lambda_function_name" {
  description = "Name of the Lambda function"
  value       = var.function_name
}

output "lambda_function_invoke_arn" {
  description = "Invoke ARN of the Lambda function"
  value       = var.create_lambda ? aws_lambda_function.this[0].invoke_arn : null
}

output "lambda_role_arn" {
  description = "ARN of the Lambda IAM role"
  value       = var.create_lambda ? aws_iam_role.lambda_role[0].arn : null
}

output "log_group_name" {
  description = "Name of the CloudWatch log group"
  value       = var.create_lambda ? aws_cloudwatch_log_group.lambda_logs[0].name : "/aws/lambda/${var.function_name}"
}

output "log_group_arn" {
  description = "ARN of the CloudWatch log group"
  value       = var.create_lambda ? aws_cloudwatch_log_group.lambda_logs[0].arn : null
}

# ===================================================================
# SNS OUTPUTS
# ===================================================================

output "sns_topic_arn" {
  description = "ARN of the SNS topic for alerts"
  value       = aws_sns_topic.lambda_alerts.arn
}

output "sns_topic_name" {
  description = "Name of the SNS topic for alerts"
  value       = aws_sns_topic.lambda_alerts.name
}

# ===================================================================
# ALARM OUTPUTS
# ===================================================================

output "individual_alarms" {
  description = "Map of individual alarm names and ARNs"
  value = merge(
    {
      for name, alarm in aws_cloudwatch_metric_alarm.individual : name => {
        name = alarm.alarm_name
        arn  = alarm.arn
      }
    },
    local.individual_alarms.error_rate.enabled ? {
      error_rate = {
        name = aws_cloudwatch_metric_alarm.error_rate[0].alarm_name
        arn  = aws_cloudwatch_metric_alarm.error_rate[0].arn
      }
    } : {}
  )
}

output "composite_alarms" {
  description = "Map of composite alarm names and ARNs"
  value = {
    for name, alarm in aws_cloudwatch_composite_alarm.composite : name => {
      name = alarm.alarm_name
      arn  = alarm.arn
    }
  }
}

# ===================================================================
# LOG PROCESSOR OUTPUTS
# ===================================================================

output "log_processor_function_arn" {
  description = "ARN of the log processor Lambda function"
  value       = local.config.enable_log_processor ? aws_lambda_function.log_processor[0].arn : null
}

output "log_processor_function_name" {
  description = "Name of the log processor Lambda function"
  value       = local.config.enable_log_processor ? aws_lambda_function.log_processor[0].function_name : null
}

# ===================================================================
# OTHERS OUTPUTS
# ===================================================================

output "aws_account_id" {
  description = "AWS Account ID"
  value       = data.aws_caller_identity.current.account_id
}

output "aws_region" {
  description = "AWS Region"
  value       = data.aws_region.current.name
}

output "resource_count" {
  description = "Summary of resources created by monitoring level"
  value = {
    individual_alarms = length(local.enabled_alarms)
    composite_alarms  = length(local.enabled_composite_alarms)
    lambda_functions  = 1 + (local.config.enable_log_processor ? 1 : 0)
    sns_topics        = 1
    log_groups        = var.create_lambda ? 1 : 0
  }
}