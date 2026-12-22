#!/bin/bash
# 1Flow Usage Telemetry — biblioteca comum
#
# Funções puras, sem dependência de IDE, usadas por todos os hooks e scripts de
# .github/hooks/usage-telemetry/. Projetada para funcionar de forma idêntica no
# VS Code e no Copilot CLI, em qualquer SO suportado (macOS/Linux; Windows via
# Git Bash/WSL).
#
# Fail-open absoluto: nenhuma função aqui deve travar o hook que a invoca. Em
# caso de erro, registrar em tel_log_degraded() e retornar vazio/0/false.
#
# Environment variables:
#   SKIP_USAGE_TELEMETRY - "true" desabilita toda a coleta (default: unset)
#   USAGE_TELEMETRY_HOME - sobrescreve ~/.1flow/telemetry (uso em testes)
#   ONEFLOW_BASE_BRANCHES - lista de branches base separadas por espaço, usada
#     para estatisticas de diff e para a janela de nascimento da branch
#     (default: "develop main master")
#   ONEFLOW_CLAIM_MAX_LOOKBACK_H - teto em horas para a janela de nascimento
#     da branch no ledger de posse (ver tel_branch_start_ms, default: 48)
#
# Uso: source ".github/hooks/usage-telemetry/lib/common.sh"

# Nota: não usar `set -e` aqui — este arquivo é `source`d por hooks que já
# controlam seu próprio fluxo de erro; propagar `set -e` para o chamador pode
# encerrar o hook de forma inesperada.
set -uo pipefail

# ---------------------------------------------------------------------------
# Biblioteca de portabilidade compartilhada (ver ADR-0012 em
# .github/hooks/usage-telemetry/adr/ e docs/adr/) — traz onef_is_windows,
# wrapper de jq sem CRLF, onef_python, sanitizacao BOM/CR e o shim de
# pre-commit. Fail-open: ausencia do arquivo (instalacao desatualizada) nunca
# interrompe a telemetria, apenas perde as melhorias de portabilidade.
# ---------------------------------------------------------------------------
# shellcheck source=../../lib/platform.sh
source "${TEL_LIB_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}/../../lib/platform.sh" 2>/dev/null || true

# ---------------------------------------------------------------------------
# Versao do coletor — fonte unica (arquivo VERSION ao lado deste diretorio).
# Evita o literal "usage-telemetry@vN" duplicado em aggregate.jq/schema/template.
# ---------------------------------------------------------------------------
TEL_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEL_COLLECTOR_VERSION="$(cat "${TEL_LIB_DIR}/../VERSION" 2>/dev/null || printf 'usage-telemetry@v3')"
TEL_COLLECTOR_VERSION="${TEL_COLLECTOR_VERSION//$'\n'/}"

# ---------------------------------------------------------------------------
# Opt-out / kill-switch (habilitado por padrao — ver adr/0005-telemetria-habilitada-por-padrao.md)
# ---------------------------------------------------------------------------

# tel_home: diretório raiz da telemetria (fora do repositório).
tel_home() {
  printf '%s' "${USAGE_TELEMETRY_HOME:-${HOME:-/tmp}/.1flow/telemetry}"
}

# tel_enabled: 0 (verdadeiro) se a coleta deve rodar, 1 caso contrário.
# A partir da ADR-0005, a coleta e HABILITADA POR PADRAO — nao ha mais opt-in.
# Desabilitada apenas se:
#   1. SKIP_USAGE_TELEMETRY == "true" (kill-switch pontual, por comando), OU
#   2. Existe o arquivo "$(tel_home)/disabled" (opt-out permanente na maquina)
# O antigo ".1flow/telemetry.json" (opt-in por repositorio, versionado) foi
# removido: alem de nao ser mais necessario, permitia ligar a coleta para toda
# a equipe sem consentimento individual (achado de seguranca MEDIO-01).
tel_enabled() {
  if [[ "${SKIP_USAGE_TELEMETRY:-}" == "true" ]]; then
    return 1
  fi

  local home
  home="$(tel_home)"
  if [[ -f "${home}/disabled" ]]; then
    return 1
  fi

  return 0
}

# ---------------------------------------------------------------------------
# Logging degradado (nunca falha, nunca bloqueia)
# ---------------------------------------------------------------------------

# tel_log_degraded <mensagem>
# Registra causa de degradação/erro em collector.log. event.category=telemetry.
tel_log_degraded() {
  local msg="${1:-motivo desconhecido}"
  if [[ "${TEL_PRECOMMIT:-}" == "1" && "${2:-}" != "quiet" ]]; then
    printf '1Flow (telemetria): %s\n' "$msg" >&2
  fi
  local home
  home="$(tel_home)"
  mkdir -p "$home" 2>/dev/null || return 0
  local ts
  ts=$(date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || echo "unknown-time")
  printf '%s event.category=telemetry event.action=collector.degraded reason="%s"\n' \
    "$ts" "$msg" >> "${home}/collector.log" 2>/dev/null || true
  return 0
}

