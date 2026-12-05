#!/bin/bash
# 1Flow — biblioteca de portabilidade compartilhada (ver ADR-0012 em docs/adr/
# e .github/hooks/usage-telemetry/adr/0012-suporte-windows-e-lib-compartilhada.md)
#
# Funções puras, sem dependência de IDE, usadas por TODOS os hooks do
# framework (guards, dod-gate, task-context, usage-telemetry, normalizador de
# JSON). Objetivo: um único lugar para as diferenças de SO (macOS/Linux vs.
# Windows/Git Bash/MSYS), nunca duplicadas por grupo de hook.
#
# Fail-open absoluto: nenhuma função aqui deve travar/abortar o hook que a
# invoca. Compatível com bash 3.2 (macOS) — sem arrays associativos, sem
# namerefs, sem funções aninhadas.
#
# IMPORTANTE: ao ser carregada (source), este arquivo NUNCA deve emitir nada
# em stdout — os hooks que a consomem gravam JSON em stdout, e qualquer byte
# extra contamina o contrato com o harness.
#
# Uso: source ".github/hooks/lib/platform.sh" (ou caminho relativo
# equivalente a partir do script chamador — ver cada hook para o padrão de
# resolução via BASH_SOURCE).

# Guarda de inclusão única (evita redefinir funções se mais de um script no
# mesmo processo fizer source, ex.: dispatcher + script delegado).
if [[ -n "${_ONEF_PLATFORM_SH_LOADED:-}" ]]; then
  return 0 2>/dev/null || exit 0
fi
_ONEF_PLATFORM_SH_LOADED=1

set -uo pipefail

# ---------------------------------------------------------------------------
# Detecção de SO
# ---------------------------------------------------------------------------

# onef_is_windows: verdadeiro em Git Bash/MSYS2/Cygwin (Windows).
onef_is_windows() {
  case "$(uname -s 2>/dev/null)" in
    MINGW*|MSYS*|CYGWIN*) return 0 ;;
    *) return 1 ;;
  esac
}

# ---------------------------------------------------------------------------
# jq portável — no Windows, jq.exe emite CRLF por padrão, contaminando
# comparações de string em $(...) e o conteúdo final de arquivos JSON. Define
# uma função `jq` que troca o binário real por uma variante sem CRLF, apenas
# quando onef_is_windows. Em macOS/Linux, nada muda (a função nem é definida).
# ---------------------------------------------------------------------------

_ONEF_JQ_BINARY_SUPPORTED=""

# onef_jq_binary_supported (uso interno): jq >= 1.6 aceita "-b/--binary" para
# desativar a tradução de EOL do CRT do Windows. Resultado cacheado.
onef_jq_binary_supported() {
  if [[ -z "$_ONEF_JQ_BINARY_SUPPORTED" ]]; then
    if printf '{}' | command jq -b '.' >/dev/null 2>&1; then
      _ONEF_JQ_BINARY_SUPPORTED="yes"
    else
      _ONEF_JQ_BINARY_SUPPORTED="no"
    fi
  fi
  [[ "$_ONEF_JQ_BINARY_SUPPORTED" == "yes" ]]
}

if onef_is_windows; then
  # jq (função): nunca remover — sombra o binário "jq" do PATH para toda a
  # cadeia de hooks assim que platform.sh for carregado.
  jq() {
    if onef_jq_binary_supported; then
      command jq -b "$@"
      return $?
    fi
    # Fallback sem suporte a -b: filtra CRLF explicitamente, preservando o
    # exit code real do jq via PIPESTATUS (sem depender de pipefail global).
    command jq "$@" | tr -d '\r'
    return "${PIPESTATUS[0]}"
  }
fi

# ---------------------------------------------------------------------------
# Resolver de Python — no Windows, "python3" costuma ser o stub da Microsoft
# Store (existe no PATH, mas falha ao executar) ou simplesmente não existe;
# o comum é "python" ou o launcher "py -3". Probe funcional (não apenas
# command -v) para rejeitar o stub. Resultado cacheado no processo.
# ---------------------------------------------------------------------------

_ONEF_PYTHON_RESOLVED=""
_ONEF_PYTHON_CHECKED=""

