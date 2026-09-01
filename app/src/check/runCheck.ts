import { access, constants } from "node:fs/promises";
import path from "node:path";

export interface CheckItem {
  name: string;
  ok: boolean;
  detail: string;
}

export interface CheckReport {
  items: CheckItem[];
  ok: boolean;
}

const MIN_NODE_MAJOR = 18;

function checkNodeVersion(): CheckItem {
  const major = Number(process.versions.node.split(".")[0]);
  const ok = Number.isFinite(major) && major >= MIN_NODE_MAJOR;
  return {
    name: "Node.js >= 18",
    ok,
    detail: `Versao detectada: ${process.version}`
  };
}

async function findClosestExistingDir(dir: string): Promise<string> {
  let current = dir;
  while (true) {
    const exists = await access(current, constants.F_OK).then(() => true).catch(() => false);
    if (exists) {
      return current;
    }
    const parent = path.dirname(current);
    if (parent === current) {
      return current;
    }
    current = parent;
  }
}

async function checkTargetWritable(targetRoot: string): Promise<CheckItem> {
  const existingDir = await findClosestExistingDir(targetRoot);
  try {
    await access(existingDir, constants.W_OK);
    return { name: "Pasta alvo gravavel", ok: true, detail: `${targetRoot} (verificado via ${existingDir})` };
  } catch {
    return { name: "Pasta alvo gravavel", ok: false, detail: `Sem permissao de escrita em ${existingDir}` };
  }
}

async function checkManifestReadable(manifestPath: string): Promise<CheckItem> {
  try {
    await access(manifestPath, constants.R_OK);
    return { name: "Manifesto legivel", ok: true, detail: manifestPath };
  } catch {
    return { name: "Manifesto legivel", ok: false, detail: `Nao encontrado ou sem permissao: ${manifestPath}` };
  }
}

// Valida pre-requisitos de ambiente antes de rodar 'init'/'update' (padrao 'specify check' do spec-kit).
export async function runCheck(targetRoot: string, manifestPath: string): Promise<CheckReport> {
  const items = [
    checkNodeVersion(),
    await checkTargetWritable(targetRoot),
    await checkManifestReadable(manifestPath)
  ];

  return { items, ok: items.every((item) => item.ok) };
}

export function formatCheckReport(report: CheckReport): string {
  const lines = report.items.map((item) => `${item.ok ? "[OK]" : "[FALHA]"} ${item.name} - ${item.detail}`);
  lines.push("");
  lines.push(report.ok ? "Status: OK" : "Status: FALHAS ENCONTRADAS");
  return lines.join("\n");
}