# tel_log_timing <etapa> <segundos> [chave=valor numerico...]
# Registra, em collector.log, o tempo gasto em uma etapa da coleta
# (event.category=telemetry event.action=collector.timing) — usado para
# diagnosticar e acompanhar o desempenho do pre-commit (ver docs/plans/
# feature__LBCO-1452_otimizacao-coleta-telemetria-pre-commit-plan_v1.md).
# `etapa` e normalizada para [a-z_]+ (qualquer outro valor vira "unknown");
# `segundos` para um inteiro nao-negativo (qualquer outro valor vira "0").
# Pares extras devem casar EXATAMENTE com "[a-z_]+=[0-9]+" (ex.:
# "sessions=12", "skipped=9") — nunca caminho de arquivo, sessionId ou
# qualquer outro dado potencialmente sensivel; pares fora do padrao sao
# descartados silenciosamente. Nunca falha o chamador (fail-open).
tel_log_timing() {
  local stage="${1:-unknown}"
  local seconds="${2:-0}"
  [[ $# -ge 2 ]] && shift 2 || shift $#
  [[ "$stage" =~ ^[a-z_]+$ ]] || stage="unknown"
  [[ "$seconds" =~ ^[0-9]+$ ]] || seconds=0
  local home
  home="$(tel_home)"
  mkdir -p "$home" 2>/dev/null || return 0
  local ts
  ts=$(date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || echo "unknown-time")
  local extra="" kv
  for kv in "$@"; do
    [[ "$kv" =~ ^[a-z_]+=[0-9]+$ ]] && extra="${extra} ${kv}"
  done
  printf '%s event.category=telemetry event.action=collector.timing stage=%s seconds=%s%s\n' \
    "$ts" "$stage" "$seconds" "$extra" >> "${home}/collector.log" 2>/dev/null || true
  return 0
}

# ---------------------------------------------------------------------------
# Identidade pseudonimizada
# ---------------------------------------------------------------------------

# tel_user_email: e-mail do git config, ou vazio.
tel_user_email() {
  git config user.email 2>/dev/null || printf ''
}

# tel_sha256 <string>: hash SHA-256 hex de uma string, portável macOS/Linux.
tel_sha256() {
  local input="${1:-}"
  if command -v shasum &>/dev/null; then
    printf '%s' "$input" | shasum -a 256 | awk '{print $1}'
  elif command -v sha256sum &>/dev/null; then
    printf '%s' "$input" | sha256sum | awk '{print $1}'
  elif command -v openssl &>/dev/null; then
    printf '%s' "$input" | openssl dgst -sha256 -r | awk '{print $1}'
  else
    tel_log_degraded "nenhuma ferramenta sha256 disponivel (shasum/sha256sum/openssl)"
    printf ''
  fi
}

# tel_user_hash: SHA-256 do e-mail git em minúsculas. Vazio se sem e-mail.
tel_user_hash() {
  local email
  email=$(tel_user_email | tr '[:upper:]' '[:lower:]')
  [[ -z "$email" ]] && { printf ''; return 0; }
  tel_sha256 "$email"
}

# tel_user_domain: domínio do e-mail em claro (ex.: fiserv.com). Vazio se sem e-mail.
tel_user_domain() {
  local email
  email=$(tel_user_email | tr '[:upper:]' '[:lower:]')
  [[ "$email" == *"@"* ]] && printf '%s' "${email#*@}" || printf ''
}

# ---------------------------------------------------------------------------
# Escopo de repositório / branch / task
# ---------------------------------------------------------------------------

# tel_repo_name: nome do diretório do repositório git atual.
tel_repo_name() {
  local toplevel
  toplevel=$(git rev-parse --show-toplevel 2>/dev/null || printf '')
  [[ -z "$toplevel" ]] && { printf 'unknown'; return 0; }
  basename "$toplevel"
}

# tel_remote_hash: SHA-256 da URL do remote "origin" (sem expor a URL em claro).
tel_remote_hash() {
  local remote
  remote=$(git config --get remote.origin.url 2>/dev/null || printf '')
  [[ -z "$remote" ]] && { printf ''; return 0; }
  tel_sha256 "$remote"
}

# tel_current_branch: branch atual, ou vazio se HEAD destacado / fora de repo.
tel_current_branch() {
  local branch
  branch=$(git symbolic-ref --quiet HEAD 2>/dev/null || printf '')
  printf '%s' "${branch#refs/heads/}"
}

# tel_jira_key <branch>: extrai a última ocorrência de [A-Z][A-Z0-9]+-[0-9]+.
tel_jira_key() {
  local branch="${1:-$(tel_current_branch)}"
  [[ -z "$branch" ]] && { printf ''; return 0; }
  printf '%s' "$branch" | grep -oE '[A-Z][A-Z0-9]+-[0-9]+' | tail -1 || printf ''
}

# tel_branch_slug <branch>: normaliza uma branch para nome de arquivo seguro.
# Substitui "/" por "-", remove ".." e qualquer caractere fora de [A-Za-z0-9._-]
# (defesa contra path traversal).
tel_branch_slug() {
  local branch="${1:-$(tel_current_branch)}"
  [[ -z "$branch" ]] && { printf 'unknown-branch'; return 0; }
  local slug
  slug=$(printf '%s' "$branch" | tr '/' '-' | sed 's/\.\.//g' | sed 's/[^A-Za-z0-9._-]/-/g')
  [[ -z "$slug" ]] && slug="unknown-branch"
  printf '%s' "$slug"
}

# tel_base_commit: SHA curto do HEAD atual, ou vazio.
tel_base_commit() {
  git rev-parse --short HEAD 2>/dev/null || printf ''
}

# AIP-4f1a9c02 | generated by gemini-4-hydrogen
# tel_framework_version [<repo_root>]: resolve a versao do pacote
# `onefiserv-ai-flow` instalada no repositorio, sem prefixo `v`, seguindo a
# cascata da ADR-0015 / environment-preflight (secao F):
#   1. .github/.onefiserv-ai-flow-install.json -> .cliVersion
#   2. .github/1flow-version -> conteudo trimmed
#   3. app/package.json -> .version (apenas se .name == "onefiserv-ai-flow")
# Fail-open: retorna vazio se ausente ou fora do padrao semver.
tel_framework_version() {
  local repo_root="${1:-$(git rev-parse --show-toplevel 2>/dev/null || printf '')}"
  [[ -z "$repo_root" ]] && { printf ''; return 0; }

  local candidate=""
  local receipt="${repo_root}/.github/.onefiserv-ai-flow-install.json"
  local version_file="${repo_root}/.github/1flow-version"
  local app_pkg="${repo_root}/app/package.json"

  if [[ -f "$receipt" ]] && command -v jq &>/dev/null; then
    candidate="$(tel_read_json_file "$receipt" | jq -r '.cliVersion // empty' 2>/dev/null || printf '')"
  fi

  if [[ -z "$candidate" && -f "$version_file" ]]; then
    candidate="$(cat "$version_file" 2>/dev/null || printf '')"
  fi

  if [[ -z "$candidate" && -f "$app_pkg" ]] && command -v jq &>/dev/null; then
    candidate="$(tel_read_json_file "$app_pkg" | jq -r 'select(.name == "onefiserv-ai-flow") | .version // empty' 2>/dev/null || printf '')"
  fi

  if declare -f onef_sanitize_string &>/dev/null; then
    candidate="$(onef_sanitize_string "$candidate")"
  else
    candidate="${candidate//$'\r'/}"
    candidate="${candidate//$'\n'/}"
  fi
  # Remove espacos nas pontas e eventual prefixo 'v'
  candidate="${candidate#"${candidate%%[![:space:]]*}"}"
  candidate="${candidate%"${candidate##*[![:space:]]}"}"
  candidate="${candidate#v}"

  if [[ ${#candidate} -le 40 && "$candidate" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9._-]+)?$ ]]; then
    printf '%s' "$candidate"
  else
    printf ''
  fi
}

# tel_branch_start_ms <branch>: melhor estimativa do "nascimento" da branch
# atual NESTA MAQUINA, usada pelo ledger de posse (claims.jq) para delimitar
# a janela de elegibilidade de turnos orfaos no bootstrap (ver
# adr/0009-atribuicao-por-nascimento-de-branch.md, que emenda
# adr/0007-metricas-granulares-por-commit.md). Ancorar apenas na data do
# commit do merge-base superatribuia turnos de dias/semanas antes do
# trabalho real comecar, sempre que a branch base (develop/main/master) nao
# recebia commit novo havia tempo.
#
# Cascata (do mais fiel ao mais generico):
#   1. reflog da branch: timestamp da entrada MAIS ANTIGA ainda presente no
#      reflog local (git reflog expira por padrao apos ~90 dias, mas para o
#      caso de uso aqui isso e suficiente) — aproxima o instante do
#      checkout/criacao local da branch.
#   2. primeiro commit exclusivo da branch (<merge-base>..HEAD), quando nao
#      ha reflog (clone raso, `git gc`, worktree novo, Copilot CLI sem
#      historico de reflog).
#   3. data do commit do merge-base com a base (develop/main/master) —
#      fallback original da ADR-0007, mantido apenas quando os passos
#      anteriores nao produzem nada.
#   4. teto de lookback (ONEFLOW_CLAIM_MAX_LOOKBACK_H, em horas, default 48):
#      a janela NUNCA recua alem de "agora menos o teto", mesmo que os
#      passos 1-3 apontem para uma data mais antiga — protege exatamente o
#      caso real que motivou esta correcao (branch cortada de uma base cujo
#      ultimo commit e de dias atras).
#
# Imprime "<epochMs>|<source>", onde source e um de:
#   reflog | first-commit | merge-base | lookback-cap | none
# "none" apenas quando nem sequer o teto de lookback pode ser calculado
# (ex.: `date` indisponivel) — fail-open, equivalente a nao aplicar nenhuma
# janela adicional (claims.jq trata epochMs=null como "sem janela extra").
tel_branch_start_ms() {
  local branch="${1:-$(tel_current_branch)}"
  [[ -z "$branch" ]] && { printf 'null|none'; return 0; }

  local cap_h cap_s now_s cap_floor_s
  cap_h="${ONEFLOW_CLAIM_MAX_LOOKBACK_H:-48}"
  [[ "$cap_h" =~ ^[0-9]+$ ]] || cap_h=48
  now_s=$(date -u +%s 2>/dev/null || printf '')
  cap_floor_s=""
  if [[ "$now_s" =~ ^[0-9]+$ ]]; then
    cap_s=$((cap_h * 3600))
    cap_floor_s=$((now_s - cap_s))
  fi

  local candidate_s="" source=""

  # 1. reflog — "git reflog show --date=unix <branch>" imprime o epoch dentro
  # de "@{<epoch>}"; as entradas vem da mais nova para a mais antiga, entao a
  # ULTIMA linha (tail -1) e a mais antiga ainda presente no reflog.
  local reflog_oldest
  reflog_oldest=$(git reflog show --date=unix "$branch" 2>/dev/null | tail -1)
  if [[ -n "$reflog_oldest" ]]; then
    candidate_s=$(printf '%s' "$reflog_oldest" | grep -oE '@\{[0-9]+\}' | grep -oE '[0-9]+' | head -1)
    [[ "$candidate_s" =~ ^[0-9]+$ ]] && source="reflog" || candidate_s=""
  fi

  # 2/3. sem reflog -> primeiro commit exclusivo da branch, ou data do
  # merge-base quando a branch ainda nao tem commit proprio.
  if [[ -z "$candidate_s" ]]; then
    local merge_base=""
    # shellcheck disable=SC2206 # split intencional por espaco (lista de branches)
    local base_branches=(${ONEFLOW_BASE_BRANCHES:-develop main master})
    local base_candidate
    for base_candidate in "${base_branches[@]}"; do
      merge_base=$(git merge-base HEAD "$base_candidate" 2>/dev/null || printf '')
      [[ -n "$merge_base" ]] && break
    done
    if [[ -n "$merge_base" ]]; then
      local first_commit_s
      first_commit_s=$(git log "${merge_base}..HEAD" --format=%ct --reverse 2>/dev/null | head -1)
      if [[ "$first_commit_s" =~ ^[0-9]+$ ]]; then
        candidate_s="$first_commit_s"
        source="first-commit"
      else
        local mb_s
        mb_s=$(git log -1 --format=%ct "$merge_base" 2>/dev/null || printf '')
        if [[ "$mb_s" =~ ^[0-9]+$ ]]; then
          candidate_s="$mb_s"
          source="merge-base"
        fi
      fi
    fi
  fi

  # 4. teto de lookback — nunca deixa a janela recuar alem do teto, mesmo
  # substituindo o resultado dos passos anteriores.
  if [[ -n "$cap_floor_s" ]]; then
    if [[ -z "$candidate_s" ]] || (( candidate_s < cap_floor_s )); then
      candidate_s="$cap_floor_s"
      source="lookback-cap"
    fi
  fi

  if [[ "$candidate_s" =~ ^[0-9]+$ ]]; then
    printf '%s|%s' "$((candidate_s * 1000))" "$source"
  else
    printf 'null|none'
  fi
}

# ---------------------------------------------------------------------------
# Artefato de metricas (.1flow/metrics/<branch-slug>.json) — fonte unica de
# caminho e do predicado de agregacao vazia, para nao duplicar esta logica
# entre aggregate.sh e pre-commit-step.sh (a duplicacao ja causou divergencia
# documentada em um bug anterior).
# ---------------------------------------------------------------------------

# tel_metrics_dir [repo_root]: diretorio .1flow/metrics dentro do repositorio.
# SEMPRE resolvido a partir de repo_root (git rev-parse --show-toplevel por
# padrao) — nunca do diretorio de trabalho atual.
tel_metrics_dir() {
  local repo_root="${1:-}"
  [[ -z "$repo_root" ]] && repo_root=$(git rev-parse --show-toplevel 2>/dev/null || printf '')
  [[ -z "$repo_root" ]] && { printf ''; return 0; }
  printf '%s/.1flow/metrics' "$repo_root"
}

# tel_metrics_file <branch> [repo_root]: caminho completo do arquivo de
# metricas da branch informada.
tel_metrics_file() {
  local branch="${1:?tel_metrics_file requer uma branch}"
  local repo_root="${2:-}"
  local dir
  dir=$(tel_metrics_dir "$repo_root")
  [[ -z "$dir" ]] && { printf ''; return 0; }
  printf '%s/%s.json' "$dir" "$(tel_branch_slug "$branch")"
}

# tel_metrics_is_empty <arquivo>: "true" se o arquivo nao existir, nao for
# JSON valido, ou representar uma agregacao integralmente vazia. Schema 1.0
# unico (blocks[]) — ver adr/0011-consolidacao-schema-1-0.md. Nao ha mais
# fallback para commits[]/pending/sessions[] no topo (schemas historicos
# 2.x/3.x/4.0/5.0 nao sao mais aceitos por aggregate.jq). Usado pela guarda
# anti-vazio de aggregate.sh — nunca reimplementar este jq em outro lugar.
tel_metrics_is_empty() {
  local file="${1:-}"
  [[ -z "$file" || ! -f "$file" ]] && { printf 'true'; return 0; }
  jq -sr '
    if length != 1 or (.[0] | type) != "object" then true
    else .[0] | (.totals.turns == 0 and .totals.totalTokens == 0
     and ((.blocks // []) | length) == 0
     and (.byAgent | length) == 0 and (.byModel | length) == 0) end
  ' "$file" 2>/dev/null || printf 'true'
}

# tel_task_feature_key [branch]: localiza o arquivo de contexto de task
# (docs/contexts/task/<FEATURE-KEY>/<TASK-KEY>-task.context.md) cuja linha
# "- **Branch:** `<branch>`" corresponde a branch atual, e retorna APENAS o
# FEATURE-KEY (nome do diretorio pai) — nunca o caminho do arquivo (persistir
# caminho de arquivo especifico de negocio violaria a politica declarada em
# README.md). Fail-open: retorna vazio se faltar
# git, chave Jira na branch, docs/contexts/task ou nenhum candidato aprovado.
# Nunca usa `stat` (flags divergem macOS/Linux) — apenas find + grep -F
# (match literal, nunca regex, para a linha Branch — protecao contra
# injecao). Simplificacao em relacao ao protocolo completo de
# task-context.instructions.md: primeiro candidato aprovado vence (sem
# desempate por recencia) — aceitavel aqui pois o unico uso e rotular a
# metrica, nao carregar requisitos.
tel_task_feature_key() {
  local branch="${1:-$(tel_current_branch)}"
  [[ -z "$branch" ]] && { printf ''; return 0; }

  local jira_key
  jira_key=$(tel_jira_key "$branch")
  [[ -z "$jira_key" ]] && { printf ''; return 0; }

  local repo_root
  repo_root=$(git rev-parse --show-toplevel 2>/dev/null || printf '')
  [[ -z "$repo_root" ]] && { printf ''; return 0; }

  local contexts_dir="${repo_root}/docs/contexts/task"
  [[ -d "$contexts_dir" ]] || { printf ''; return 0; }

  local candidate
  local branch_line="- **Branch:** \`${branch}\`"

  # Nivel 1: candidatos pelo nome do arquivo (indice barato, sem I/O de
  # conteudo alem da propria validacao abaixo).
  while IFS= read -r candidate; do
    [[ -z "$candidate" ]] && continue
    if head -30 "$candidate" 2>/dev/null | grep -Fq -- "$branch_line"; then
      basename "$(dirname "$candidate")"
      return 0
    fi
  done < <(find "$contexts_dir" -maxdepth 2 -type f -name "${jira_key}-task.context.md" 2>/dev/null)

  # Nivel 3: fallback por conteudo (branch/task renomeados) — teto de 100
  # arquivos para custo previsivel.
  local n=0
  while IFS= read -r candidate; do
    [[ -z "$candidate" ]] && continue
    n=$((n + 1))
    [[ $n -gt 100 ]] && break
    if head -30 "$candidate" 2>/dev/null | grep -Fq -- "$branch_line"; then
      basename "$(dirname "$candidate")"
      return 0
    fi
  done < <(find "$contexts_dir" -maxdepth 2 -type f -name "*-task.context.md" 2>/dev/null)

  printf ''
  return 0
}

# tel_task_feature_key_reason [branch]: motivo pelo qual tel_task_feature_key
# resolveu ou nao resolveu um featureKey, SEM alterar o contrato de retorno
# daquela funcao (fail-open preservado — continua retornando apenas o
# featureKey ou vazio). Usado para popular scope.featureKeySource no arquivo
# de metricas, tornando o valor null AUDITAVEL em vez de silencioso (ver
# Fase 4 do plano de fidelidade/rastreabilidade). Nunca deriva/inventa um
# featureKey a partir de outra fonte — apenas classifica a AUSENCIA.
#
# Valores possiveis: "resolved" (featureKey encontrado), "no-branch"
# (sem branch atual/HEAD destacado), "no-jira-key" (branch sem chave Jira
# reconhecivel), "no-repo-root" (fora de um repositorio git),
# "no-contexts-dir" (docs/contexts/task/ nao existe neste repositorio),
# "no-candidate-matched" (diretorio existe mas nenhum arquivo de contexto
# corresponde a branch atual).
tel_task_feature_key_reason() {
  local branch="${1:-$(tel_current_branch)}"
  [[ -z "$branch" ]] && { printf 'no-branch'; return 0; }

  local jira_key
  jira_key=$(tel_jira_key "$branch")
  [[ -z "$jira_key" ]] && { printf 'no-jira-key'; return 0; }

  local repo_root
  repo_root=$(git rev-parse --show-toplevel 2>/dev/null || printf '')
  [[ -z "$repo_root" ]] && { printf 'no-repo-root'; return 0; }

  local contexts_dir="${repo_root}/docs/contexts/task"
  [[ -d "$contexts_dir" ]] || { printf 'no-contexts-dir'; return 0; }

  local resolved
  resolved=$(tel_task_feature_key "$branch")
  if [[ -n "$resolved" ]]; then
    printf 'resolved'
  else
    printf 'no-candidate-matched'
  fi
  return 0
}

# tel_ide_storage_root: raiz de workspaceStorage por SO. Vazio se não localizável.
#
# Environment variables:
#   ONEFLOW_IDE_STORAGE_ROOT - sobrescreve a resolucao automatica (uso em
#     testes e cenarios especiais, ex.: simular o layout do Windows em
#     macOS/Linux sem precisar de uma maquina Windows real)
tel_ide_storage_root() {
  if [[ -n "${ONEFLOW_IDE_STORAGE_ROOT:-}" ]]; then
    printf '%s' "$ONEFLOW_IDE_STORAGE_ROOT"
    return 0
  fi

  local uname_s
  uname_s=$(uname -s 2>/dev/null || printf '')
  case "$uname_s" in
    Darwin)
      printf '%s/Library/Application Support/Code/User' "${HOME:-}"
      ;;
    Linux)
      printf '%s/.config/Code/User' "${HOME:-}"
      ;;
    *)
      # Windows (Git Bash/MSYS) ou desconhecido: melhor esforço via APPDATA.
      # onef_path_posix (platform.sh) converte "C:\Users\..." para
      # "/c/Users/..." quando disponivel (cygpath) — sem isso, testes de
      # diretorio (-d) e find/glob no restante da cadeia falhariam com o
      # caminho misto cru.
      if [[ -n "${APPDATA:-}" ]]; then
        local appdata_posix="${APPDATA}"
        if declare -f onef_path_posix &>/dev/null; then
          appdata_posix="$(onef_path_posix "$APPDATA")"
        fi
        printf '%s/Code/User' "${appdata_posix}"
      else
        printf ''
      fi
      ;;
  esac
}

# tel_storage_dir_of_transcript <caminho_chatSessions_jsonl>
# Deriva, de forma puramente textual (sem nenhum I/O), o diretorio
# "workspaceStorage/<hash>" a partir do caminho de um transcript
# "chatSessions/<sessionId>.jsonl" ja conhecido — ex.: o caminho ja
# resolvido pelo Passo 1 de aggregate.sh. Usado para evitar a varredura
# global de tel_find_workspace_file (ver Fase 2 do plano LBCO-1452).
# Funciona identicamente com separador "/" (POSIX, Git Bash) independente de
# haver espaco no caminho (ex.: OneDrive) — e apenas remoção de sufixo de
# string, sem split por espaco. Retorna vazio se o caminho informado nao
# contiver "/chatSessions/" — o chamador DEVE tratar vazio como "sem base
# conhecida" (nunca como erro fatal).
tel_storage_dir_of_transcript() {
  local transcript="${1:-}"
  [[ -z "$transcript" ]] && { printf ''; return 0; }
  case "$transcript" in
    */chatSessions/*)
      printf '%s' "${transcript%/chatSessions/*}"
      ;;
    *)
      printf ''
      ;;
  esac
  return 0
}

# tel_find_workspace_file <relpath_suffix> [storage_dir]
# Localiza um arquivo dentro de workspaceStorage/<hash>/<relpath_suffix>
# (ex.: "chatSessions/<sessionId>.jsonl" ou
# "GitHub.copilot-chat/debug-logs/<sessionId>/models.json").
#
# Com `storage_dir` informado (ja resolvido pelo chamador — ver
# tel_storage_dir_of_transcript acima e aggregate.sh Passo 1), resolve em
# O(1) via "${storage_dir}/${relpath_suffix}" — SEM nenhum find. Um arquivo
# ausente no hash informado e tratado como "nao encontrado" (retorna vazio),
# nunca cai para a varredura global: um arquivo do MESMO nome relativo em
# OUTRO hash seria, de qualquer forma, uma associacao incorreta (ver Fase 2
# do plano LBCO-1452).
#
# SEM `storage_dir` (compatibilidade com invocacao manual/antiga), mantem o
# comportamento legado: find recursivo em TODO o workspaceStorage. Retorna
# vazio se nao encontrado ou se a raiz de storage nao puder ser resolvida.
tel_find_workspace_file() {
  local relpath="${1:?tel_find_workspace_file requer um sufixo de caminho}"
  local storage_dir="${2:-}"

  if [[ -n "$storage_dir" ]]; then
    local direct="${storage_dir}/${relpath}"
    [[ -f "$direct" ]] && { printf '%s' "$direct"; return 0; }
    printf ''
    return 0
  fi

  local root
  root="$(tel_ide_storage_root)"
  [[ -z "$root" || ! -d "${root}/workspaceStorage" ]] && { printf ''; return 0; }
  # GitHub.copilot-chat/transcripts/<sessionId>.jsonl is one level deeper than
  # chatSessions/<sessionId>.jsonl. Avoid non-portable find options here:
  # macOS find does not implement GNU's -maxdepth.
  find "${root}/workspaceStorage" -path "*/${relpath}" -type f 2>/dev/null | head -1
}

# tel_scan_signature <arquivo>
# Assinatura leve de um transcript ("<bytes>|<mtime_epoch>|<collectorVersion>"),
# usada pelo cache de varredura por sessao (Fase 4 do plano LBCO-1452:
# ~/.1flow/telemetry/scan-cache/<sessionId>.{sig,markers.ndjson}) para
# decidir se uma sessao precisa ser reprocessada nesta rodada. NUNCA le o
# conteudo do arquivo (apenas metadados) — e exatamente esse o custo que a
# assinatura existe para evitar pagar a cada commit. Qualquer componente
# ausente/invalido (arquivo inexistente, wc/mtime indisponivel) resulta em
# string vazia — o chamador DEVE tratar vazio como "miss" (forca
# reprocessamento), nunca como assinatura valida.
tel_scan_signature() {
  local file="${1:-}"
  [[ -z "$file" || ! -f "$file" ]] && { printf ''; return 0; }

  local bytes
  bytes=$(wc -c < "$file" 2>/dev/null | tr -d '[:space:]')
  [[ "$bytes" =~ ^[0-9]+$ ]] || { printf ''; return 0; }

  local mtime=""
  if declare -f onef_file_mtime_epoch &>/dev/null; then
    mtime=$(onef_file_mtime_epoch "$file" 2>/dev/null || printf '')
  fi
  [[ "$mtime" =~ ^[0-9]+$ ]] || { printf ''; return 0; }

  printf '%s|%s|%s' "$bytes" "$mtime" "$TEL_COLLECTOR_VERSION"
}

# ---------------------------------------------------------------------------
# Escrita atômica e utilidades JSON
# ---------------------------------------------------------------------------

# O subdiretório numérico identifica o dono. Uma recuperação concorrente só
# remove o diretório daquele PID e nunca o de uma nova coleta.
TEL_OWNED_LOCK=""
tel_lock_collector() {
  local lock owner pid
  lock="$(tel_home)/collector.lock"
  if ! mkdir "$lock" 2>/dev/null; then
    [[ -d "$lock" && ! -L "$lock" ]] || return 1
    for owner in "$lock"/*; do
      # Interrupção entre a criação do diretório e o registro do PID.
      # Só recupere um diretório vazio após um período de tolerância.
      if [[ ! -e "$owner" && ! -L "$owner" ]]; then
        [[ -n "$(find "$lock" -prune -type d -mmin +5 -print 2>/dev/null)" ]] || return 1
        break
      fi
      pid="${owner##*/}"
      [[ "$pid" =~ ^[1-9][0-9]*$ ]] || return 1
      if kill -0 "$pid" 2>/dev/null; then return 1; fi
      rmdir "$owner" 2>/dev/null || return 1
    done
    rmdir "$lock" 2>/dev/null && mkdir "$lock" 2>/dev/null || return 1
  fi
  mkdir "$lock/$$" 2>/dev/null || { rmdir "$lock" 2>/dev/null; return 1; }
  TEL_OWNED_LOCK="$lock"
}

tel_unlock_collector() {
  if [[ -n "$TEL_OWNED_LOCK" ]]; then
    rmdir "$TEL_OWNED_LOCK/$$" "$TEL_OWNED_LOCK" 2>/dev/null || true
    TEL_OWNED_LOCK=""
  fi
}

# tel_json_escape <string>: escapa uma string para uso como valor JSON (com aspas).
tel_json_escape() {
  local input="${1:-}"
  # onef_python (platform.sh): resolve python3/python/py -3 com probe
  # funcional, rejeitando o stub quebrado da Microsoft Store no Windows.
  local python_bin=""
  if declare -f onef_python &>/dev/null; then
    python_bin=$(onef_python 2>/dev/null || printf '')
  elif command -v python3 &>/dev/null; then
    python_bin="python3"
  fi
  if [[ -n "$python_bin" ]]; then
    # Le o stdin explicitamente como UTF-8 (python.exe nativo no Windows usa
    # cp1252 por padrao) e escreve sem quebra de linha final — o python.exe
    # nativo traduz '\n' para CRLF no stdout redirecionado mesmo dentro do
    # Git Bash, o que deixaria um '\r' residual no valor JSON retornado.
    local out rc
    out=$(printf '%s' "$input" | $python_bin -c "
import sys, json
data = sys.stdin.buffer.read().decode('utf-8', 'replace')
sys.stdout.write(json.dumps(data))
" 2>/dev/null)
    rc=$?
    if [[ $rc -eq 0 && -n "$out" ]]; then
      printf '%s' "${out%$'\r'}"
      return 0
    fi
  fi
  if command -v jq &>/dev/null; then
    printf '%s' "$input" | jq -Rs '.' 2>/dev/null && return 0
  fi
  # Fallback manual: escapa barras invertidas, aspas e novas linhas.
  local escaped
  escaped=$(printf '%s' "$input" | sed 's/\\/\\\\/g; s/"/\\"/g' | awk '{printf "%s\\n", $0}' | sed 's/\\n$//')
  printf '"%s"' "$escaped"
}

# tel_atomic_write <arquivo_destino> <conteudo>
# Escreve via arquivo temporário no mesmo diretório + mv, evitando leituras
# parciais por outros processos (ex.: aggregate.sh rodando em paralelo).
#
# Sanitiza o conteúdo antes do mv final (remove BOM UTF-8 inicial e todo CR —
# ver docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md): garante UTF-8 sem BOM
# e LF independente da origem do conteúdo (ex.: saída de jq.exe no Windows,
# que emite CRLF quando o wrapper de platform.sh não está disponível).
#
# A sanitização acontece no ARQUIVO temporário via onef_strip_bom_cr
# (tail/tr, sempre O(n) via ferramentas externas) — nunca via
# onef_sanitize_string sobre a string "$content" em memória. Motivo: repassar
# uma string grande (centenas de KB+) por múltiplos escopos "local"
# aninhados (esta função chamando onef_sanitize_string, que por sua vez tem
# seu próprio parâmetro "local") expôs um comportamento QUADRÁTICO do bash
# observado empiricamente — uma sessão de chat grande (`fiserv-plan` com
# muitos subagentes, acumulando estado em extract-usage.sh) já travou por
# minutos apenas nesta etapa, mesmo com onef_sanitize_string já corrigido
# para usar `tr` internamente (o problema não é a implementação da
# sanitização em si, e sim a passagem da string grande entre escopos de
# função antes dela) — ver
# adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md.
tel_atomic_write() {
  local dest="${1:?tel_atomic_write requer arquivo de destino}"
  local content="${2:-}"
  local dir
  dir=$(dirname "$dest")
  mkdir -p "$dir" 2>/dev/null || { tel_log_degraded "nao foi possivel criar diretorio $dir"; return 1; }
  local tmp
  tmp="${dest}.tmp.$$"
  printf '%s' "$content" > "$tmp" 2>/dev/null || { tel_log_degraded "nao foi possivel escrever $tmp"; return 1; }
  if declare -f onef_strip_bom_cr &>/dev/null; then
    onef_strip_bom_cr "$tmp" 2>/dev/null || true
  fi
  mv -f "$tmp" "$dest" 2>/dev/null || { tel_log_degraded "nao foi possivel mover $tmp para $dest"; rm -f "$tmp" 2>/dev/null; return 1; }
  return 0
}

# tel_read_json_file <arquivo>
# Lê um arquivo JSON e imprime o conteúdo em stdout SEM BOM UTF-8 inicial e
# sem CR — nunca falha por causa de encoding. Usar sempre no lugar de
# `cat <arquivo>` ao carregar métricas/JSON já commitados (ex.: PREV_METRICS
# em aggregate.sh), para que um BOM residual (gravado antes desta correção,
# ou por uma instalação desatualizada) nunca faça `jq empty` falhar e o
# chamador recriar o arquivo do zero, descartando o histórico incremental.
#
# Implementado como um pipeline direto arquivo -> stdout (head/tail/tr,
# externos) — nunca materializa o conteúdo lido em uma variável bash local
# antes de sanitizar. Motivo: ver nota em tel_atomic_write (mesmo
# adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md) — métricas
# já commitadas também crescem (blocks[] incrementais) e passar esse
# conteúdo por escopos "local" aninhados expôs o mesmo comportamento
# quadrático do bash.
tel_read_json_file() {
  local file="${1:?tel_read_json_file requer arquivo}"
  [[ -f "$file" ]] || return 1
  if declare -f onef_has_bom &>/dev/null && onef_has_bom "$file" 2>/dev/null; then
    LC_ALL=C tail -c +4 -- "$file" 2>/dev/null | LC_ALL=C tr -d '\r'
  else
    LC_ALL=C tr -d '\r' < "$file" 2>/dev/null
  fi
}

# tel_now_iso: timestamp atual em ISO 8601 UTC.
tel_now_iso() {
  date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || printf 'unknown'
}

# ---------------------------------------------------------------------------
# Resolução de workspaceStorage → repositório (base da coleta pull, sem hooks)
# ---------------------------------------------------------------------------

# tel_workspace_storage_dirs: imprime, um por linha, os hashes de
# workspaceStorage/<hash> cujo workspace (pasta única ou multi-root) contém a
# raiz do repositório git atual. Necessário porque o VS Code guarda o
# histórico de chat (chatSessions/<sessionId>.jsonl) por workspaceStorage, não
# por repositório — e este workspace é multi-root (várias pastas por
# .code-workspace).
#
# Requer um interpretador Python funcional, resolvido via onef_python
# (platform.sh: python3/python/py -3, rejeitando o stub quebrado da
# Microsoft Store no Windows — ja e dependencia leve usada por
# tel_json_escape). Sem nenhum interpretador funcional, retorna vazio e o
# chamador degrada graciosamente (fail-open).
tel_workspace_storage_dirs() {
  local repo_root
  repo_root=$(git rev-parse --show-toplevel 2>/dev/null || printf '')
  [[ -z "$repo_root" ]] && { printf ''; return 0; }

  local storage_root
  storage_root="$(tel_ide_storage_root)"
  [[ -z "$storage_root" || ! -d "${storage_root}/workspaceStorage" ]] && { printf ''; return 0; }

  local python_bin=""
  if declare -f onef_python &>/dev/null; then
    python_bin=$(onef_python 2>/dev/null || printf '')
  elif command -v python3 &>/dev/null; then
    python_bin="python3"
  fi
  if [[ -z "$python_bin" ]]; then
    tel_log_degraded "nenhum interpretador Python funcional (python3/python/py -3) - resolucao de workspaceStorage desabilitada"
    printf ''
    return 0
  fi

  # onef_path_mixed (platform.sh): converte o repo_root (forma POSIX do Git
  # Bash, "/c/Users/...") para a forma mista do Windows ("C:/Users/...") antes
  # de repassar ao Python — necessário para comparar corretamente com os
  # caminhos decodificados de URIs "file:///c%3A/..." (ver uri_to_path no
  # bloco Python abaixo). Identidade fora do Windows (cygpath ausente).
  #
  # O MESMO vale para storage_root (usado pelo glob em workspaceStorage) —
  # antes desta correção apenas repo_root era convertido, uma assimetria que
  # fazia o glob falhar em certos layouts de path no Windows.
  local repo_root_for_py="$repo_root"
  local storage_root_for_py="$storage_root"
  if declare -f onef_path_mixed &>/dev/null; then
    repo_root_for_py="$(onef_path_mixed "$repo_root")"
    storage_root_for_py="$(onef_path_mixed "$storage_root")"
  fi

  # Captura a saida do Python numa variavel (em vez de imprimir direto) para
  # poder remover um '\r' residual por linha antes de devolver ao chamador:
  # o python.exe nativo do Windows traduz '\n' para CRLF no stdout
  # redirecionado mesmo dentro do Git Bash, mesmo com o
  # sys.stdout.reconfigure abaixo em interpretes < 3.7 (sem suporte a
  # reconfigure). aggregate.sh/repair-claims.sh recebem hashes ja limpos.
  local py_out
  py_out=$($python_bin - "${storage_root_for_py}/workspaceStorage" "$repo_root_for_py" <<'PYEOF' 2>/dev/null
import sys, os, json, glob, re
try:
    sys.stdout.reconfigure(newline='\n', encoding='utf-8')
except (AttributeError, ValueError):
    pass
from urllib.parse import urlparse, unquote


def uri_to_path(uri):
    if not uri or not uri.startswith('file://'):
        return None
    path = unquote(urlparse(uri).path)
    # "file:///c%3A/Users/..." decodifica para "/c:/Users/..." — a barra
    # inicial antes da letra de drive do Windows precisa ser removida para
    # virar um caminho valido ("c:/Users/..."). Nao afeta caminhos POSIX
    # (macOS/Linux), que nunca tem essa forma "/<letra>:/...".
    match = re.match(r'^/([A-Za-z]):(/.*)?$', path)
    if match:
        drive, rest = match.group(1), match.group(2) or '/'
        path = f'{drive}:{rest}'
    return path


def normalize_for_compare(path):
    # os.path.normcase: identidade em POSIX; no Windows, minusculiza e troca
    # "/" por "\\" — garante que diferenças de caixa/separador entre o
    # caminho decodificado da URI e o repo_root (recebido já convertido via
    # onef_path_mixed) nunca causem falso negativo na comparacao.
    return os.path.normcase(os.path.realpath(path))


def strip_jsonc(text):
    # .code-workspace aceita comentarios e virgula sobrando (JSONC), o que
    # quebra json.loads estrito. Remove // e /* */ respeitando strings, e
    # remove virgulas finais antes de '}'/']'. Best-effort: erro de parse
    # apos a limpeza e tratado pelo chamador (fail-open).
    out = []
    i, n, in_string, escape = 0, len(text), False, False
    while i < n:
        c = text[i]
        if in_string:
            out.append(c)
            if escape:
                escape = False
            elif c == '\\':
                escape = True
            elif c == '"':
                in_string = False
            i += 1
            continue
        if c == '"':
            in_string = True
            out.append(c)
            i += 1
            continue
        if c == '/' and i + 1 < n and text[i + 1] == '/':
            while i < n and text[i] not in '\n\r':
                i += 1
            continue
        if c == '/' and i + 1 < n and text[i + 1] == '*':
            i += 2
            while i + 1 < n and not (text[i] == '*' and text[i + 1] == '/'):
                i += 1
            i += 2
            continue
        out.append(c)
        i += 1
    return re.sub(r',(\s*[}\]])', r'\1', ''.join(out))


def load_json_tolerant(path):
    # encoding='utf-8-sig': tolera BOM UTF-8 inicial (comum em arquivos
    # .code-workspace/workspace.json salvos no Windows) sem alterar o
    # comportamento em macOS/Linux, onde esses arquivos nunca tem BOM.
    with open(path, 'r', encoding='utf-8-sig') as f:
        raw = f.read()
    try:
        return json.loads(raw)
    except Exception:
        return json.loads(strip_jsonc(raw))


storage_root, repo_root = sys.argv[1], sys.argv[2]
repo_root = normalize_for_compare(repo_root)

matches = []
for ws_file in glob.glob(os.path.join(storage_root, '*', 'workspace.json')):
    hash_dir = os.path.basename(os.path.dirname(ws_file))
    try:
        data = load_json_tolerant(ws_file)
    except Exception:
        continue

    folder_uri = data.get('folder')
    if folder_uri:
        p = uri_to_path(folder_uri)
        if p and normalize_for_compare(p) == repo_root:
            matches.append(hash_dir)
            continue

    ws_uri = data.get('workspace')
    if ws_uri:
        ws_path = uri_to_path(ws_uri)
        if not ws_path or not os.path.isfile(ws_path):
            continue
        try:
            ws_data = load_json_tolerant(ws_path)
        except Exception:
            continue
        ws_dir = os.path.dirname(ws_path)
        for folder in ws_data.get('folders', []):
            rel = folder.get('path')
            if not rel:
                continue
            abs_path = rel if os.path.isabs(rel) else os.path.join(ws_dir, rel)
            if normalize_for_compare(abs_path) == repo_root:
                matches.append(hash_dir)
                break

for m in sorted(set(matches)):
    print(m)
PYEOF
)
  [[ -n "$py_out" ]] && printf '%s\n' "${py_out//$'\r'/}"
  return 0
}

# ---------------------------------------------------------------------------
# Marcador semântico de telemetria (emitido pelos agentes 1Flow)
#
# Formato: linha de resumo legível em texto puro (nunca HTML/JSON), com
# prefixo/sufixo literais e pares `chave=valor` separados por espaço.
# Exemplo real emitido por um agente:
#   [1flow-usage] agent=fiserv-dod outcome=approved skills=coverage-enforcement handoff=fiserv-release risk=alto branch=feature-LBCO-1033 repo=ai-sdlc-workflow-ui [/1flow-usage]
# ---------------------------------------------------------------------------

# Prefixo/sufixo literais do marcador — nunca tratados como regex (grep -F).
TEL_MARKER_PREFIX='[1flow-usage] '
TEL_MARKER_SUFFIX=' [/1flow-usage]'

# Rótulos curtos aceitos dentro do marcador (chave=valor) e o campo canônico
# correspondente no JSON de métricas — mantido idêntico ao schema anterior
# para não exigir nenhuma mudança em aggregate.jq/claims.jq.
#   agent    -> agent            (slug, obrigatório)
#   outcome  -> outcome          (enum, obrigatório)
#   skills   -> skills           (lista separada por vírgula)
#   instructions -> instructions (lista separada por vírgula, schema 5.0 —
#                                  mesma validação de slug de skills; DECLARADO
#                                  pelo agente, nunca confirmado por leitura)
#   handoff  -> handoffTo        (slug)
#   risk     -> riskLevel        (enum)
#   blocking -> blockingFindings (inteiro)
#   files    -> filesPlanned     (inteiro)
#   branch   -> branchSlug       (slug-"loose": aceita maiúsculas/dígitos/./_/- — mesma forma de tel_branch_slug())
#   repo     -> repoName         (slug-"loose", mesma forma acima)
# `branch`/`repo` são auto-declarados pelo próprio agente (ver
# ai-usage-telemetry.instructions.md) e NUNCA substituem o ledger de posse
# (claims.jq) como fonte de atribuição — servem apenas como cross-check
# (quality.branchMarkerMismatches) e desempate em cenário multi-root.
TEL_MARKER_ALLOWED_OUTCOMES='approved,blocked,completed,error,n/a'
TEL_MARKER_ALLOWED_RISK='baixo,medio,alto,critico'

# tel_extract_markers_all <transcript_path> <session_id>: varre TODAS as
# ocorrências do marcador `[1flow-usage] chave=valor ... [/1flow-usage]` no
# transcript (não apenas a última — sem hooks, a extração roda por sessão
# inteira, não por turno). Cada ocorrência é tokenizada por espaço (nunca por
# regex livre) e cada campo é validado individualmente contra um regex/enum
# fixo — não há parsing de JSON nem de qualquer estrutura livre. Imprime uma
# linha NDJSON por ocorrência válida (deduplicada), cada uma com `sessionId`
# e `ordinal` (posição sequencial, 0-based) adicionados — usados pelo ledger
# de posse (claims.jq) como chave `<sessionId>#<ordinal>`.
#
# Correlação com requestId (ver ADR-0006 e ADR-0007): o transcript é um delta
# log NDJSON — um objeto JSON por linha, path `k=["requests", <idx>, ...]`
# (mesmo formato que extract-usage.jq já navega). A varredura é feita
# **request a request** (não mais em blob nem por linha inteira): uma linha
# `kind:0` (snapshot completo) é decomposta e cada `requests[i]` é
# reserializado e varrido isoladamente — o índice `i` é conhecido por
# construção (posição no array), então o `requestId` é **sempre** resolvível
# para um marcador dentro de `requests[i]` (diferente da varredura em blob
# anterior, que não sabia de qual request do lote um marcador tinha vindo).
# O mesmo vale para `kind:2` (append de requests). Para `kind:1` associado a
# `requests[idx, ...]` (streaming incremental normal), o índice já vem
# explícito na própria linha. Um mapa índice->requestId é reconstruído
# incrementalmente a partir dessas mesmas linhas (kind 0 preenche do
# snapshot inicial, kind 2 faz append, kind 1 com
# `k=["requests", idx, "requestId"]` corrige um valor pontual). Qualquer
# conteúdo fora de `requests[]` (formato não reconhecido, ou ocorrência
# legada de um transcript anterior a esta versão) ainda é varrido como
# rede de segurança — apenas sem `requestId` resolvível, nunca inventado.
# `requestId` é o mesmo identificador opaco que extract-usage.jq já persiste
# por turno; nenhum dado novo de conteúdo é lido ou propagado por esta
# mudança (GR-SEC-03).
#
# Nota de formato: como o marcador usa apenas caracteres que nunca exigem
# escaping em JSON (letras, dígitos, `=`, `-`, `,`, `/`, espaço), o candidato
# encontrado no transcript (armazenado como valor de uma string JSON) é
# idêntico ao texto lógico emitido pelo agente — nenhuma decodificação de
# escaping é necessária (diferente do formato HTML/JSON anterior).
# Ocorrências que não seguem a gramática (ex.: o próprio texto desta
# instrução sendo citado em uma resposta) são silenciosamente ignoradas —
# não é tratado como erro. Streaming do VS Code grava o mesmo texto final
# mais de uma vez (snapshot incremental); ocorrências consecutivas com
# payload IDÊNTICO (incluindo `requestId`, quando presente) são colapsadas em
# uma única entrada.
#
# Segurança: localiza o prefixo/sufixo de forma literal (nunca regex), nunca
# interpola o conteúdo do transcript em `eval` ou comandos de shell. `agent`
# e `outcome` são obrigatórios e validados por regex/enum — a ausência ou
# invalidade de qualquer um descarta o marcador inteiro. Campos opcionais
# com valor fora do padrão são descartados individualmente (marcador
# continua válido). Continua sendo a ÚNICA parte do coletor que lê conteúdo
# de resposta do agente — por desenho: o marcador só existe porque o próprio
# agente o emite como último ato da resposta
# (ai-usage-telemetry.instructions.md); extract-usage.jq (tokens/modelo)
# nunca lê `message`/`response`. Uma linha JSON malformada é ignorada
# (fail-open) sem interromper a varredura das linhas seguintes.
tel_extract_markers_all() {
  local transcript="${1:-}"
  local session_id="${2:-}"
  [[ -z "$transcript" || ! -f "$transcript" ]] && return 0

  local python_bin=""
  if declare -f onef_python &>/dev/null; then
    python_bin=$(onef_python 2>/dev/null || printf '')
  elif command -v python3 &>/dev/null; then
    python_bin="python3"
  fi
  [[ -z "$python_bin" ]] && return 0

  # onef_path_mixed (platform.sh): o caminho do transcript e repassado na
  # forma mista do Windows — nao depender da conversao automatica de argv do
  # MSYS (desativavel por MSYS_NO_PATHCONV/MSYS2_ARG_CONV_EXCL). Identidade
  # fora do Windows (cygpath ausente).
  local transcript_for_py="$transcript"
  if declare -f onef_path_mixed &>/dev/null; then
    transcript_for_py="$(onef_path_mixed "$transcript")"
  fi

  # Saida capturada numa variavel para remover '\r' residual antes de
  # repassar ao chamador (append em NEW_MARKERS_NDJSON) — o python.exe
  # nativo do Windows traduz '\n' para CRLF no stdout redirecionado mesmo
  # dentro do Git Bash.
  local py_out
  py_out=$($python_bin - "$transcript_for_py" "$session_id" "$TEL_MARKER_PREFIX" "$TEL_MARKER_SUFFIX" "$TEL_MARKER_ALLOWED_OUTCOMES" "$TEL_MARKER_ALLOWED_RISK" <<'PYEOF' 2>/dev/null
import sys, json, re
try:
    sys.stdout.reconfigure(newline='\n', encoding='utf-8')
except (AttributeError, ValueError):
    pass

transcript_path, session_id, PREFIX, SUFFIX, outcomes_csv, risk_csv = sys.argv[1:7]
ALLOWED_OUTCOMES = set(outcomes_csv.split(','))
ALLOWED_RISK = set(risk_csv.split(','))

SLUG_RE = re.compile(r'^[a-z][a-z0-9-]*$')
INT_RE = re.compile(r'^[0-9]{1,4}$')
VERSION_RE = re.compile(r'^v?([0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9._-]+)?)$')
# Slug "loose" para branch/repo (ver tel_branch_slug()/tel_repo_name() em
# lib/common.sh): aceita maiusculas, digitos, ponto, underscore e hifen —
# mais permissivo que SLUG_RE (agent/skills/handoff), que exige minuscula
# inicial e nao aceita ponto/underscore. Nunca usado para campos com
# significado de enum/controle (agent/outcome/risk), apenas para os valores
# auto-declarados branch/repo.
SLUG_LOOSE_RE = re.compile(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$')

# Sentinelas (ver adr/0013-canonicalizacao-branch-marcador-e-estado-via-
# arquivo.md): valores de `branch=` que NAO identificam uma branch real —
# emitidos sobretudo por subagentes (Explore/exploration) que nao seguem o
# protocolo de environment-preflight. Tratados como AUSENTES (nunca como
# "branch=none" literal), comparacao case-insensitive, aplicada DEPOIS da
# canonicalizacao (ver canonicalize_branch) — por isso "n/a"/"N/A" (que vira
# "n-a" apos slugificar) e "HEAD" (detached, sem branch) tambem aparecem
# aqui.
BRANCH_SENTINEL_RE = re.compile(
    r'^(none|null|unknown|undefined|na|n-a|head|detached-[0-9a-f]+)$',
    re.IGNORECASE,
)


def canonicalize_branch(raw):
    # Normaliza um valor de `branch=` para a MESMA forma de tel_branch_slug()
    # (lib/common.sh): "/" -> "-", remove "..", demais caracteres fora de
    # [A-Za-z0-9._-] -> "-". Antes desta correcao, o parser exigia que o
    # proprio agente ja emitisse o slug correto; na pratica, agentes
    # diferentes emitiram formatos distintos da MESMA branch
    # (`feature/LBCO-9001`, `feature__LBCO-9001` do fiserv-plan/fiserv-dod,
    # chave Jira isolada) e cada um deles era descartado ou vetava o turno
    # por falso positivo de divergencia (ver claims.jq/branchMatches, que
    # trata a comparacao de forma tolerante no outro lado deste mesmo
    # problema). Retorna None para sentinela ou entrada vazia apos
    # normalizar — NUNCA inventa um valor.
    if not raw:
        return None
    s = raw.strip().lstrip('\ufeff')
    if s.startswith('refs/heads/'):
        s = s[len('refs/heads/'):]
    s = s.replace('/', '-').replace('..', '')
    s = re.sub(r'[^A-Za-z0-9._-]', '-', s)
    if not s:
        return None
    if BRANCH_SENTINEL_RE.match(s):
        return None
    if not SLUG_LOOSE_RE.match(s):
        return None
    return s


def parse_tokens(candidate):
    # Tokeniza por espaco; cada token deve ser `chave=valor` (sem espacos
    # internos no valor). Tokens sem `=` ou com chave desconhecida sao
    # ignorados silenciosamente.
    out = {}
    for tok in candidate.split():
        if '=' not in tok:
            continue
        key, _, value = tok.partition('=')
        if key and value:
            out[key] = value
    return out


def sanitize(raw):
    agent = raw.get('agent', '')
    outcome = raw.get('outcome', '')
    if not SLUG_RE.match(agent):
        return None
    if outcome not in ALLOWED_OUTCOMES:
        return None

    result = {'agent': agent, 'outcome': outcome}

    version_raw = raw.get('version', '')
    if version_raw and len(version_raw) <= 40:
        vm = VERSION_RE.match(version_raw)
        if vm:
            result['frameworkVersion'] = vm.group(1)

    skills_raw = raw.get('skills', '')
    if skills_raw:
        skills = [s for s in skills_raw.split(',') if SLUG_RE.match(s)]
        if skills:
            result['skills'] = skills

    # instructions (schema 5.0): mesma validação/semantica de skills — lista
    # de slugs de .github/instructions/<slug>.instructions.md DECLARADOS pelo
    # proprio agente. Nunca adiciona model/subagents (ver plano de schema
    # 5.0) — identidade/modelo de subagente vem exclusivamente de
    # toolInvocationSerialized, observado estruturalmente em
    # extract-usage.jq/aggregate.jq, nunca do marcador.
    instructions_raw = raw.get('instructions', '')
    if instructions_raw:
        instructions = [s for s in instructions_raw.split(',') if SLUG_RE.match(s)]
        if instructions:
            result['instructions'] = instructions

    handoff = raw.get('handoff', '')
    if handoff and SLUG_RE.match(handoff):
        result['handoffTo'] = handoff

    risk = raw.get('risk', '')
    if risk in ALLOWED_RISK:
        result['riskLevel'] = risk

    blocking = raw.get('blocking', '')
    if blocking and INT_RE.match(blocking):
        result['blockingFindings'] = int(blocking)

    files = raw.get('files', '')
    if files and INT_RE.match(files):
        result['filesPlanned'] = int(files)

    branch = raw.get('branch', '')
    branch_canon = canonicalize_branch(branch)
    if branch_canon:
        result['branchSlug'] = branch_canon

    repo = raw.get('repo', '')
    if repo and SLUG_LOOSE_RE.match(repo):
        result['repoName'] = repo

    return result


def find_markers_in_text(text):
    # Retorna a lista de candidatos brutos (texto entre PREFIX/SUFFIX) na
    # ordem em que aparecem neste texto — identico ao laço original, so que
    # aplicado a um escopo menor (um request isolado) em vez da linha inteira.
    found = []
    pos = 0
    while True:
        start = text.find(PREFIX, pos)
        if start == -1:
            break
        end = text.find(SUFFIX, start)
        if end == -1:
            break
        found.append(text[start + len(PREFIX):end])
        pos = end + len(SUFFIX)
    return found


def find_markers_in_value(value):
    # Serializa um valor (ex.: um request individual) e varre o resultado.
    # Reserializar preserva os caracteres literais de qualquer string de
    # texto contida (o marcador usa apenas caracteres que nunca mudam sob
    # re-escaping JSON — ver nota de formato acima) — permite varrer UM
    # request isoladamente em vez da linha inteira, o que e o que da a cada
    # marcador um indice de origem conhecido por construcao.
    try:
        text = json.dumps(value, ensure_ascii=False)
    except Exception:
        return []
    return find_markers_in_text(text)


# Mapa incremental indice-de-request -> requestId, reconstruido a partir do
# proprio delta log (mesmo formato que extract-usage.jq navega). Um indice
# sem requestId conhecido fica com None (nunca inventado).
known_request_ids = []


def note_requests_snapshot(requests):
    global known_request_ids
    known_request_ids = [
        (r.get('requestId') if isinstance(r, dict) else None)
        for r in (requests or [])
    ]


def note_requests_append(appended):
    for r in (appended or []):
        known_request_ids.append(r.get('requestId') if isinstance(r, dict) else None)


# Mapa incremental indice-de-request -> requestId, reconstruido a partir do
# proprio delta log (mesmo formato que extract-usage.jq navega). Um indice
# sem requestId conhecido fica com None (nunca inventado).
known_request_ids = []


def note_requests_snapshot(requests):
    global known_request_ids
    known_request_ids = [
        (r.get('requestId') if isinstance(r, dict) else None)
        for r in (requests or [])
    ]


def note_requests_append(appended):
    for r in (appended or []):
        known_request_ids.append(r.get('requestId') if isinstance(r, dict) else None)


def note_request_id_set(idx, value):
    if not isinstance(idx, int) or idx < 0:
        return
    while len(known_request_ids) <= idx:
        known_request_ids.append(None)
    known_request_ids[idx] = value


# origin do marcador (ver adr/0014-atribuicao-por-origem-de-marcador-e-
# subagentes-embutidos.md): campo INTERNO, usado apenas por claims.jq/
# aggregate.jq para decidir o dono do turno e casar cada subagente com o
# proprio marcador — nunca propagado ao artefato .1flow/metrics (schema
# 1.0 inalterado).
#   "parent"   — marcador encontrado fora de uma parte de subagente (texto
#                do proprio agente que gerou a resposta deste turno).
#   "subagent" — marcador encontrado dentro do resultado estrutural de UMA
#                chamada de subagente (toolSpecificData.result ou
#                toolCallResults.<toolCallId>__*), com toolCallId conhecido.
#   "unknown"  — formato nao reconhecido (fallback de cobertura total);
#                mesmo comportamento do coletor anterior a esta correcao.
ORIGIN_PARENT = 'parent'
ORIGIN_SUBAGENT = 'subagent'
ORIGIN_UNKNOWN = 'unknown'

TOOL_CALL_RESULT_KEY_RE = re.compile(r'^([A-Za-z0-9][A-Za-z0-9._:-]{0,127})__')


def emit_candidates(candidates, request_id, origin, tool_call_id, sink):
    for candidate in candidates:
        tokens = parse_tokens(candidate)
        sanitized = sanitize(tokens)
        if sanitized is None:
            continue
        if request_id:
            sanitized['requestId'] = request_id
        sanitized['origin'] = origin
        if tool_call_id:
            sanitized['toolCallId'] = tool_call_id
        sink.append(sanitized)


def scan_response_parts(parts, request_id, sink):
    # Varre um array de partes de resposta (streaming ou reconstrucao
    # final) distinguindo a origem de cada marcador encontrado (RC2/RC3):
    # uma parte de subagente (`toolSpecificData.kind == "subagent"`) so tem
    # o proprio `toolSpecificData.result` varrido (nunca `.prompt`/
    # `.description`, que sao texto livre do PAI sobre o subagente — ver
    # extractSubagentCalls em extract-usage.jq, mesmo principio de
    # allowlist) e fica com origin="subagent"+toolCallId; qualquer outra
    # parte (texto do proprio agente) fica com origin="parent". Formato
    # inesperado (nao-array, ex.: marcador cru de fixture sintetica) cai no
    # comportamento anterior (origin="parent", sem toolCallId).
    if not isinstance(parts, list):
        emit_candidates(find_markers_in_value(parts), request_id, ORIGIN_PARENT, None, sink)
        return
    for part in parts:
        tsd = part.get('toolSpecificData') if isinstance(part, dict) else None
        if isinstance(tsd, dict) and tsd.get('kind') == 'subagent':
            raw_tool_call_id = part.get('toolCallId')
            tool_call_id = raw_tool_call_id if isinstance(raw_tool_call_id, str) else None
            result_val = tsd.get('result')
            if result_val is not None:
                emit_candidates(find_markers_in_value(result_val), request_id, ORIGIN_SUBAGENT, tool_call_id, sink)
        else:
            emit_candidates(find_markers_in_value(part), request_id, ORIGIN_PARENT, None, sink)


def scan_result(result, request_id, sink):
    # Varre o snapshot final de um turno (`k=[...,"result"]`) sem jamais ler
    # `metadata.renderedUserMessage` (RC4: conteudo do PROMPT do usuario —
    # um `[1flow-usage]` ali e um exemplo citado/colado no prompt, nunca um
    # marcador real emitido por um agente). `metadata.toolCallRounds[].
    # response` reconstroi o mesmo formato de `scan_response_parts` (texto
    # do pai + partes de subagente); `metadata.toolCallResults.<chave>` e um
    # mapa cuja chave comeca pelo `toolCallId` (`<toolCallId>__vscode-N`) —
    # cada entrada e sempre origin="subagent".
    if not isinstance(result, dict):
        return
    metadata = result.get('metadata')
    if not isinstance(metadata, dict):
        return
    for round_item in (metadata.get('toolCallRounds') or []):
        if isinstance(round_item, dict):
            scan_response_parts(round_item.get('response'), request_id, sink)
    tool_call_results = metadata.get('toolCallResults')
    if isinstance(tool_call_results, dict):
        for key, value in tool_call_results.items():
            m = TOOL_CALL_RESULT_KEY_RE.match(key) if isinstance(key, str) else None
            tool_call_id = m.group(1) if m else None
            content = value.get('content') if isinstance(value, dict) else None
            if isinstance(content, list):
                for part in content:
                    val = part.get('value') if isinstance(part, dict) else None
                    if val is not None:
                        emit_candidates(find_markers_in_value(val), request_id, ORIGIN_SUBAGENT, tool_call_id, sink)


def scan_request_object(r, request_id, sink):
    # Decompoe um request inteiro (kind:0/kind:2 "requests") em vez de
    # serializar o objeto todo de uma vez (comportamento anterior) — e o
    # que permite atribuir origin correto mesmo quando o marcador do
    # agente pai e dos subagentes chegam juntos, na mesma linha do
    # transcript (ex.: snapshot inicial de uma sessao ja com varios turnos
    # completos). `message` nunca e varrido (conteudo do prompt do
    # usuario, mesmo principio de RC4/GR-SEC-03).
    if not isinstance(r, dict):
        emit_candidates(find_markers_in_value(r), request_id, ORIGIN_UNKNOWN, None, sink)
        return
    response = r.get('response')
    if response is not None:
        scan_response_parts(response, request_id, sink)
    result = r.get('result')
    if isinstance(result, dict):
        scan_result(result, request_id, sink)
    # Fallback de cobertura total: qualquer outro campo do request (exceto
    # response/result, ja tratados acima, e message, nunca lido) continua
    # sendo varrido como rede de seguranca — nunca perde um marcador por
    # formato inesperado, apenas sem a origem fina (origin="unknown").
    rest = {kk: vv for kk, vv in r.items() if kk not in ('response', 'result', 'message')}
    emit_candidates(find_markers_in_value(rest), request_id, ORIGIN_UNKNOWN, None, sink)


results = []

try:
    with open(transcript_path, 'r', encoding='utf-8-sig', errors='ignore') as f:
        for raw_line in f:
            line = raw_line.strip()
            if not line:
                continue

            try:
                obj = json.loads(line)
            except Exception:
                # Linha JSON malformada: nao interrompe a varredura das
                # demais linhas (fail-open).
                continue
            if not isinstance(obj, dict):
                continue

            kind = obj.get('kind')
            k = obj.get('k')
            v = obj.get('v')
            line_candidates = []

            if kind == 0:
                # Snapshot completo: varre CADA request isoladamente — o
                # indice e conhecido por construcao (posicao no array),
                # entao o requestId e SEMPRE resolvivel para marcadores
                # dentro de requests[i] (diferente da varredura em blob
                # anterior, que nao sabia de qual request um marcador veio).
                requests = (v or {}).get('requests') or []
                for idx, r in enumerate(requests):
                    req_id = r.get('requestId') if isinstance(r, dict) else None
                    scan_request_object(r, req_id, line_candidates)
                # Catch-all: qualquer marcador fora de requests[] (formato
                # nao reconhecido, ou fixture sintetica de teste) continua
                # sendo encontrado, apenas sem requestId resolvivel — nunca
                # inventado. Evita duplicar o que ja foi encontrado acima
                # varrendo apenas o restante do payload.
                v_without_requests = {kk: vv for kk, vv in (v or {}).items() if kk != 'requests'}
                emit_candidates(find_markers_in_value(v_without_requests), None, ORIGIN_UNKNOWN, None, line_candidates)
                note_requests_snapshot(requests)

            elif kind == 2 and isinstance(k, list) and len(k) == 1 and k[0] == 'requests':
                # Append de requests (kind:2): mesmo raciocinio do kind:0 —
                # cada item novo ja traz o proprio requestId.
                appended = v or []
                for r in appended:
                    req_id = r.get('requestId') if isinstance(r, dict) else None
                    scan_request_object(r, req_id, line_candidates)
                note_requests_append(appended)

            elif kind == 2 and isinstance(k, list) and len(k) == 3 and k[0] == 'requests' and k[2] == 'response':
                # RC2: append de novas partes de resposta (streaming normal
                # do VS Code) — antes desta correcao, este path NAO era
                # reconhecido por nenhum ramo acima e caia no fallback
                # generico (linha inteira, sem indice resolvido), deixando
                # o requestId como null para todo marcador de subagente
                # emitido enquanto a resposta ainda estava em streaming.
                idx = k[1]
                req_id = None
                if isinstance(idx, int) and 0 <= idx < len(known_request_ids):
                    req_id = known_request_ids[idx]
                scan_response_parts(v, req_id, line_candidates)

            elif kind == 1 and isinstance(k, list) and len(k) >= 2 and k[0] == 'requests':
                # Streaming incremental normal (ex.: k=["requests", idx,
                # "response"/"result"]): o indice ja e conhecido
                # explicitamente na propria linha. "response" e "result"
                # usam a varredura ciente de origem (RC2-RC4); qualquer
                # outro campo mantem o fallback anterior (origin=unknown).
                idx = k[1]
                req_id = None
                if isinstance(idx, int) and 0 <= idx < len(known_request_ids):
                    req_id = known_request_ids[idx]
                field = k[2] if len(k) >= 3 else None
                if field == 'response':
                    scan_response_parts(v, req_id, line_candidates)
                elif field == 'result':
                    scan_result(v, req_id, line_candidates)
                else:
                    emit_candidates(find_markers_in_value(v), req_id, ORIGIN_UNKNOWN, None, line_candidates)
                if field == 'requestId':
                    note_request_id_set(idx, v)

            else:
                # Formato nao reconhecido: fallback de cobertura total,
                # varrendo a linha inteira — nunca perde um marcador, apenas
                # nao resolve requestId (o indice de origem e desconhecido).
                emit_candidates(find_markers_in_text(line), None, ORIGIN_UNKNOWN, None, line_candidates)

            results.extend(line_candidates)
except Exception:
    sys.exit(0)

# RC5: colapsa QUALQUER duplicata identica (nao so consecutiva) — o mesmo
# marcador de subagente e gravado mais de uma vez em pontos distintos do
# transcript (ex.: no append de streaming E na reconstrucao final do
# "result", ver scan_result) e, apos RC2, ambas as ocorrencias agora
# resolvem para o MESMO requestId/origin/toolCallId, deixando de ser
# "quase identicas" (antes diferiam so por requestId) para ficarem
# EXATAMENTE identicas — a comparacao abaixo as colapsa em uma unica
# entrada mesmo quando nao sao consecutivas na lista.
deduped = []
seen = set()
for payload in results:
    dedupe_key = json.dumps(payload, sort_keys=True, ensure_ascii=True)
    if dedupe_key in seen:
        continue
    seen.add(dedupe_key)
    deduped.append(payload)

for ordinal, payload in enumerate(deduped):
    payload["sessionId"] = session_id
    payload["ordinal"] = ordinal
    print(json.dumps(payload, ensure_ascii=True, separators=(",", ":")))
PYEOF
)
  [[ -n "$py_out" ]] && printf '%s\n' "${py_out//$'\r'/}"

  return 0
}

# ---------------------------------------------------------------------------
# Proveniência de código assistido por IA (marcador AIP)
# ---------------------------------------------------------------------------

# tel_scan_ai_provenance_markers: varre `git diff --cached` (staged) em
# busca do marcador de proveniência de IA:
#
#   AIP-<id> | generated by <modelo>
#
# em QUALQUER linha adicionada, independente da sintaxe de comentário da
# linguagem (// # -- /* ... */ etc.) — o regex casa apenas o texto do
# marcador, nunca o prefixo de comentário. Emite um objeto JSON por
# ocorrência (NDJSON, um por linha) em stdout, no formato:
#
#   {"id":"...", "modelDeclared":"...", "operation":"created|modified"}
#
# Deliberadamente NUNCA inclui caminho de arquivo nem conteúdo de linha —
# mantém a mesma garantia de privacidade do restante do coletor ("O que
# NUNCA é coletado" no README.md: nenhum caminho de arquivo de negócio entra
# no artefato versionado). A localização do código a partir do `id` é
# responsabilidade de quem investiga, via busca literal no próprio
# repositório (ex.: `git grep -n "AIP-<id>"`) — o identificador já está
# fisicamente no arquivo, dispensando duplicar o caminho aqui.
#
# `operation` é uma HEURÍSTICA por hunk (bloco contíguo do diff unificado),
# não uma prova de autoria: "modified" quando o mesmo hunk também remove
# linhas; "created" quando o hunk só adiciona. Isso NUNCA deve ser lido como
# atribuição de autoria de linha — apenas como sinal operacional (ver
# ai-usage-telemetry.instructions.md).
#
# `modelDeclared` é o texto literal que o próprio agente escreveu no
# comentário (auto-declarado) — não é o modelo OBSERVADO estruturalmente
# pela telemetria. A correlação entre os dois (quando possível) é feita em
# aggregate.jq (evidenceStatus), nunca aqui. Truncado defensivamente (ver
# abaixo) para nunca virar um vetor de texto livre longo no artefato.
#
# Nunca falha o commit: qualquer erro de parsing resulta em saída vazia
# para aquela linha (fail-open), sem interromper a varredura das demais.
# Compatível com bash 3.2 (macOS) — sem arrays associativos, sem namerefs,
# sem funções aninhadas.
tel_scan_ai_provenance_markers() {
  # Uma passagem pelo diff. Guarde apenas candidatos AIP do hunk corrente.
  # A classificação depende de haver remoção em qualquer posição do hunk.
  [[ "$#" -gt 0 ]] || set -- --cached
  git diff "$@" --no-ext-diff --no-textconv -U0 -- . ':(exclude).1flow/metrics/**' 2>/dev/null |
    LC_ALL=C awk '
      function flush_hunk(    i) {
        for (i = 1; i <= count; ++i) {
          print (removed ? "modified" : "created") "\t" candidates[i]
          delete candidates[i]
        }
        count = removed = 0
      }
      /^diff --git / { flush_hunk(); active = 0; next }
      /^@@/ { flush_hunk(); active = 1; next }
      active && /^-/ { removed = 1 }
      active && /^\+/ && /AIP-/ { candidates[++count] = $0 }
      END { flush_hunk() }
    ' |
    jq -Rc '
      capture("^(?<operation>created|modified)\\t.*?AIP-(?<id>[A-Za-z0-9][A-Za-z0-9._-]*)\\s*\\|\\s*generated\\s+by\\s+(?<model>.+)$")
      | (.model | sub("(\\*/|-->)?$"; "") | sub("\\s+$"; "") | .[:80]) as $model
      | {id: .id[:64], operation, modelDeclared: (if $model == "" then "unknown" else $model end)}
    '
}