# onef_python: imprime o comando Python funcional (ex.: "python3" ou
# "py -3") em stdout e retorna 0; imprime vazio e retorna 1 se nenhum
# interpretador funcional for encontrado.
onef_python() {
  if [[ -n "$_ONEF_PYTHON_CHECKED" ]]; then
    [[ -n "$_ONEF_PYTHON_RESOLVED" ]] || return 1
    printf '%s' "$_ONEF_PYTHON_RESOLVED"
    return 0
  fi
  _ONEF_PYTHON_CHECKED=1

  local candidate
  for candidate in python3 python; do
    if command -v "$candidate" >/dev/null 2>&1; then
      if "$candidate" -c 'import sys' >/dev/null 2>&1; then
        _ONEF_PYTHON_RESOLVED="$candidate"
        printf '%s' "$candidate"
        return 0
      fi
    fi
  done

  # Launcher do Windows (py.exe), quando presente: "py -3".
  if command -v py >/dev/null 2>&1; then
    if py -3 -c 'import sys' >/dev/null 2>&1; then
      _ONEF_PYTHON_RESOLVED="py -3"
      printf '%s' "py -3"
      return 0
    fi
  fi

  _ONEF_PYTHON_RESOLVED=""
  printf ''
  return 1
}

# ---------------------------------------------------------------------------
# Conversão de caminhos (Git Bash expõe /c/Users/... internamente, mas
# ferramentas nativas do Windows — incluindo o próprio Explorer/VS Code —
# esperam "C:/Users/..."). Usa cygpath quando disponível; fora do Windows é
# identidade (cygpath normalmente não existe, então o fallback já é correto).
# ---------------------------------------------------------------------------

# onef_path_posix <caminho>: forma POSIX (/c/Users/...).
onef_path_posix() {
  local input="${1:-}"
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -u -- "$input" 2>/dev/null && return 0
  fi
  printf '%s' "$input"
}

# onef_path_mixed <caminho>: forma mista do Windows (C:/Users/...).
onef_path_mixed() {
  local input="${1:-}"
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -m -- "$input" 2>/dev/null && return 0
  fi
  printf '%s' "$input"
}

# onef_path_mixed_list <arquivo_entrada>: para cada linha não vazia do
# arquivo (CR removido, ordem preservada), imprime em stdout o par
# "<original><TAB><forma mista>". Usado quando o CHAMADOR precisa converter
# várias linhas (ex.: lista de transcripts) sem abrir um processo "cygpath"
# por item — custo que pode ser perceptível no pre-commit com 50+ sessões.
#
# Estratégia: UMA única chamada "cygpath -m -f <arquivo>" (conversão em
# lote); se o binário não existir, se a chamada falhar ou se a contagem de
# linhas da saída divergir da entrada (sinal de que o lote não é confiável
# neste ambiente), cai no fallback por item (onef_path_mixed em loop) — nunca
# perde uma linha em silêncio. Fora do Windows (cygpath ausente), é
# identidade em ambas as colunas, sem nenhum subprocesso extra por linha.
onef_path_mixed_list() {
  local input_file="${1:?onef_path_mixed_list requer arquivo de entrada}"
  [[ -f "$input_file" ]] || return 0

  local clean_file
  clean_file="$(mktemp 2>/dev/null)" || clean_file=""
  if [[ -z "$clean_file" ]]; then
    # Sem mktemp disponível: fallback direto, item a item, sem arquivo
    # intermediário.
    local line
    while IFS= read -r line || [[ -n "$line" ]]; do
      line="${line%$'\r'}"
      [[ -z "$line" ]] && continue
      printf '%s\t%s\n' "$line" "$(onef_path_mixed "$line")"
    done < "$input_file"
    return 0
  fi

  # Remove CR e linhas vazias, preservando a ordem original. awk (não
  # tr/sed) trata corretamente a última linha mesmo sem newline final.
  awk '{gsub(/\r$/, ""); if (length($0) > 0) print}' "$input_file" > "$clean_file" 2>/dev/null

  if ! command -v cygpath >/dev/null 2>&1; then
    local line
    while IFS= read -r line || [[ -n "$line" ]]; do
      printf '%s\t%s\n' "$line" "$line"
    done < "$clean_file"
    rm -f "$clean_file" 2>/dev/null
    return 0
  fi

  local mixed_file n_in n_out
  mixed_file="$(mktemp 2>/dev/null)" || { rm -f "$clean_file" 2>/dev/null; return 1; }
  if cygpath -m -f "$clean_file" > "$mixed_file" 2>/dev/null; then
    n_in=$(wc -l < "$clean_file" | tr -d ' ')
    n_out=$(wc -l < "$mixed_file" | tr -d ' ')
    if [[ -n "$n_in" && "$n_in" == "$n_out" ]]; then
      paste "$clean_file" "$mixed_file"
      rm -f "$clean_file" "$mixed_file" 2>/dev/null
      return 0
    fi
  fi

  # Fallback: contagem divergente ou cygpath falhou — converte por item,
  # nunca descarta uma linha em silêncio.
  rm -f "$mixed_file" 2>/dev/null
  local line
  while IFS= read -r line || [[ -n "$line" ]]; do
    printf '%s\t%s\n' "$line" "$(onef_path_mixed "$line")"
  done < "$clean_file"
  rm -f "$clean_file" 2>/dev/null
  return 0
}

