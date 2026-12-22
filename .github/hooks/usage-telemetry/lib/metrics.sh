#!/bin/bash
# Persistência do snapshot. Chamado por aggregate.sh a partir da raiz do repositório.

tel_resolve_metrics() {
  METRICS_MODE=$(git config --get oneflow.metricsMode 2>/dev/null || printf 'git')
  case "$METRICS_MODE" in
    sqlite)
      METRICS_FILE="$(git rev-parse --absolute-git-dir)/oneflow/metrics.sqlite3" || return 1
      ;;
    git)
      METRICS_FILE=$(tel_metrics_file "$BRANCH" "$REPO_ROOT")
      if [[ -L .1flow || -L .1flow/metrics ]]; then
        tel_log_degraded "diretório de métricas é link simbólico; escrita ignorada"
        return 1
      fi
      ;;
    local)
      # Cada worktree tem seu diretório Git privado, fora dos arquivos staged.
      local branch_id dir
      dir=$(git rev-parse --absolute-git-dir) || return 1
      branch_id=$(printf '%s' "$BRANCH" | git hash-object --stdin) || return 1
      METRICS_FILE="$dir/oneflow/metrics/$branch_id.json"
      ;;
    *)
      tel_log_degraded "oneflow.metricsMode inválido, use git, local ou sqlite"
      return 1
      ;;
  esac
  if [[ -L "$METRICS_FILE" || ( -e "$METRICS_FILE" && ! -f "$METRICS_FILE" ) ]]; then
    tel_log_degraded "destino de métricas inválido; verifique o arquivo da branch"
    return 1
  fi
}

tel_prepare_metrics() {
  # Conserve uma cópia exata para detectar edições concorrentes e desfazer
  # apenas a nossa escrita se o Git recusar o stage.
  PREV_METRICS_FILE="$WORK_DIR/previous.json"
  HAS_PREVIOUS=false
  if [[ -f "$METRICS_FILE" ]]; then
    HAS_PREVIOUS=true
    cp "$METRICS_FILE" "$PREV_METRICS_FILE" || return 1
  else
    printf 'null' > "$PREV_METRICS_FILE" || return 1
  fi
}

tel_can_publish() {
  [[ "$(tel_current_branch)" == "$BRANCH" && ! -L "$METRICS_FILE" ]] || return 1
  if [[ "$HAS_PREVIOUS" == true ]]; then
    cmp -s "$PREV_METRICS_FILE" "$METRICS_FILE" || return 1
  else
    [[ ! -e "$METRICS_FILE" ]] || return 1
  fi
  if [[ "$METRICS_MODE" == git && "$TEL_PRECOMMIT" == 1 ]]; then
    # Respeite alterações parciais, conflitos e exclusões intencionais.
    if [[ "$HAS_PREVIOUS" == true ]]; then
      git ls-files --error-unmatch -- "$METRICS_FILE" >/dev/null 2>&1 || return 1
    fi
    git diff --quiet -- "$METRICS_FILE" || return 1
    git diff --cached --quiet --diff-filter=DU -- "$METRICS_FILE" || return 1
  fi
}

tel_publish_metrics() {
  local candidate="$1" destination_dir
  destination_dir="${METRICS_FILE%/*}"
  mkdir -p "$destination_dir" || return 1
  # O diretório de trabalho pode estar em outro volume. Faça a troca
  # atômica somente depois de copiar todo o candidato para o destino.
  PUBLISH_TMP=$(mktemp "$destination_dir/.1flow-write.XXXXXX") || return 1
  cp "$candidate" "$PUBLISH_TMP" || return 1
  if ! tel_can_publish; then
    tel_log_degraded "branch ou arquivo alterado; confira git status antes de repetir a coleta"
    return 1
  fi
  mv -f "$PUBLISH_TMP" "$METRICS_FILE" || return 1
  PUBLISH_TMP=""
  if [[ "$METRICS_MODE" == git && "$TEL_PRECOMMIT" == 1 ]]; then
    if ! git add -- "$METRICS_FILE" 2>/dev/null; then
      tel_log_degraded "git add falhou; verifique o índice e as regras de ignore de .1flow/metrics"
      cmp -s "$candidate" "$METRICS_FILE" || return 1
      if [[ "$HAS_PREVIOUS" == true ]]; then
        PUBLISH_TMP=$(mktemp "$destination_dir/.1flow-restore.XXXXXX") || return 1
        cp "$PREV_METRICS_FILE" "$PUBLISH_TMP" && mv -f "$PUBLISH_TMP" "$METRICS_FILE" || return 1
        PUBLISH_TMP=""
      else
        rm -f "$METRICS_FILE"
      fi
      return 1
    fi
  fi
}
