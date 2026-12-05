---
name: structured-logging-standards
description: Validar e padronizar logging estruturado compatível com Splunk CIM e Dynatrace context propagation.
category: build
appliesTo: [Java, Node.js, Python, Angular, React, Flutter, SQL, PL/SQL]
version: 1.0.0
---

# Objetivo

Garantir que todo código de logging siga o padrão corporativo de structured logging JSON compatível com Splunk (Universal Forwarder) e Dynatrace (OneAgent), habilitando correlação cross-platform, dashboards unificados e redução de MTTR em incidentes.

# Quando usar

- Ao criar ou modificar código que emite logs (controllers, services, handlers, middleware)
- Ao configurar logging framework (logback, Pino, structlog, logger Dart)
- Ao revisar PR com mudanças em arquivos de logging config
- Ao adicionar novo serviço ou endpoint
- Ao configurar observabilidade e tracing distribuído
- Ao integrar Dynatrace RUM em aplicações frontend

# Instruções

## Backend (Java, Node.js, Python, SQL, PL/SQL)

1. Verifique que o **formato de saída é JSON single-line** — Universal Forwarder não suporta JSON multi-line
2. Confirme **campos Splunk CIM obrigatórios** presentes em todo evento de log:
   - `timestamp` — ISO 8601 UTC (ex: `2026-04-09T10:30:00.000Z`)
   - `level` — ERROR, WARN, INFO, DEBUG
   - `service` — nome do serviço (ex: `payment-service`)
   - `environment` — ambiente de deploy (ex: `prod`, `staging`)
   - `traceId` — W3C trace ID (mesmo valor que `dt.trace_id`)
   - `spanId` — span ID atual
   - `message` — descrição do evento
3. Confirme **campos Dynatrace** presentes:
   - `dt.trace_id` — propagado via MDC (Java), AsyncLocalStorage (Node.js) ou contextvars (Python)
   - `dt.span_id` — propagado via mesmos mecanismos
4. Verifique **campos recomendados** para eventos de negócio:
   - `event.category` — application, security, audit, performance
   - `event.action` — verbo descritivo (ex: `payment.processed`, `user.login`)
   - `requestId` — ID da requisição original
   - `userId` — hash do ID do usuário (nunca PII)
5. Valide que **nenhum log direto** existe no código:
   - Java: sem `System.out.println()`, `System.err.println()`
   - Node.js: sem `console.log()`, `console.error()`, `console.warn()`
   - Python: sem `print()`, sem `logging.basicConfig()` sem JSON formatter
6. Verifique **sanitização de input** antes de logar — prevenir Log Forging (CWE-117):
   - Remover `\n`, `\r`, caracteres de controle de valores vindos do usuário
7. Confirme **tamanho máximo ≤ 10 KB** por evento — Splunk trunca acima
8. Valide que **stack traces em ERROR** estão no campo `error` (não inline na `message`)
9. Confirme que `traceparent`/`tracestate` headers do OneAgent **não são sobrescritos**
10. Verifique que **log level em produção é INFO** (não DEBUG)

## Frontend (Angular, React, Flutter)

11. Confirme que existe um **LoggingService/logger utility** centralizado (não `console.log` direto)
12. Verifique que **Error Boundary/ErrorHandler** global está configurado com envio para Dynatrace RUM
13. Confirme integração **Dynatrace RUM** ativa:
    - Web (Angular/React): snippet JS no `index.html` + `@dynatrace/dtrum-api-types`
    - Mobile (Flutter): `dynatrace_flutter_plugin` configurado
14. Verifique que user actions são rastreadas: `dtrum.enterAction()` / `dtrum.leaveAction()` (web) ou `Dynatrace.instance.enterAction()` (mobile)
15. Confirme que erros são reportados: `dtrum.reportCustomError()` (web) ou `action.reportError()` (mobile)
16. Valide que **identificação de usuário usa hash** — nunca PII (email, CPF)
17. Confirme que logs são enviados para **backend collector** — nunca direto para Splunk do browser/device
18. Verifique campos obrigatórios client-side: `timestamp`, `level`, `service`, `sessionId`, `component`/`screen`, `action`, `message`

# Checklist de verificação

## Backend

- [ ] Formato JSON single-line configurado
- [ ] Campos Splunk CIM presentes: timestamp, level, service, environment, traceId, spanId, message
- [ ] Campos Dynatrace presentes: dt.trace_id, dt.span_id
- [ ] event.category e event.action em logs de negócio
- [ ] Zero `System.out.println` / `console.log` / `print()` em código de produção
- [ ] Input sanitizado antes de logar (CWE-117)
- [ ] Tamanho de evento ≤ 10 KB
- [ ] Stack traces no campo `error`, não inline na message
- [ ] traceparent/tracestate do OneAgent preservados
- [ ] Log level em produção = INFO
- [ ] MDC/AsyncLocalStorage/contextvars configurado para propagação de context