# ---------------------------------------------------------------------------
# mtime portável — BSD (macOS) e GNU/MSYS aceitam "date -r <arquivo> <fmt>"
# para imprimir a data de modificação formatada (confirmado em uso já
# existente em dod-gate/session-start.sh e dod-gate/pre-commit.sh). Evita a
# sintaxe exclusiva do BSD "stat -f ... -t ...".
# ---------------------------------------------------------------------------

# onef_file_mtime_human <arquivo> [formato strftime com "+", default
# "+%Y-%m-%d %H:%M"]: imprime a data de modificação formatada, ou vazio se o
# arquivo não existir / o comando falhar.
onef_file_mtime_human() {
  local file="${1:?onef_file_mtime_human requer arquivo}"
  local fmt="${2:-+%Y-%m-%d %H:%M}"
  [[ -e "$file" ]] || { printf ''; return 1; }
  date -r "$file" "$fmt" 2>/dev/null
}

# onef_file_mtime_epoch <arquivo>: imprime a data de modificação em epoch
# SEGUNDOS (inteiro), ou vazio (retorno 1) se o arquivo não existir ou
# nenhuma estratégia funcionar. Cascata: "date -r <arquivo> +%s" (GNU
# coreutils, BusyBox e o "date" nativo do macOS aceitam; cobre também Git
# Bash/MSYS, que empacota o date do GNU coreutils — já em uso por
# onef_file_mtime_human acima) → "stat -c %Y" (GNU, caso "date -r" falhe por
# algum motivo) → "stat -f %m" (BSD/macOS) → vazio. Cada tentativa remove um
# "\r" residual (jq.exe/date.exe nativos do Windows podem traduzir stdout
# para CRLF mesmo dentro do Git Bash) antes de validar o resultado contra
# "^[0-9]+$". Usado por tel_scan_signature (usage-telemetry/lib/common.sh,
# Fase 4 do plano LBCO-1452) — qualquer falha aqui DEVE ser tratada pelo
# chamador como "miss" (força reprocessamento), nunca como erro fatal.
onef_file_mtime_epoch() {
  local file="${1:?onef_file_mtime_epoch requer arquivo}"
  [[ -e "$file" ]] || { printf ''; return 1; }

  local out
  out=$(date -r "$file" +%s 2>/dev/null)
  out="${out%$'\r'}"
  if [[ "$out" =~ ^[0-9]+$ ]]; then
    printf '%s' "$out"
    return 0
  fi

  out=$(stat -c %Y -- "$file" 2>/dev/null)
  out="${out%$'\r'}"
  if [[ "$out" =~ ^[0-9]+$ ]]; then
    printf '%s' "$out"
    return 0
  fi

  out=$(stat -f %m -- "$file" 2>/dev/null)
  out="${out%$'\r'}"
  if [[ "$out" =~ ^[0-9]+$ ]]; then
    printf '%s' "$out"
    return 0
  fi

  printf ''
  return 1
}

# ---------------------------------------------------------------------------
# Sanitização BOM/CRLF — ver docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md.
# Nunca usa `sed -i` (sintaxe de in-place diverge entre BSD e GNU sed).
# ---------------------------------------------------------------------------

