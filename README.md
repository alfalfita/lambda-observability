# 🚀 Lambda Observability Module

Módulo de Terraform para monitoreo de funciones AWS Lambda con notificaciones y análisis de errores.

### Configuración
```hcl
module "lambda_monitoring" {
  source = "./path/to/module"
  
  # Configuración básica
  function_name    = "example-notifications"

  # Configuración de Lambda
  create_lambda   = true
  lambda_zip_path = data.archive_file.example_lambda.output_path
  handler         = "lambda_function.lambda_handler"
  runtime         = "python3.9"
  timeout         = 30
  memory_size     = 256

  # Configuración de logs
  log_retention_days = 7

  # Umbrales personalizados
  thresholds = {
    error_rate_percentage = 3    # 3% de errores
    duration_ms           = 5000 # 5 segundos
    throttle_count        = 1    # Cualquier throttle
  }

  # Configuración de alarmas
  evaluation_periods   = 2
  alarm_period         = 300 # 5 minutos
  invocation_threshold = 5   # Mínimo 5 invocaciones

  # Notificaciones por email
  sns_email_endpoints = [
    "email@example.com"
  ]

  # Configuración opcional de SNS para alarmas críticas

  # Acciones adicionales para alarmas críticas
  critical_alarm_actions = [
    # Agregar ARNs de tópicos SNS adicionales para alarmas críticas
    # "arn:aws:sns:us-east-1:123456789012:emergency-alerts"
  ]

  # Tags
  tags = {
    Environment = "demo"
    Project     = "notifications"
    Owner       = "devops-team"
    CostCenter  = "engineering"
  }
}
```

## ✨ Características Principales

### **Monitoreo Integral**
- **4 alarmas individuales**: Error Rate, Duration, Throttles, Log Errors
- **3 alarmas compuestas**: Health, Performance, Critical
- **Umbrales configurables** con validaciones automáticas

### **Análisis de Errores**
- **Log Processor avanzado** con detección de 8+ patrones de error
- **Recomendaciones contextuales** basadas en el tipo de error
- **Extracción de Request IDs** para trazabilidad

### **Notificaciones Inteligentes**
- **Emails estructurados** con análisis detallado y recomendaciones automáticas
- **Enlaces directos** a consolas AWS para investigación rápida
- **Análisis contextual** con patrones de error identificados

### Componentes Principales:
- **Lambda Function** (principal + log processor)
- **CloudWatch Alarms** (individuales + compuestas)
- **SNS Topic** con notificaciones por email
- **Log Analysis** con patrones

## Variables de Configuración

### Variables Principales

| Variable | Tipo | Default | Descripción |
|----------|------|---------|-------------|
| `function_name` | string | - | **Requerido** - Nombre de la función Lambda a monitorear |
| `sns_email_endpoints` | list(string) | [] | Lista de emails para notificaciones |
| `create_lambda` | bool | true | Crear función Lambda o monitorear existente |
| `lambda_zip_path` | string | null | Ruta al ZIP de Lambda (requerido si create_lambda = true) |
| `handler` | string | "index.handler" | Handler de la función Lambda |
| `runtime` | string | "python3.9" | Runtime de AWS Lambda |
| `timeout` | number | 30 | Timeout en segundos (1-900) |
| `memory_size` | number | 256 | Memoria en MB (128-10240) |
| `log_retention_days` | number | 14 | Retención de logs en CloudWatch |
| `sns_topic_name` | string | null | Nombre del tópico SNS (auto-generado si es null) |

### Umbrales de Alarmas

| Variable | Tipo | Default | Descripción |
|----------|------|---------|-------------|
| `thresholds.error_rate_percentage` | number | 5 | Porcentaje de errores (0-100) |
| `thresholds.duration_ms` | number | 10000 | Duración máxima en milisegundos |
| `thresholds.throttle_count` | number | 1 | Número de throttles permitidos |

### Configuración de Alarmas

| Variable | Tipo | Default | Descripción |
|----------|------|---------|-------------|
| `evaluation_periods` | number | 2 | Períodos de evaluación para alarmas |
| `alarm_period` | number | 300 | Período en segundos para estadísticas |
| `invocation_threshold` | number | 10 | Mínimo de invocaciones para activar alarma de error rate |
| `critical_alarm_actions` | list(string) | [] | ARNs de tópicos SNS adicionales para alarmas críticas |

## Outputs

- `lambda_function_name` - Nombre de la función Lambda
- `sns_topic_arn` - ARN del tópico SNS para alertas
- `individual_alarms` - Map de alarmas individuales creadas
- `composite_alarms` - Map de alarmas compuestas creadas
- `log_group_name` - Nombre del log group de CloudWatch
- `resource_count` - Conteo de recursos creados

## Referencias

- [AWS Lambda Monitoring Best Practices](https://docs.aws.amazon.com/lambda/latest/dg/monitoring-functions.html)
- [CloudWatch Alarms](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/AlarmThatSendsEmail.html)
- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