## Frontend

- [ ] LoggingService/logger utility centralizado (não console.log)
- [ ] Error Boundary/ErrorHandler com envio para Dynatrace RUM
- [ ] Dynatrace RUM habilitado (web: snippet JS, mobile: dynatrace_flutter_plugin)
- [ ] User actions rastreadas (enterAction/leaveAction)
- [ ] Erros reportados (reportCustomError/reportError)
- [ ] Identificação de usuário via hash (nunca PII)
- [ ] Logs enviados para backend collector (nunca direto Splunk)
- [ ] Campos obrigatórios: timestamp, level, service, sessionId, component/screen, action, message

# Exemplos por stack

## Java (Spring Boot) — Bom

```java
// logback-spring.xml com campos Splunk CIM + Dynatrace
@Slf4j
@Service
public class PaymentService {
    public PaymentResponse processPayment(PaymentRequest request) {
        MDC.put("event.category", "application");
        MDC.put("event.action", "payment.processed");
        try {
            PaymentResponse response = gateway.charge(request);
            log.info("Pagamento processado: orderId={}, status={}",
                request.getOrderId(), response.getStatus());
            return response;
        } catch (GatewayTimeoutException e) {
            log.error("Timeout no gateway de pagamento: orderId={}",
                request.getOrderId(), e);
            throw e;
        } finally {
            MDC.remove("event.category");
            MDC.remove("event.action");
        }
    }
}
```

## Java — Ruim

```java
// ❌ System.out em produção, sem contexto, dados sensíveis
System.out.println("Processando pagamento para cartão " + request.getCardNumber());
log.info("Payment for CPF: " + customer.getCpf()); // PII em log
log.info("Request: " + objectMapper.writeValueAsString(request)); // objeto inteiro
```

## Node.js (Pino) — Bom

```typescript
// Pino com campos Splunk CIM configurados
const logger = pino({
  level: process.env.LOG_LEVEL || 'info',
  formatters: {
    level: (label) => ({ level: label.toUpperCase() }),
  },
  base: { service: 'payment-service', environment: process.env.NODE_ENV },
  timestamp: pino.stdTimeFunctions.isoTime,
});

// Middleware que injeta trace context
app.use((req, res, next) => {
  const traceId = extractTraceId(req.headers.traceparent);
  const childLogger = logger.child({
    traceId,
    'dt.trace_id': traceId,
    requestId: req.headers['x-request-id'],
  });
  req.log = childLogger;
  next();
});

// Uso no handler
app.post('/payments', (req, res) => {
  req.log.info({ 'event.category': 'application', 'event.action': 'payment.processed',
    orderId: req.body.orderId }, 'Pagamento processado');
});
```

## Node.js — Ruim

```typescript
// ❌ console.log, sem contexto, dados sensíveis
console.log('Processing payment', req.body); // objeto inteiro
console.error('Error:', error.stack); // sem traceId
```

## Python (structlog) — Bom

```python
import structlog

structlog.configure(
    processors=[
        structlog.processors.TimeStamper(fmt="iso", utc=True),
        structlog.processors.add_log_level,
        structlog.processors.JSONRenderer(),
    ],
)

logger = structlog.get_logger(service="payment-service", environment=os.getenv("ENVIRONMENT"))

async def process_payment(request: PaymentRequest) -> PaymentResponse:
    log = logger.bind(
        trace_id=get_trace_id(),
        dt_trace_id=get_dt_trace_id(),
        event_category="application",
        event_action="payment.processed",
    )
    log.info("Pagamento processado", order_id=request.order_id, status="completed")
```

## Python — Ruim

```python
# ❌ print, sem contexto, dados sensíveis
print(f"Processando pagamento para CPF {request.cpf}")  # PII
logging.info(f"Request: {request.dict()}")  # objeto inteiro sem filtro
```

## Angular — Bom

```typescript
// LoggingService centralizado
@Injectable({ providedIn: 'root' })
export class LoggingService {
  private readonly service = 'payment-portal';

  info(message: string, context: Record<string, unknown> = {}): void {
    this.emit('INFO', message, context);
  }

  error(message: string, error?: Error, context: Record<string, unknown> = {}): void {
    this.emit('ERROR', message, { ...context, error: error?.stack });
    if (typeof dtrum !== 'undefined') {
      dtrum.reportCustomError('AppError', message, error?.stack);
    }
  }

  private emit(level: string, message: string, context: Record<string, unknown>): void {
    const event = {
      timestamp: new Date().toISOString(),
      level, service: this.service, sessionId: this.getSessionId(),
      message, ...context,
    };
    this.collectorApi.sendLog(event); // envia para backend collector
  }
}
```

