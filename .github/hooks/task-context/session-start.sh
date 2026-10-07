#!/bin/bash
# Task Context Discovery — SessionStart hook
# Detecta automaticamente o arquivo de contexto da task correspondente à branch atual.
# Algoritmo de 3 níveis: busca por nome → validação de conteúdo → fallback por conteúdo.
# Regras completas: .github/skills/task-context-discovery/SKILL.md
#
# Kill-switch: export SKIP_TASK_CONTEXT=true

# ─────────────────────────────────────────────
# FAIL-OPEN: nunca usar set -e de forma abortiva
# Todos os comandos que podem falhar usam || true
# O script termina SEMPRE em exit 0
# ─────────────────────────────────────────────

if [[ "${SKIP_TASK_CONTEXT:-}" == "true" ]]; then
  exit 0
fi

# ─────────────────────────────────────────────
# Passo 0 — branch atual
# ─────────────────────────────────────────────
BRANCH=""
BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null) || true

if [[ -z "$BRANCH" || "$BRANCH" == "HEAD" ]]; then
  # Sem git ou HEAD detached — encerrar silenciosamente
  exit 0
fi

# ─────────────────────────────────────────────
# Identidade multi-root — chave do cache (ADR-0004)
# repo/worktree/head_sha permitem distinguir branches
# homônimas entre repositórios/worktrees diferentes
# ─────────────────────────────────────────────
WORKTREE_PATH=""
WORKTREE_PATH=$(git rev-parse --show-toplevel 2>/dev/null) || true
REPO_NAME=""
[[ -n "$WORKTREE_PATH" ]] && REPO_NAME=$(basename "$WORKTREE_PATH")
HEAD_SHA=""
HEAD_SHA=$(git rev-parse --short HEAD 2>/dev/null) || true

# ─────────────────────────────────────────────
# Passo 1 — extrair chave Jira da branch
# Padrão: [A-Z][A-Z0-9]+-[0-9]+ (última ocorrência)
# feature/LBCO-927 → LBCO-927
# ─────────────────────────────────────────────
JIRA_KEY=""
JIRA_KEY=$(echo "$BRANCH" | grep -oE '[A-Z][A-Z0-9]+-[0-9]+' | tail -1) || true

# ─────────────────────────────────────────────
# Diretório base dos contextos
# ─────────────────────────────────────────────
CONTEXT_DIR="docs/contexts/task"

# ─────────────────────────────────────────────
# Nível 1 — busca por NOME (sem I/O de conteúdo)
# ─────────────────────────────────────────────
APPROVED_PATH=""
APPROVED_LEVEL=""
DIVERGENT_PATH=""
DIVERGENT_BRANCH_FOUND=""
LEVEL1_CANDIDATES=()

