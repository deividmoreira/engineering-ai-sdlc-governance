import { readdir, readFile, writeFile } from "node:fs/promises";
import path from "node:path";

// Detecta e corrige BOM UTF-8 e CRLF nos artefatos do framework instalados em
// um repositorio consumidor — ver docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md.
// Escopo deliberadamente restrito (nunca varre o repositorio inteiro):
//   - .1flow/metrics/*.json        (telemetria de uso de IA)
//   - docs/reports/dod/*.json      (relatorio do agente fiserv-dod)
//   - .github/hooks/**/*.sh        (scripts de hook — CRLF quebra o shebang)
//   - .github/hooks/**/*.ps1       (wrapper Windows dos agent hooks)

export interface EncodingIssue {
  /** caminho relativo ao targetRoot, sempre com "/" (mesmo no Windows). */
  relativePath: string;
  absolutePath: string;
  hasBom: boolean;
  hasCrlf: boolean;
}

async function listFilesFlat(dir: string, extension: string): Promise<string[]> {
  const entries = await readdir(dir, { withFileTypes: true }).catch(() => []);
  return entries
    .filter((entry) => entry.isFile() && entry.name.endsWith(extension))
    .map((entry) => path.join(dir, entry.name));
}

async function listFilesRecursive(dir: string, extensions: readonly string[]): Promise<string[]> {
  const found: string[] = [];

  async function walk(current: string): Promise<void> {
    const entries = await readdir(current, { withFileTypes: true }).catch(() => []);
    for (const entry of entries) {
      const absolutePath = path.join(current, entry.name);
      if (entry.isDirectory()) {
        await walk(absolutePath);
        continue;
      }
      if (entry.isFile() && extensions.some((ext) => entry.name.endsWith(ext))) {
        found.push(absolutePath);
      }
    }
  }

  await walk(dir);
  return found;
}

function detect(buffer: Buffer): { hasBom: boolean; hasCrlf: boolean } {
  const hasBom = buffer.length >= 3 && buffer[0] === 0xef && buffer[1] === 0xbb && buffer[2] === 0xbf;
  const hasCrlf = buffer.includes(0x0d);
  return { hasBom, hasCrlf };
}

/** Varre os paths de escopo e retorna apenas os arquivos com BOM e/ou CRLF. */
export async function scanEncodingIssues(targetRoot: string): Promise<EncodingIssue[]> {
  const jsonCandidates = [
    ...(await listFilesFlat(path.join(targetRoot, ".1flow", "metrics"), ".json")),
    ...(await listFilesFlat(path.join(targetRoot, "docs", "reports", "dod"), ".json"))
  ];
  const scriptCandidates = await listFilesRecursive(path.join(targetRoot, ".github", "hooks"), [".sh", ".ps1"]);

  const issues: EncodingIssue[] = [];
  for (const absolutePath of [...jsonCandidates, ...scriptCandidates]) {
    const buffer = await readFile(absolutePath).catch(() => null);
    if (!buffer) {
      continue;
    }
    const { hasBom, hasCrlf } = detect(buffer);
    if (!hasBom && !hasCrlf) {
      continue;
    }
    issues.push({
      relativePath: path.relative(targetRoot, absolutePath).split(path.sep).join("/"),
      absolutePath,
      hasBom,
      hasCrlf
    });
  }

  return issues;
}

/** Remove BOM inicial e todo byte CR (0x0D) de um arquivo, preservando o restante dos bytes. */
async function sanitizeFile(absolutePath: string): Promise<boolean> {
  const buffer = await readFile(absolutePath).catch(() => null);
  if (!buffer) {
    return false;
  }

  const hasBom = buffer.length >= 3 && buffer[0] === 0xef && buffer[1] === 0xbb && buffer[2] === 0xbf;
  const withoutBom = hasBom ? buffer.subarray(3) : buffer;

  const bytes: number[] = [];
  for (const byte of withoutBom) {
    if (byte !== 0x0d) {
      bytes.push(byte);
    }
  }
  const sanitized = Buffer.from(bytes);

  try {
    await writeFile(absolutePath, sanitized);
    return true;
  } catch {
    return false;
  }
}

/** Corrige (remove BOM/CR de) cada issue encontrada. Retorna quantos arquivos foram corrigidos com sucesso. */
export async function fixEncodingIssues(issues: readonly EncodingIssue[]): Promise<number> {
  let fixedCount = 0;
  for (const issue of issues) {
    const fixed = await sanitizeFile(issue.absolutePath);
    if (fixed) {
      fixedCount += 1;
    }
  }
  return fixedCount;
}
