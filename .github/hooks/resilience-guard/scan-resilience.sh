#!/bin/bash
# Resilience Guard — stop hook
# Varre o projeto em busca de arquivos com chamadas externas sem padrões de resiliência.
# Executado ao final de cada sessão do agente, servindo como auditoria pós-interação.
#
# Environment variables:
#   SKIP_RESILIENCE_GUARD      - "true" para desabilitar (default: unset)
#   RESILIENCE_GUARD_SRC       - diretório-raiz dos fontes (default: src/main/java)

set -euo pipefail

if [[ "${SKIP_RESILIENCE_GUARD:-}" == "true" ]]; then
  exit 0
fi

SRC_DIR="${RESILIENCE_GUARD_SRC:-src/main/java}"

# Bail out se o diretório não existir (ex: projeto não-Java)
if [[ ! -d "$SRC_DIR" ]]; then
  exit 0
fi

# ─────────────────────────────────────────────────────────────
# 1. Localiza arquivos com chamadas externas conhecidas
#    (HTTP, LLM, JDBC, mensageria)
# ─────────────────────────────────────────────────────────────
INTEGRATION_PATTERN="RestTemplate|WebClient|HttpClient|FeignClient|OkHttpClient\
|ChatModel|AzureOpenAiChat|OpenAiChat|EmbeddingModel\
|JdbcTemplate|DataSource\
|KafkaTemplate|RabbitTemplate|SqsClient|JmsTemplate\
|SseEmitter"

mapfile -t INTEGRATION_FILES < <(
  find "$SRC_DIR" -name "*.java" 2>/dev/null \
    | xargs grep -lE "$INTEGRATION_PATTERN" 2>/dev/null \
    | sort
)

if [[ ${#INTEGRATION_FILES[@]} -eq 0 ]]; then
  exit 0
fi

# ─────────────────────────────────────────────────────────────
# 2. Para cada arquivo, verifica presença de padrões de resiliência
# ─────────────────────────────────────────────────────────────
RESILIENCE_PATTERN="@CircuitBreaker|@Retry|@TimeLimiter|@Bulkhead\
|RetryTemplate|@Retryable\
|resilience4j|Resilience4j\
|connectTimeout|readTimeout|connectionTimeout\
|timeout"

TOTAL=0
WITH_RESILIENCE=0
WITHOUT_RESILIENCE=()

for file in "${INTEGRATION_FILES[@]}"; do
  TOTAL=$((TOTAL + 1))
  if grep -qE "$RESILIENCE_PATTERN" "$file" 2>/dev/null; then
    WITH_RESILIENCE=$((WITH_RESILIENCE + 1))
  else
    # Exibe apenas o caminho relativo a src/main/java para legibilidade
    rel="${file#$SRC_DIR/}"
    WITHOUT_RESILIENCE+=("$rel")
  fi
done

WITHOUT_COUNT=${#WITHOUT_RESILIENCE[@]}

# ─────────────────────────────────────────────────────────────
# 3. Saída
# ─────────────────────────────────────────────────────────────
if [[ $WITHOUT_COUNT -eq 0 ]]; then
  echo "✅ Resilience Guard: $TOTAL arquivo(s) de integração verificados — todos com padrões de resiliência presentes."
  exit 0
fi

cat << EOF
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
⚠️  RESILIENCE GUARD — Auditoria Pós-Sessão
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

$WITHOUT_COUNT de $TOTAL arquivo(s) com dependências externas NÃO possuem
padrão de resiliência detectado:

EOF

for f in "${WITHOUT_RESILIENCE[@]}"; do
  echo "  ❌  $f"
done

cat << 'EOF'

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
📋 Padrões obrigatórios por dependência externa:

  ⏱️  Timeout       — explícito (connectTimeout / readTimeout)
  🔄  Retry         — backoff exponencial + jitter (3 tentativas: 100 / 200 / 400 ms)
  ⚡  CircuitBreaker — @CircuitBreaker (Resilience4j) ou Spring Retry
  🔀  Fallback      — método de fallback para dependências críticas
  🧱  Bulkhead      — pool separado por dependência (evitar cascade failure)

🛠️  Stack Java:
  - Resilience4j → @CircuitBreaker, @Retry, @TimeLimiter, @Bulkhead
  - Spring Retry  → @Retryable, RetryTemplate

📖 Referência: .github/skills/resilience-pattern-checker/SKILL.md
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
EOF

exit 1
