# Log metric filter para detectar errores
resource "aws_cloudwatch_log_metric_filter" "lambda_error_filter" {
  count = local.individual_alarms.log_errors.enabled ? 1 : 0

  name           = "${var.function_name}-error-filter"
  log_group_name = var.create_lambda ? aws_cloudwatch_log_group.lambda_logs[0].name : "/aws/lambda/${var.function_name}"
  pattern        = "[timestamp, request_id, level=\"ERROR\", message]"

  metric_transformation {
    name          = "${var.function_name}-ErrorCount"
    namespace     = "Lambda/CustomMetrics"
    value         = "1"
    default_value = "0"
  }
}
# Alarmas individuales (excepto error_rate que usa metric math)
resource "aws_cloudwatch_metric_alarm" "individual" {
  for_each = {
    for name, config in local.enabled_alarms : name => config
    if !config.use_metric_math
  }

  alarm_name          = "${var.function_name}-${each.key}"
  comparison_operator = each.value.comparison_operator
  evaluation_periods  = var.evaluation_periods
  metric_name         = each.value.metric_name
  namespace           = lookup(each.value, "namespace", "AWS/Lambda")
  period              = var.alarm_period
  statistic           = each.value.statistic
  threshold           = each.value.threshold
  alarm_description   = each.value.description
  treat_missing_data  = each.value.treat_missing_data

  dimensions = each.key == "log_errors" ? {} : {
    FunctionName = var.function_name
  }

  alarm_actions = [aws_sns_topic.lambda_alerts.arn]
  ok_actions    = [aws_sns_topic.lambda_alerts.arn]

  tags = var.tags
}

# Alarma de error rate (con metric math)
resource "aws_cloudwatch_metric_alarm" "error_rate" {
  count = local.individual_alarms.error_rate.enabled ? 1 : 0

  alarm_name          = "${var.function_name}-error_rate"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = var.evaluation_periods
  threshold           = var.thresholds.error_rate_percentage
  alarm_description   = local.individual_alarms.error_rate.description
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "error_rate"
    return_data = false

    metric {
      metric_name = "Errors"
      namespace   = "AWS/Lambda"
      period      = var.alarm_period
      stat        = "Sum"

      dimensions = {
        FunctionName = var.function_name
      }
    }
  }

  metric_query {
    id          = "invocation_count"
    return_data = false

    metric {
      metric_name = "Invocations"
      namespace   = "AWS/Lambda"
      period      = var.alarm_period
      stat        = "Sum"

      dimensions = {
        FunctionName = var.function_name
      }
    }
  }

  metric_query {
    id          = "error_percentage"
    return_data = true
    expression  = "IF(invocation_count >= ${var.invocation_threshold}, (error_rate / invocation_count) * 100, 0)"
  }

  alarm_actions = [aws_sns_topic.lambda_alerts.arn]
  ok_actions    = [aws_sns_topic.lambda_alerts.arn]

  tags = var.tags
}

# ===================================================================
# COMPOSITE ALARMS
# ===================================================================

resource "aws_cloudwatch_composite_alarm" "composite" {
  for_each = local.enabled_composite_alarms

  alarm_name        = "${var.function_name}-${each.key}-composite"
  alarm_description = each.value.description

  alarm_rule = each.key == "health" ? join(" OR ", compact([
    local.individual_alarms.error_rate.enabled ? "ALARM(\"${var.function_name}-error_rate\")" : "",
    local.individual_alarms.duration.enabled ? "ALARM(\"${var.function_name}-duration\")" : "",
    local.individual_alarms.throttles.enabled ? "ALARM(\"${var.function_name}-throttles\")" : ""
    ])) : each.key == "performance" ? "ALARM(\"${var.function_name}-error_rate\") AND ALARM(\"${var.function_name}-duration\")" : join(" OR ", compact([
    local.individual_alarms.log_errors.enabled ? "ALARM(\"${var.function_name}-log_errors\")" : "",
    "(ALARM(\"${var.function_name}-error_rate\") AND ALARM(\"${var.function_name}-duration\"))",
    local.individual_alarms.throttles.enabled ? "(ALARM(\"${var.function_name}-error_rate\") AND ALARM(\"${var.function_name}-throttles\"))" : "",
    local.individual_alarms.throttles.enabled ? "(ALARM(\"${var.function_name}-duration\") AND ALARM(\"${var.function_name}-throttles\"))" : ""
  ]))

  alarm_actions = concat(
    [aws_sns_topic.lambda_alerts.arn],
    each.value.severity == "Critical" ? var.critical_alarm_actions : []
  )
  ok_actions = [aws_sns_topic.lambda_alerts.arn]

  tags = merge(var.tags, {
    AlarmType = "Composite"
    Severity  = each.value.severity
  })

  depends_on = [
    aws_cloudwatch_metric_alarm.individual,
    aws_cloudwatch_metric_alarm.error_rate
  ]
}