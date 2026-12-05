#!/bin/bash
# DoD Gate — SubagentStop hook
# Verifica se o @fiserv-dod emitiu APROVADO no transcript antes de encerrar.
#
# Comportamento:
#   - APROVADO encontrado → marca .git/.dod-approved automaticamente → libera gate
#   - APROVADO não encontrado → bloqueia encerramento → subagente é forçado a continuar
#   - Sem transcript disponível → graceful degradation (não bloqueia)
#
# Documentação: https://code.visualstudio.com/docs/copilot/customization/hooks#_subagentstop
#
# Output: JSON com decision:"block" quando APROVADO não encontrado.
# O campo stop_hook_active evita loop infinito.
#
# Environment variables:
#   SKIP_DOD_GATE - "true" para desabilitar (default: unset)

set -euo pipefail

# Biblioteca de portabilidade compartilhada (jq sem CRLF no Windows) — fail-open.
[[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" ]] && source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" 2>/dev/null || true

if [[ "${SKIP_DOD_GATE:-}" == "true" ]]; then
  exit 0
fi

# Sem DoD pendente — nada a verificar
if [[ ! -f ".git/.dod-pending" ]]; then
  exit 0
fi

# DoD já aprovado e mais recente que pending — gate limpo
if [[ -f ".git/.dod-approved" ]] && [[ ".git/.dod-approved" -nt ".git/.dod-pending" ]]; then
  exit 0
fi

INPUT=$(cat)

# Guard: stop_hook_active evita loop infinito se o subagente continua por causa deste hook
STOP_HOOK_ACTIVE="false"
if command -v jq &>/dev/null; then
  STOP_HOOK_ACTIVE=$(printf '%s' "$INPUT" | jq -r '.stop_hook_active // false' 2>/dev/null || echo "false")
else
  if printf '%s' "$INPUT" | grep -q '"stop_hook_active"[[:space:]]*:[[:space:]]*true'; then
    STOP_HOOK_ACTIVE="true"
  fi
fi

if [[ "$STOP_HOOK_ACTIVE" == "true" ]]; then
  exit 0
fi

# Extrai agent_type
AGENT_TYPE=""
if command -v jq &>/dev/null; then
  AGENT_TYPE=$(printf '%s' "$INPUT" | jq -r '.agent_type // empty' 2>/dev/null || echo "")
else
  AGENT_TYPE=$(printf '%s' "$INPUT" | grep -oE '"agent_type"[[:space:]]*:[[:space:]]*"[^"]*"' | head -1 | sed 's/.*"agent_type"[[:space:]]*:[[:space:]]*"//;s/"//')
fi

# Só intercepta o agente fiserv-dod
if [[ "$AGENT_TYPE" != "fiserv-dod" ]]; then
  exit 0
fi

# Extrai transcript_path
TRANSCRIPT_PATH=""
if command -v jq &>/dev/null; then
  TRANSCRIPT_PATH=$(printf '%s' "$INPUT" | jq -r '.transcript_path // empty' 2>/dev/null || echo "")
else
  TRANSCRIPT_PATH=$(printf '%s' "$INPUT" | grep -oE '"transcript_path"[[:space:]]*:[[:space:]]*"[^"]*"' | head -1 | sed 's/.*"transcript_path"[[:space:]]*:[[:space:]]*"//;s/"//')
fi

# Sem transcript disponível — não bloqueia (graceful degradation)
if [[ -z "$TRANSCRIPT_PATH" ]] || [[ ! -f "$TRANSCRIPT_PATH" ]]; then
  exit 0
fi

# Verifica presença de APROVADO no transcript (case-insensitive)
APROVADO_FOUND=false
if grep -qi "APROVADO" "$TRANSCRIPT_PATH" 2>/dev/null; then
  APROVADO_FOUND=true
fi

if [[ "$APROVADO_FOUND" == "true" ]]; then
  # Registra aprovação automática — libera o gate DoD
  touch .git/.dod-approved 2>/dev/null || true
  printf '{"hookSpecificOutput":{"hookEventName":"SubagentStop"}}\n'
  exit 0
fi

# APROVADO não encontrado — bloqueia encerramento do fiserv-dod
printf '{"hookSpecificOutput":{"hookEventName":"SubagentStop","decision":"block","reason":"O @fiserv-dod nao emitiu APROVADO no output. Conclua a validacao do DoD e emita explicitamente:\n  - APROVADO \u2705  (se todos os criterios forem atendidos)\n  - REPROVADO \u274c (com lista de pendencias)\n\nO gate permanecera bloqueado ate que APROVADO seja emitido."}}\n'
exit 0
