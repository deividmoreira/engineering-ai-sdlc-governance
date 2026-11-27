import { readFile, writeFile } from "node:fs/promises";
import path from "node:path";

// Bloco gerenciado no .gitattributes da RAIZ do repositorio consumidor (nao de
// .github/) — ver docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md. Forca
// eol=lf para os artefatos do framework (agentes, hooks, templates, metricas
// de telemetria e relatorio do DoD), sem tocar em nenhuma regra ja existente
// do usuario fora dos marcadores. NUNCA remove BOM por si so (isso e feito
// pelos writers e pelo normalizador de pre-commit) — e apenas politica de
// final de linha no index/checkout do Git.

export const GITATTRIBUTES_RELATIVE_PATH = ".gitattributes";

const BLOCK_START = "# >>> 1flow-sdlc (gerenciado pelo 1flow-sdlc — nao editar entre os marcadores) >>>";
const BLOCK_END = "# <<< 1flow-sdlc <<<";

const MANAGED_LINES: readonly string[] = [
  ".github/agents/** text=auto eol=lf",
  ".github/instructions/** text=auto eol=lf",
  ".github/skills/** text=auto eol=lf",
  ".github/prompts/** text=auto eol=lf",
  ".github/templates/** text=auto eol=lf",
  ".github/hooks/** text=auto eol=lf",
  ".github/hooks/**/*.sh text eol=lf",
  ".github/hooks/**/*.ps1 text eol=lf",
  ".1flow/** text=auto eol=lf",
  "docs/reports/dod/*.json text eol=lf"
];

function buildManagedBlock(): string {
  return [BLOCK_START, ...MANAGED_LINES, BLOCK_END].join("\n");
}

/**
 * Estado observado do bloco gerenciado em relacao ao conteudo canonico atual:
 *   - "missing": arquivo ausente, ou presente sem nenhum bloco gerenciado (marcadores ausentes/incompletos)
 *   - "outdated": bloco presente, mas com conteudo diferente do canonico (versao antiga do padrao)
 *   - "unchanged": bloco presente e identico ao canonico — nada a fazer
 *   - "error": nao foi possivel ler/escrever o arquivo (ex.: permissao negada)
 */
export type GitattributesBlockState = "missing" | "outdated" | "unchanged" | "error";

/** Resultado de uma aplicacao real (sem checkOnly): "created"/"updated" sao as transicoes efetivamente gravadas. */
export type GitattributesBlockStatus = GitattributesBlockState | "created" | "updated";

export interface EnsureGitattributesBlockOptions {
  /** true (--check): somente diagnostica o estado atual, nunca escreve. */
  checkOnly?: boolean;
}

export interface EnsureGitattributesBlockResult {
  status: GitattributesBlockStatus;
  path: string;
  detail?: string;
}

interface ParsedGitattributes {
  /** true se os dois marcadores foram encontrados, na ordem correta. */
  hasBlock: boolean;
  /** conteudo atual entre (e incluindo) os marcadores, para comparacao exata. */
  currentBlock: string;
  /** conteudo do arquivo antes do bloco (preservado verbatim). */
  before: string;
  /** conteudo do arquivo depois do bloco (preservado verbatim). */
  after: string;
}

function parseExisting(existing: string): ParsedGitattributes {
  const startIdx = existing.indexOf(BLOCK_START);
  const endIdx = existing.indexOf(BLOCK_END);

  if (startIdx === -1 || endIdx === -1 || endIdx < startIdx) {
    return { hasBlock: false, currentBlock: "", before: existing, after: "" };
  }

  const endMarkerEnd = endIdx + BLOCK_END.length;
  return {
    hasBlock: true,
    currentBlock: existing.slice(startIdx, endMarkerEnd),
    before: existing.slice(0, startIdx),
    after: existing.slice(endMarkerEnd)
  };
}

function appendBlock(existing: string, block: string): string {
  const needsSeparator = existing.length > 0 && !existing.endsWith("\n");
  const separator = existing.length === 0 ? "" : needsSeparator ? "\n\n" : existing.endsWith("\n\n") ? "" : "\n";
  return `${existing}${separator}${block}\n`;
}

function replaceBlock(parsed: ParsedGitattributes, block: string): string {
  return `${parsed.before}${block}${parsed.after}`;
}

/**
 * Garante (ou apenas diagnostica, com checkOnly) que o bloco gerenciado do
 * 1flow-sdlc esteja presente e atualizado no .gitattributes da raiz do
 * repositorio alvo. Idempotente: nunca duplica o bloco, nunca altera
 * conteudo do usuario fora dos marcadores. Sempre grava em UTF-8 sem BOM
 * (writeFile com encoding "utf8" nunca adiciona BOM no Node.js).
 */
export async function ensureGitattributesBlock(
  targetRoot: string,
  options: EnsureGitattributesBlockOptions = {}
): Promise<EnsureGitattributesBlockResult> {
  const filePath = path.join(targetRoot, GITATTRIBUTES_RELATIVE_PATH);
  const checkOnly = options.checkOnly ?? false;

  let existing = "";
  try {
    existing = await readFile(filePath, "utf8");
  } catch (error) {
    const nodeError = error as NodeJS.ErrnoException;
    if (nodeError.code !== "ENOENT") {
      return { status: "error", path: filePath, detail: nodeError.message };
    }
  }

  const parsed = parseExisting(existing);
  const canonicalBlock = buildManagedBlock();

  const state: GitattributesBlockState = !parsed.hasBlock
    ? "missing"
    : parsed.currentBlock === canonicalBlock
      ? "unchanged"
      : "outdated";

  if (checkOnly || state === "unchanged") {
    return { status: state, path: filePath };
  }

  const newContent = state === "missing" ? appendBlock(existing, canonicalBlock) : replaceBlock(parsed, canonicalBlock);

  try {
    await writeFile(filePath, newContent, "utf8");
  } catch (error) {
    const nodeError = error as NodeJS.ErrnoException;
    return { status: "error", path: filePath, detail: nodeError.message };
  }

  return { status: state === "missing" ? "created" : "updated", path: filePath };
}