# onef_sanitize_string <string>: remove um BOM UTF-8 inicial (se presente) e
# todo caractere CR (\r) de uma string já carregada em memória (ex.: saída de
# $(cat arquivo) ou $(jq ...)).
#
# A remoção de CR usa expansão de parâmetro do bash (sem subprocesso) apenas
# para strings pequenas — `${input//$'\r'/}` tem comportamento QUADRÁTICO
# observado empiricamente em bash para strings grandes (centenas de KB) com
# muitos caracteres estruturais de JSON (aspas/chaves/colchetes densos),
# mesmo sem nenhuma ocorrência de `\r` para substituir: uma sessão de chat
# grande (ex.: `fiserv-plan` com muitos subagentes, acumulando estado via
# `tel_atomic_write` em extract-usage.sh) já levou >15s só nesta etapa para
# ~360KB de conteúdo — ver
# adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md. Acima do
# limiar, usa `tr -d '\r'` (sempre O(n), mesma ferramenta já usada por
# onef_strip_bom_cr abaixo para o caminho baseado em arquivo) — paga o custo
# de um subprocesso extra apenas quando o tamanho justifica.
onef_sanitize_string() {
  local input="${1-}"
  input="${input#$'\xef\xbb\xbf'}"
  if [[ ${#input} -gt 50000 ]]; then
    input="$(printf '%s' "$input" | tr -d '\r')"
  else
    input="${input//$'\r'/}"
  fi
  printf '%s' "$input"
}

# onef_has_bom <arquivo>: 0 (verdadeiro) se os 3 primeiros bytes forem o BOM
# UTF-8 (EF BB BF).
onef_has_bom() {
  local file="${1:?onef_has_bom requer arquivo}"
  [[ -f "$file" ]] || return 1
  local head3
  head3="$(LC_ALL=C head -c 3 -- "$file" 2>/dev/null | od -An -tx1 2>/dev/null | tr -d ' \n')"
  [[ "$head3" == "efbbbf" ]]
}

# onef_has_crlf <arquivo>: 0 (verdadeiro) se o arquivo contiver ao menos um
# caractere CR (\r).
onef_has_crlf() {
  local file="${1:?onef_has_crlf requer arquivo}"
  [[ -f "$file" ]] || return 1
  LC_ALL=C grep -qc $'\r' -- "$file" 2>/dev/null
}

# onef_strip_bom_cr <arquivo>: remove BOM inicial e todo CR do arquivo em
# disco, via arquivo temporário no mesmo diretório + mv (atômico, portável
# entre BSD/GNU/MSYS). Retorna 0 mesmo se o arquivo já estiver limpo
# (idempotente); 1 apenas em falha de E/S.
onef_strip_bom_cr() {
  local file="${1:?onef_strip_bom_cr requer arquivo}"
  [[ -f "$file" ]] || return 1

  local tmp="${file}.tmp.$$"
  if onef_has_bom "$file"; then
    LC_ALL=C tail -c +4 -- "$file" 2>/dev/null | LC_ALL=C tr -d '\r' > "$tmp" 2>/dev/null
  else
    LC_ALL=C tr -d '\r' < "$file" > "$tmp" 2>/dev/null
  fi

  if [[ -s "$tmp" || ! -s "$file" ]]; then
    mv -f "$tmp" "$file" 2>/dev/null || { rm -f "$tmp" 2>/dev/null; return 1; }
    return 0
  fi
  rm -f "$tmp" 2>/dev/null
  return 1
}

# ---------------------------------------------------------------------------
# Shim gerenciado de ".git/hooks/pre-commit" — substitui o symlink, que no
# Windows (Git Bash/MSYS sem modo desenvolvedor) é silenciosamente convertido
# em uma CÓPIA por "ln -s", quebrando a verificação de instalação. O shim é
# um script POSIX simples que apenas delega ao dispatcher via `exec bash`.
# Usado pela Parte C (usage-telemetry/install.sh e dod-gate/install.sh).
# ---------------------------------------------------------------------------

ONEF_PRECOMMIT_SHIM_MARKER="# 1flow-sdlc managed pre-commit shim v1"

# onef_precommit_hook_path: caminho resolvido do hook pre-commit (funciona
# também em worktrees, ao contrário de ".git/hooks/pre-commit" literal).
onef_precommit_hook_path() {
  git rev-parse --git-path hooks/pre-commit 2>/dev/null
}

# onef_precommit_status <dispatcher_rel> [legacy_rel]: classifica o estado
# atual do hook de pre-commit. Valores possíveis: "shim" (já gerenciado por
# este mecanismo), "symlink-dispatcher" (symlink válido para o dispatcher,
# aceito em macOS/Linux), "symlink-legacy" (symlink para o alvo legado
# informado em legacy_rel), "symlink-unknown" (symlink para outro destino,
# hook de terceiro), "copy-managed" (cópia cujo conteúdo referencia o
# dispatcher — efeito de "ln -s" sem privilégio no Windows; legado migrável),
# "file-unknown" (arquivo customizado, hook de terceiro), "missing" (ausente)
# ou "unresolved" (não foi possível resolver o caminho via git).
onef_precommit_status() {
  local dispatcher_rel="${1:?onef_precommit_status requer o caminho do dispatcher}"
  local legacy_rel="${2:-}"
  local dst
  dst="$(onef_precommit_hook_path)"
  [[ -z "$dst" ]] && { printf 'unresolved'; return 1; }

  if [[ -f "$dst" ]] && LC_ALL=C grep -qF "$ONEF_PRECOMMIT_SHIM_MARKER" "$dst" 2>/dev/null; then
    printf 'shim'
    return 0
  fi

  if [[ -L "$dst" ]]; then
    local target
    target="$(readlink "$dst" 2>/dev/null || printf '')"
    case "$target" in
      *"$dispatcher_rel") printf 'symlink-dispatcher'; return 0 ;;
    esac
    if [[ -n "$legacy_rel" ]]; then
      case "$target" in
        *"$legacy_rel") printf 'symlink-legacy'; return 0 ;;
      esac
    fi
    printf 'symlink-unknown'
    return 0
  fi

  if [[ -f "$dst" ]]; then
    # "Cópia MSYS": no Windows, "ln -s" sem privilégio grava uma CÓPIA
    # BINÁRIA do arquivo-alvo em vez de um symlink — o conteúdo é idêntico ao
    # do dispatcher real (sem nenhuma referência textual ao próprio nome de
    # arquivo). Comparação por conteúdo (cmp) é a detecção primária; a busca
    # textual por "pre-commit-dispatcher.sh" fica como heurística secundária
    # para hooks escritos à mão que apenas mencionam/delegam para o
    # dispatcher pelo nome (sem serem uma cópia byte a byte dele).
    if [[ -f "$dispatcher_rel" ]] && cmp -s "$dst" "$dispatcher_rel" 2>/dev/null; then
      printf 'copy-managed'
      return 0
    fi
    if LC_ALL=C grep -qF "pre-commit-dispatcher.sh" "$dst" 2>/dev/null; then
      printf 'copy-managed'
      return 0
    fi
    printf 'file-unknown'
    return 0
  fi

  printf 'missing'
  return 0
}

# onef_install_precommit_shim <repo_root>: grava o shim gerenciado em
# ".git/hooks/pre-commit" (ou equivalente de worktree), sempre em LF e sem
# BOM. Idempotente — sobrescrever um shim já gerenciado é seguro.
onef_install_precommit_shim() {
  local repo_root="${1:?onef_install_precommit_shim requer repo_root}"
  local dst
  dst="$(onef_precommit_hook_path)"
  [[ -z "$dst" ]] && return 1

  mkdir -p "$(dirname "$dst")" 2>/dev/null || return 1

  local tmp="${dst}.tmp.$$"
  {
    printf '#!/bin/sh\n'
    printf '%s\n' "$ONEF_PRECOMMIT_SHIM_MARKER"
    printf '# Gerado por .github/hooks/lib/platform.sh — nao editar manualmente.\n'
    printf 'exec bash "%s/.github/hooks/pre-commit-dispatcher.sh" "$@"\n' "$repo_root"
  } > "$tmp" 2>/dev/null || { rm -f "$tmp" 2>/dev/null; return 1; }

  chmod +x "$tmp" 2>/dev/null || true
  mv -f "$tmp" "$dst" 2>/dev/null || { rm -f "$tmp" 2>/dev/null; return 1; }
  chmod +x "$dst" 2>/dev/null || true
  return 0
}
