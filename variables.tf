variable "function_name" {
  description = "Name of the Lambda function to monitor"
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9-_]+$", var.function_name))
    error_message = "Function name must contain only alphanumeric characters, hyphens, and underscores."
  }

  validation {
    condition     = length(var.function_name) <= 64
    error_message = "Function name must be 64 characters or less."
  }
}

# ===================================================================
# LAMBDA CONFIGURATION
# ===================================================================

variable "create_lambda" {
  description = "Whether to create the Lambda function (set to false if monitoring existing function)"
  type        = bool
  default     = true
}

variable "lambda_zip_path" {
  description = "Path to the Lambda deployment package (required if create_lambda = true)"
  type        = string
  default     = null
}

variable "handler" {
  description = "Lambda function handler"
  type        = string
  default     = "index.handler"
}

variable "runtime" {
  description = "Lambda runtime"
  type        = string
  default     = "python3.9"

  validation {
    condition = contains([
      "python3.8", "python3.9", "python3.10", "python3.11",
      "nodejs16.x", "nodejs18.x", "nodejs20.x",
      "java8", "java11", "java17", "java21",
      "dotnet6", "dotnet8",
      "go1.x", "ruby3.2"
    ], var.runtime)
    error_message = "Runtime must be a supported AWS Lambda runtime."
  }
}

variable "timeout" {
  description = "Lambda function timeout in seconds"
  type        = number
  default     = 30

  validation {
    condition     = var.timeout >= 1 && var.timeout <= 900
    error_message = "Timeout must be between 1 and 900 seconds."
  }
}

variable "memory_size" {
  description = "Lambda function memory size in MB"
  type        = number
  default     = 256

  validation {
    condition     = var.memory_size >= 128 && var.memory_size <= 10240
    error_message = "Memory size must be between 128 and 10240 MB."
  }
}

variable "environment_variables" {
  description = "Environment variables for the Lambda function"
  type        = map(string)
  default     = {}
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days"
  type        = number
  default     = 14

  validation {
    condition = contains([
      1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1827, 3653
    ], var.log_retention_days)
    error_message = "Log retention days must be a valid CloudWatch retention period."
  }
}

# ===================================================================
# NOTIFICATION CONFIGURATION
# ===================================================================

variable "sns_topic_name" {
  description = "Name of the SNS topic for alerts (auto-generated if not provided)"
  type        = string
  default     = null
}

variable "sns_email_endpoints" {
  description = "List of email addresses for SNS notifications"
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for email in var.sns_email_endpoints : can(regex("^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}$", email))
    ])
    error_message = "All email addresses must be valid."
  }
}

variable "critical_alarm_actions" {
  description = "Additional SNS topic ARNs for critical alarms"
  type        = list(string)
  default     = []
}

# ===================================================================
# ALARM THRESHOLDS
# ===================================================================

variable "thresholds" {
  description = "Custom thresholds for alarms"
  type = object({
    error_rate_percentage = optional(number, 5)
    duration_ms           = optional(number, 10000)
    throttle_count        = optional(number, 1)
  })
  default = {}

  validation {
    condition     = var.thresholds.error_rate_percentage >= 0 && var.thresholds.error_rate_percentage <= 100
    error_message = "Error rate threshold must be between 0 and 100 percent."
  }

  validation {
    condition     = var.thresholds.duration_ms > 0
    error_message = "Duration threshold must be greater than 0."
  }

  validation {
    condition     = var.thresholds.throttle_count >= 0
    error_message = "Throttle count threshold must be greater than or equal to 0."
  }
}

variable "evaluation_periods" {
  description = "Number of periods over which data is compared to the specified threshold"
  type        = number
  default     = 2

  validation {
    condition     = var.evaluation_periods >= 1 && var.evaluation_periods <= 100
    error_message = "Evaluation periods must be between 1 and 100."
  }
}

variable "alarm_period" {
  description = "Period in seconds over which the specified statistic is applied"
  type        = number
  default     = 300

  validation {
    condition = contains([
      60, 120, 180, 240, 300, 600, 900, 1800, 3600, 7200, 10800, 14400, 21600, 43200, 86400
    ], var.alarm_period)
    error_message = "Alarm period must be a valid CloudWatch period."
  }
}

variable "invocation_threshold" {
  description = "Minimum number of invocations required before error rate alarm can trigger"
  type        = number
  default     = 10

  validation {
    condition     = var.invocation_threshold >= 1
    error_message = "Invocation threshold must be at least 1."
  }
}

# ===================================================================
# TAGS
# ===================================================================

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default     = {}
}