if [[ -n "$JIRA_KEY" && -d "$CONTEXT_DIR" ]]; then
  # Coletar candidatos pelo nome — operação O(entradas do diretório)
  while IFS= read -r -d '' candidate; do
    LEVEL1_CANDIDATES+=("$candidate")
  done < <(find "$CONTEXT_DIR" -maxdepth 2 -type f -name "${JIRA_KEY}-task.context.md" -print0 2>/dev/null)

  if [[ ${#LEVEL1_CANDIDATES[@]} -gt 0 ]]; then
    APPROVED_CANDIDATES=()
    for candidate in "${LEVEL1_CANDIDATES[@]}"; do
      # Passo 3 — validar linha Branch (literal, sem regex — prevenção de injeção)
      if head -30 "$candidate" 2>/dev/null | grep -Fq -- "- **Branch:** \`${BRANCH}\`"; then
        APPROVED_CANDIDATES+=("$candidate")
      else
        # Nível 2: nome bate, Branch não
        DIVERGENT_PATH="$candidate"
        DIVERGENT_BRANCH_FOUND=$(head -30 "$candidate" 2>/dev/null | grep -F -- '- **Branch:**' | head -1 | sed "s/.*\`//;s/\`.*//") || true
      fi
    done

    # Passo 4 — desempate: mais recente
    if [[ ${#APPROVED_CANDIDATES[@]} -eq 1 ]]; then
      APPROVED_PATH="${APPROVED_CANDIDATES[0]}"
      APPROVED_LEVEL="1"
    elif [[ ${#APPROVED_CANDIDATES[@]} -gt 1 ]]; then
      # Ordenar por data do último commit (portável — proibido usar stat)
      MOST_RECENT=""
      MOST_RECENT_TS=0
      IGNORED_PATHS=()
      for candidate in "${APPROVED_CANDIDATES[@]}"; do
        TS=$(git log -1 --format=%ct -- "$candidate" 2>/dev/null) || true
        if [[ -z "$TS" ]]; then
          # Fallback: usar posição no ls -t (não temos mtime portável sem stat)
          TS=0
        fi
        if [[ "$TS" -gt "$MOST_RECENT_TS" ]]; then
          [[ -n "$MOST_RECENT" ]] && IGNORED_PATHS+=("$MOST_RECENT")
          MOST_RECENT="$candidate"
          MOST_RECENT_TS="$TS"
        else
          IGNORED_PATHS+=("$candidate")
        fi
      done
      APPROVED_PATH="$MOST_RECENT"
      APPROVED_LEVEL="1-desempate"
      IGNORED_LIST=$(IFS=', '; echo "${IGNORED_PATHS[*]}")
    fi
  fi
fi

# ─────────────────────────────────────────────
# Nível 3 — fallback por conteúdo
# (só se Nível 1 e Nível 2 derem zero aprovado)
# ─────────────────────────────────────────────
if [[ -z "$APPROVED_PATH" && -d "$CONTEXT_DIR" ]]; then
  FALLBACK_CANDIDATES=()
  # Coletar todos os arquivos de contexto, ordenados por recência
  while IFS= read -r -d '' candidate; do
    FALLBACK_CANDIDATES+=("$candidate")
  done < <(find "$CONTEXT_DIR" -maxdepth 2 -type f -name "*-task.context.md" -print0 2>/dev/null)

  # Limitar a 100 mais recentes (teto de segurança — custo previsível)
  # ls -t fornece ordem por mtime sem necessitar de stat
  if [[ ${#FALLBACK_CANDIDATES[@]} -gt 0 ]]; then
    SORTED_CANDIDATES=()
    while IFS= read -r line; do
      [[ -n "$line" ]] && SORTED_CANDIDATES+=("$line")
    done < <(ls -t "${FALLBACK_CANDIDATES[@]}" 2>/dev/null)

    COUNT=0
    for candidate in "${SORTED_CANDIDATES[@]}"; do
      [[ $COUNT -ge 100 ]] && break
      if head -30 "$candidate" 2>/dev/null | grep -Fq -- "- **Branch:** \`${BRANCH}\`"; then
        APPROVED_PATH="$candidate"
        APPROVED_LEVEL="3"
        break
      fi
      COUNT=$((COUNT + 1))
    done
  fi
fi

# ─────────────────────────────────────────────
# Saída — mensagem ao agente
# ─────────────────────────────────────────────
# Checkpoint sibling (ADR-0004) — apenas sinaliza; escrita é responsabilidade do agente
CHECKPOINT_PATH=""
CHECKPOINT_STATUS="nenhum"
if [[ -n "$APPROVED_PATH" ]]; then
  CHECKPOINT_PATH="${APPROVED_PATH%-task.context.md}-checkpoint.md"
  [[ -f "$CHECKPOINT_PATH" ]] && CHECKPOINT_STATUS="existente"
fi

if [[ -n "$APPROVED_PATH" ]]; then
  if [[ "$APPROVED_LEVEL" == "1-desempate" ]]; then
    cat << EOF
📋 CONTEXTO DA TASK DETECTADO (Nível 1 — mais recente entre candidatos):
   Arquivo : $APPROVED_PATH
   Branch  : $BRANCH
   Ignorados: $IGNORED_LIST
   Repo/worktree/HEAD: $REPO_NAME / $WORKTREE_PATH / $HEAD_SHA
   Checkpoint: $CHECKPOINT_STATUS${CHECKPOINT_PATH:+ ($CHECKPOINT_PATH)}

Leia este arquivo ANTES de planejar ou implementar. Regras completas:
→ .github/skills/task-context-discovery/SKILL.md
EOF
  elif [[ "$APPROVED_LEVEL" == "3" ]]; then
    cat << EOF
📋 CONTEXTO DA TASK DETECTADO (Nível 3 — localizado por conteúdo):
   Arquivo : $APPROVED_PATH
   Branch  : $BRANCH
   Nota    : nome do arquivo não corresponde à chave da branch; contexto confirmado pelo campo Branch.
   Repo/worktree/HEAD: $REPO_NAME / $WORKTREE_PATH / $HEAD_SHA
   Checkpoint: $CHECKPOINT_STATUS${CHECKPOINT_PATH:+ ($CHECKPOINT_PATH)}

Leia este arquivo ANTES de planejar ou implementar. Regras completas:
→ .github/skills/task-context-discovery/SKILL.md
EOF
  else
    cat << EOF
📋 CONTEXTO DA TASK DETECTADO (Nível 1):
   Arquivo : $APPROVED_PATH
   Branch  : $BRANCH
   Repo/worktree/HEAD: $REPO_NAME / $WORKTREE_PATH / $HEAD_SHA
   Checkpoint: $CHECKPOINT_STATUS${CHECKPOINT_PATH:+ ($CHECKPOINT_PATH)}

Leia este arquivo ANTES de planejar ou implementar. Regras completas:
→ .github/skills/task-context-discovery/SKILL.md
EOF
  fi
elif [[ -n "$DIVERGENT_PATH" ]]; then
  cat << EOF
⚠️  CONTEXTO ENCONTRADO — DIVERGÊNCIA DE BRANCH:
   Arquivo         : $DIVERGENT_PATH
   Branch atual    : $BRANCH
   Branch no arquivo: $DIVERGENT_BRANCH_FOUND
   Repo/worktree/HEAD: $REPO_NAME / $WORKTREE_PATH / $HEAD_SHA

O arquivo NÃO será usado automaticamente. Possível rename de branch ou arquivo desatualizado.
Confirme explicitamente ao usuário antes de usar este contexto.
Regras: .github/skills/task-context-discovery/SKILL.md
EOF
else
  # Nenhum contexto — fail-open silencioso (sem mensagem de erro)
  # A linha abaixo emite apenas o ℹ️ informativo quando não há contexto
  if [[ -n "$JIRA_KEY" ]]; then
    echo "ℹ️  Nenhum contexto de task encontrado para a branch '${BRANCH}' (repo $REPO_NAME, HEAD $HEAD_SHA) — seguindo com o contexto fornecido pelo usuário."
  fi
fi

exit 0