## Flutter — Bom

```dart
class AppLogger {
  static final AppLogger _instance = AppLogger._();
  factory AppLogger() => _instance;
  AppLogger._();

  void info(String message, {String? screen, String? action, Map<String, dynamic>? context}) {
    _emit('INFO', message, screen: screen, action: action, context: context);
  }

  void error(String message, {Object? error, StackTrace? stackTrace, String? screen}) {
    _emit('ERROR', message, screen: screen, context: {'error': stackTrace?.toString()});
    Dynatrace.instance.enterAction(message)
      ..reportError(message, error?.toString() ?? 'unknown')
      ..leaveAction();
  }

  void _emit(String level, String message, {String? screen, String? action, Map<String, dynamic>? context}) {
    final event = {
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'level': level, 'service': 'payment-app-mobile',
      'sessionId': _sessionId, 'deviceId': _hashedDeviceId,
      'screen': screen, 'action': action, 'message': message,
      ...?context,
    };
    _collectorService.sendLog(event); // envia para backend collector
  }
}
```
## PL/SQL (Bw_Lib_Messages.BWS_MsgLog() ) — Bom

```PL/SQL (BWS_MsgLog)
  p_returnval := bw_process_control.c_process_completed;
  --
exception
  when err_unknown_process_no then
    --
    Bw_Lib_Messages.BWS_MsgLog('91431001', bw_const2.PRC_MSG_TYP_FATAL, PKG_NAME||'ru_maintenance_main');
  when err_cannot_initialise then
    --
    --
    Bw_Lib_Messages.FillMsgParams(p_processno, row_proc_log.station_number, row_proc_log.user_id, v_inst);
    Bw_Lib_Messages.BWS_MsgLog('91431002', bw_const2.PRC_MSG_TYP_FATAL, PKG_NAME||'ru_maintenance_main');
  when err_failed_file then
    --
    --
    Bw_Lib_Messages.FillMsgParams(v_curr_file_number);
    Bw_Lib_Messages.BWS_MsgLog('91431006',  bw_const2.PRC_MSG_TYP_FATAL, PKG_NAME||'ru_maintenance_main');
  when others then
    --
    bw_Lib_Messages.BWS_MsgLog('91431011', bw_const2.PRC_MSG_TYP_FATAL, PKG_NAME||'ru_maintenance_main',
    strAddText => 'Oracle Error:' || CRLF ||
                    'Error description:' || sqlerrm || CRLF ||
                    'Backtrace:' || dbms_utility.format_error_backtrace);
    raise_application_error (-20100, pkg_name||'ru_maintenance_main::'||SQLERRM );
end ru_maintenance_main;
```
## PL/SQL (Bw_Lib_Messages.ErrorLog() ) — Bom
```PL/SQL (BWS_MsgLog)

  --Fechamento do cursor
  if cur_selection%ISOPEN then
     close cur_selection;
  end if;

exception
when others then
   bw_lib_messages.errorLog ( pkg_name || 'payment_instr_selection' );

end payment_instr_selection;
```
## PL/SQL — Ruim
```PL/SQL 
        if rec_paym.LockinID is not null then
          begin
            execute immediate 'select payment_bank_client
                              from   int_lockin
                              where  institution_number = :1
                              and    record_id_number   = :2'
              into   rec_Paym.PaymentBankClient
              using  bw_lib_incl.gstrInstitutionNumber, rec_paym.LockinID;
          exception
	          when others then
	            null;
          end;
        end if;
```

# Referências

- `.github/instructions/observability.md` — seções Splunk, Dynatrace e Correlação
- `.github/instructions/guardrails.md` — GR-OPS-02 (observabilidade obrigatória), GR-OPS-07 (logging padronizado Splunk/Dynatrace)
- `.github/instructions/quality-gates.md` — quality gate de logging
- `.github/skills/logging-sensitive-data-check/` — prevenção de dados sensíveis em logs
- `.github/instructions/java.instructions.md` — seção Logging
- `.github/instructions/springboot.instructions.md` — seção Logging — Splunk/Dynatrace
- `.github/instructions/quarkus.instructions.md` — seção Logging — Splunk/Dynatrace
- `.github/instructions/nodejs.instructions.md` — seção Logging — Splunk/Dynatrace
- `.github/instructions/python.instructions.md` — seção Logging — Splunk/Dynatrace
- `.github/instructions/angular.instructions.md` — seção Logging e Monitoramento
- `.github/instructions/react.instructions.md` — seção Logging e Monitoramento
- `.github/instructions/flutter.instructions.md` — seção Logging e Monitoramento
