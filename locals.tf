locals {
  
  config = {
    enable_composite_alarms = true
    enable_log_processor    = true
    enable_correlator       = false
    alarms_enabled = {
      error_rate = true
      duration   = true
      throttles  = true
      log_errors = true
    }
  }

  # Configuración de alarmas individuales
  individual_alarms = {
    error_rate = {
      enabled             = local.config.alarms_enabled.error_rate
      threshold           = var.thresholds.error_rate_percentage
      comparison_operator = "GreaterThanThreshold"
      description         = "ALTA TASA DE ERRORES - Funcion: ${var.function_name} - Umbral: ${var.thresholds.error_rate_percentage}% - Accion requerida: Revisar logs y codigo inmediatamente"
      treat_missing_data  = "notBreaching"
      use_metric_math     = true
    }
    duration = {
      enabled             = local.config.alarms_enabled.duration
      metric_name         = "Duration"
      threshold           = var.thresholds.duration_ms
      comparison_operator = "GreaterThanThreshold"
      statistic           = "Average"
      description         = "RENDIMIENTO DEGRADADO - Funcion: ${var.function_name} - Duracion: >${var.thresholds.duration_ms}ms - Impacto: Experiencia de usuario lenta"
      treat_missing_data  = "notBreaching"
      use_metric_math     = false
    }
    throttles = {
      enabled             = local.config.alarms_enabled.throttles
      metric_name         = "Throttles"
      threshold           = var.thresholds.throttle_count
      comparison_operator = "GreaterThanOrEqualToThreshold"
      statistic           = "Sum"
      description         = "THROTTLING DETECTADO - Funcion: ${var.function_name} - Limites de concurrencia alcanzados - Accion: Revisar configuracion de concurrencia"
      treat_missing_data  = "notBreaching"
      use_metric_math     = false
    }
    log_errors = {
      enabled             = local.config.alarms_enabled.log_errors
      metric_name         = "${var.function_name}-ErrorCount"
      threshold           = 0
      comparison_operator = "GreaterThanThreshold"
      statistic           = "Sum"
      description         = "ERRORES EN LOGS - Funcion: ${var.function_name} - Errores criticos detectados en aplicacion - Revisar detalles en log processor"
      treat_missing_data  = "notBreaching"
      use_metric_math     = false
      namespace           = "Lambda/CustomMetrics"
    }
  }

  # Filtrar alarmas habilitadas
  enabled_alarms = {
    for name, config in local.individual_alarms : name => config
    if config.enabled
  }

  # Configuración de alarmas compuestas
  composite_alarms = {
    health = {
      enabled     = local.config.enable_composite_alarms
      description = "SALUD GENERAL COMPROMETIDA - Funcion: ${var.function_name} - Una o mas metricas criticas fuera de rango - Requiere atencion inmediata"
      severity    = "Medium"
    }
    performance = {
      enabled     = local.config.enable_composite_alarms && local.individual_alarms.error_rate.enabled && local.individual_alarms.duration.enabled
      description = "DEGRADACION CRITICA DE RENDIMIENTO - Funcion: ${var.function_name} - Errores Y lentitud simultaneos - ESCALACION REQUERIDA"
      severity    = "High"
    }
    critical = {
      enabled     = local.config.enable_composite_alarms
      description = "SITUACION CRITICA - Funcion: ${var.function_name} - Multiples fallas simultaneas - INTERVENCION URGENTE"
      severity    = "Critical"
    }
  }

  # Filtrar alarmas compuestas habilitadas
  enabled_composite_alarms = {
    for name, config in local.composite_alarms : name => config
    if config.enabled
  }

  # Código del log processor
  log_processor_code = <<-EOT
import json
import boto3
import base64
import gzip
import os
import re
from datetime import datetime, timedelta
from collections import Counter
import logging

logger = logging.getLogger()
logger.setLevel(logging.INFO)

sns = boto3.client('sns')
cloudwatch = boto3.client('cloudwatch')

SNS_TOPIC_ARN = os.environ['SNS_TOPIC_ARN']
FUNCTION_NAME = os.environ['FUNCTION_NAME']

# Patrones de error comunes
ERROR_PATTERNS = {
    'timeout': r'Task timed out|timeout|TimeoutError',
    'memory': r'Runtime exited with error|out of memory|MemoryError',
    'permission': r'AccessDenied|Forbidden|UnauthorizedOperation|PermissionError',
    'network': r'ConnectionError|NetworkError|EndpointConnectionError|ConnectTimeoutError',
    'database': r'DatabaseError|ConnectionRefused|OperationalError|IntegrityError',
    'validation': r'ValidationError|ValueError|KeyError|AttributeError',
    'api': r'HTTPError|RequestException|ClientError|BadRequest',
    'import': r'ImportError|ModuleNotFoundError|No module named'
}

SEVERITY_KEYWORDS = {
    'critical': ['CRITICAL', 'FATAL', 'EMERGENCY'],
    'high': ['ERROR', 'Exception', 'Failed', 'Failure'],
    'medium': ['WARNING', 'WARN', 'Deprecated'],
    'low': ['INFO', 'DEBUG']
}

def lambda_handler(event, context):
    try:
        # Decodificar logs
        log_data = decode_cloudwatch_logs(event)
        
        # Análisis completo de errores
        analysis = analyze_errors(log_data)
        
        if not analysis['errors']:
            return {'statusCode': 200, 'message': 'No errors found'}
        
        # Crear mensaje enriquecido
        message = create_enhanced_message(analysis, log_data)
        
        # Determinar severidad para el subject
        severity_emoji = get_severity_emoji(analysis['max_severity'])
        
        # Enviar notificación
        sns.publish(
            TopicArn=SNS_TOPIC_ARN,
            Subject=f'{severity_emoji} ANÁLISIS DE ERRORES - {FUNCTION_NAME} | {analysis["total_errors"]} errores | Severidad: {analysis["max_severity"].upper()}',
            Message=message
        )
        
        return {
            'statusCode': 200, 
            'errors_processed': analysis['total_errors'],
            'severity': analysis['max_severity'],
            'patterns_found': list(analysis['error_patterns'].keys())
        }
        
    except Exception as e:
        logger.error(f"Error en log processor: {str(e)}")
        return {'statusCode': 500, 'error': str(e)}

def decode_cloudwatch_logs(event):
    compressed_payload = base64.b64decode(event['awslogs']['data'])
    uncompressed_payload = gzip.decompress(compressed_payload)
    return json.loads(uncompressed_payload)

def analyze_errors(log_data):
    errors = []
    error_patterns = Counter()
    severity_counts = Counter()
    request_ids = set()
    
    for log_event in log_data['logEvents']:
        message = log_event['message']
        
        # Detectar errores
        if is_error_message(message):
            error_info = extract_error_info(log_event)
            errors.append(error_info)
            
            # Contar patrones
            pattern = classify_error_pattern(message)
            if pattern:
                error_patterns[pattern] += 1
            
            # Contar severidad
            severity = determine_severity(message)
            severity_counts[severity] += 1
            
            # Extraer request ID si existe
            req_id = extract_request_id(message)
            if req_id:
                request_ids.add(req_id)
    
    return {
        'errors': errors,
        'total_errors': len(errors),
        'error_patterns': dict(error_patterns),
        'severity_counts': dict(severity_counts),
        'max_severity': get_max_severity(severity_counts),
        'unique_requests': len(request_ids),
        'time_range': get_time_range(log_data['logEvents']) if log_data['logEvents'] else None
    }

def is_error_message(message):
    error_indicators = ['ERROR', 'Exception', 'CRITICAL', 'FATAL', 'Failed', 'Traceback']
    return any(indicator in message for indicator in error_indicators)

def extract_error_info(log_event):
    message = log_event['message']
    timestamp = datetime.fromtimestamp(log_event['timestamp']/1000)
    
    return {
        'timestamp': timestamp.isoformat(),
        'message': message[:300],  # Más contexto
        'severity': determine_severity(message),
        'pattern': classify_error_pattern(message),
        'request_id': extract_request_id(message)
    }

def classify_error_pattern(message):
    for pattern_name, regex in ERROR_PATTERNS.items():
        if re.search(regex, message, re.IGNORECASE):
            return pattern_name
    return 'unknown'

def determine_severity(message):
    message_upper = message.upper()
    for severity, keywords in SEVERITY_KEYWORDS.items():
        if any(keyword in message_upper for keyword in keywords):
            return severity
    return 'medium'

def get_max_severity(severity_counts):
    severity_order = ['critical', 'high', 'medium', 'low']
    for severity in severity_order:
        if severity_counts.get(severity, 0) > 0:
            return severity
    return 'low'

def extract_request_id(message):
    # Buscar patrones comunes de request ID
    patterns = [
        r'RequestId[:\s]+([a-f0-9-]{36})',
        r'request_id[:\s]+([a-f0-9-]{36})',
        r'([a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12})'
    ]
    
    for pattern in patterns:
        match = re.search(pattern, message, re.IGNORECASE)
        if match:
            return match.group(1)
    return None

def get_time_range(log_events):
    if not log_events:
        return None
    
    timestamps = [event['timestamp'] for event in log_events]
    start_time = datetime.fromtimestamp(min(timestamps)/1000)
    end_time = datetime.fromtimestamp(max(timestamps)/1000)
    
    return {
        'start': start_time.isoformat(),
        'end': end_time.isoformat(),
        'duration_minutes': round((end_time - start_time).total_seconds() / 60, 2)
    }

def get_severity_emoji(severity):
    emojis = {
        'critical': '🔥',
        'high': '🚨',
        'medium': '⚠️',
        'low': 'ℹ️'
    }
    return emojis.get(severity, '❓')

def create_enhanced_message(analysis, log_data):
    lines = [
        "═══════════════════════════════════════════════════════════",
        f"🔍 ANÁLISIS DETALLADO DE ERRORES - {FUNCTION_NAME}",
        "═══════════════════════════════════════════════════════════",
        "",
        f"📊 RESUMEN EJECUTIVO:",
        f"   • Total de errores: {analysis['total_errors']}",
        f"   • Severidad máxima: {analysis['max_severity'].upper()} {get_severity_emoji(analysis['max_severity'])}",
        f"   • Requests únicos afectados: {analysis['unique_requests']}",
        f"   • Log Group: {log_data['logGroup']}",
        ""
    ]
    
    # Información de tiempo
    if analysis['time_range']:
        lines.extend([
            f"⏰ VENTANA DE TIEMPO:",
            f"   • Inicio: {analysis['time_range']['start']}",
            f"   • Fin: {analysis['time_range']['end']}",
            f"   • Duración: {analysis['time_range']['duration_minutes']} minutos",
            ""
        ])
    
    # Distribución por severidad
    if analysis['severity_counts']:
        lines.extend([
            "📈 DISTRIBUCIÓN POR SEVERIDAD:",
        ])
        for severity, count in sorted(analysis['severity_counts'].items(), 
                                    key=lambda x: ['critical', 'high', 'medium', 'low'].index(x[0])):
            emoji = get_severity_emoji(severity)
            lines.append(f"   • {emoji} {severity.upper()}: {count} errores")
        lines.append("")
    
    # Patrones de error
    if analysis['error_patterns']:
        lines.extend([
            "🔍 PATRONES DE ERROR IDENTIFICADOS:",
        ])
        for pattern, count in sorted(analysis['error_patterns'].items(), key=lambda x: x[1], reverse=True):
            lines.append(f"   • {pattern.upper()}: {count} ocurrencias")
        lines.append("")
    
    # Recomendaciones basadas en patrones
    recommendations = generate_recommendations(analysis['error_patterns'])
    if recommendations:
        lines.extend([
            "💡 RECOMENDACIONES DE ACCIÓN:",
        ])
        for i, rec in enumerate(recommendations, 1):
            lines.append(f"   {i}. {rec}")
        lines.append("")
    
    # Errores más recientes con más detalle
    lines.extend([
        "📋 ERRORES RECIENTES (últimos 5):",
        ""
    ])
    
    recent_errors = analysis['errors'][-5:]
    for i, error in enumerate(recent_errors, 1):
        lines.extend([
            f"   {i}. [{error['severity'].upper()}] {error['timestamp']}",
            f"      Patrón: {error['pattern']}",
            f"      Request ID: {error['request_id'] or 'N/A'}",
            f"      Mensaje: {error['message'][:200]}{'...' if len(error['message']) > 200 else ''}",
            ""
        ])
    
    # Enlaces útiles
    region = os.environ.get('AWS_REGION', 'us-east-1')
    account_id = boto3.client('sts').get_caller_identity()['Account']
    
    lines.extend([
        "🔗 ENLACES ÚTILES:",
        f"   • CloudWatch Logs: https://console.aws.amazon.com/cloudwatch/home?region={region}#logsV2:log-groups/log-group/{log_data['logGroup'].replace('/', '$252F')}",
        f"   • Lambda Console: https://console.aws.amazon.com/lambda/home?region={region}#/functions/{FUNCTION_NAME}",
        f"   • CloudWatch Metrics: https://console.aws.amazon.com/cloudwatch/home?region={region}#metricsV2:graph=~();search={FUNCTION_NAME}",
        "",
        "═══════════════════════════════════════════════════════════",
        f"⚡ Generado automáticamente por Lambda Log Processor",
        f"📅 {datetime.utcnow().strftime('%Y-%m-%d %H:%M:%S')} UTC"
    ])
    
    return "\n".join(lines)

def generate_recommendations(error_patterns):
    recommendations = []
    
    pattern_recommendations = {
        'timeout': 'Aumentar timeout de Lambda o optimizar código para reducir tiempo de ejecución',
        'memory': 'Incrementar memoria asignada a la función Lambda o optimizar uso de memoria',
        'permission': 'Revisar políticas IAM y permisos de la función Lambda',
        'network': 'Verificar conectividad de red, VPC, security groups y endpoints',
        'database': 'Revisar conexiones DB, pool de conexiones y configuración de red',
        'validation': 'Implementar validación de entrada más robusta y manejo de errores',
        'api': 'Revisar endpoints externos, implementar retry logic y circuit breakers',
        'import': 'Verificar dependencias en el deployment package y layers'
    }
    
    for pattern in error_patterns:
        if pattern in pattern_recommendations:
            recommendations.append(pattern_recommendations[pattern])
    
    # Recomendaciones generales
    if len(error_patterns) > 3:
        recommendations.append('Múltiples tipos de error - considerar revisión completa del código')
    
    return recommendations[:5]  # Máximo 5 recomendaciones
EOT
}