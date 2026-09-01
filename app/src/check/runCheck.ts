import { access, constants } from "node:fs/promises";
import path from "node:path";
import { renderStatusPanel, type StatusRow } from "../cli/helpPanels";
import type { StepTracker } from "../cli/stepTracker";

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
// 'tracker' e opcional: quando fornecido, reporta o progresso de cada verificacao.
export async function runCheck(targetRoot: string, manifestPath: string, tracker?: StepTracker): Promise<CheckReport> {
  tracker?.add("node", "Node.js >= 18");
  tracker?.start("node");
  const nodeItem = checkNodeVersion();
  tracker?.[nodeItem.ok ? "complete" : "error"]("node", nodeItem.detail);

  tracker?.add("target", "Pasta alvo gravavel");
  tracker?.start("target");
  const targetItem = await checkTargetWritable(targetRoot);
  tracker?.[targetItem.ok ? "complete" : "error"]("target", targetItem.detail);

  tracker?.add("manifest", "Manifesto legivel");
  tracker?.start("manifest");
  const manifestItem = await checkManifestReadable(manifestPath);
  tracker?.[manifestItem.ok ? "complete" : "error"]("manifest", manifestItem.detail);

  const items = [nodeItem, targetItem, manifestItem];

  return { items, ok: items.every((item) => item.ok) };
}

export function formatCheckReport(report: CheckReport): string {
  const rows: StatusRow[] = report.items.map((item) => ({
    label: item.name,
    detail: item.detail,
    status: item.ok ? "ok" : "fail"
  }));

  return [
    renderStatusPanel("Pre-requisitos", rows),
    "",
    report.ok ? "Status: OK" : "Status: FALHAS ENCONTRADAS"
  ].join("\n");
}
