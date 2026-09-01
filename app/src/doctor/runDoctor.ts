import path from "node:path";
import { renderKeyValuePanel, renderStatusPanel, type KeyValueEntry, type StatusRow } from "../cli/helpPanels";
import type { StepTracker } from "../cli/stepTracker";
import { readInstallReceipt, type InstallReceipt } from "../receipt/installReceipt";
import { scanGithubAssets, type GithubAssetsScanReport } from "../validation/scanGithubAssets";

export interface DoctorReport {
  targetRoot: string;
  receipt: InstallReceipt | null;
  assets: GithubAssetsScanReport;
  ok: boolean;
}

// Diagnostica os assets .github ja instalados num repositorio alvo: le o recibo de
// instalacao (se existir) e valida a estrutura minima de agents/skills encontrados.
// scanGithubAssets e fail-open (retorna zeros quando .github nao existe), entao nunca lanca.
// 'tracker' e opcional: quando fornecido, reporta o progresso das duas etapas de I/O.
export async function runDoctor(targetRoot: string, tracker?: StepTracker): Promise<DoctorReport> {
  const githubRoot = path.join(targetRoot, ".github");

  tracker?.add("receipt", "Ler recibo de instalacao");
  tracker?.start("receipt");
  const receipt = await readInstallReceipt(targetRoot);
  tracker?.complete("receipt", receipt ? `v${receipt.cliVersion}` : "ausente");

  tracker?.add("assets", "Escanear assets .github");
  tracker?.start("assets");
  const assets = await scanGithubAssets(githubRoot);

  const ok =
    assets.agents.invalid.length === 0 &&
    assets.skills.invalid.length === 0 &&
    assets.skills.missingSkillMd.length === 0;

  tracker?.[ok ? "complete" : "error"]("assets", `${assets.agents.total} agents, ${assets.skills.total} skills`);

  return { targetRoot, receipt, assets, ok };
}

export function formatDoctorReport(report: DoctorReport): string {
  const summaryEntries: KeyValueEntry[] = [{ key: "Alvo", value: report.targetRoot }];

  if (report.receipt) {
    summaryEntries.push(
      {
        key: "Instalado por",
        value: `1flow-sdlc v${report.receipt.cliVersion} em ${report.receipt.installedAt}`
      },
      { key: "Presets", value: report.receipt.presets.join(", ") || "(nenhum)" }
    );
  } else {
    summaryEntries.push({
      key: "Recibo",
      value: "Nenhum recibo de instalacao encontrado (.github/.onefiserv-ai-flow-install.json ausente)."
    });
  }

  const assetRows: StatusRow[] = [
    {
      label: "Agents",
      detail: `${report.assets.agents.total} encontrados`,
      status: report.assets.agents.invalid.length === 0 ? "ok" : "fail"
    }
  ];
  for (const invalid of report.assets.agents.invalid) {
    assetRows.push({
      label: invalid.file,
      detail: `campos ausentes: ${invalid.missingFields.join(", ")}`,
      status: "fail"
    });
  }

  assetRows.push({
    label: "Skills",
    detail: `${report.assets.skills.total} encontradas`,
    status:
      report.assets.skills.invalid.length === 0 && report.assets.skills.missingSkillMd.length === 0
        ? "ok"
        : "fail"
  });
  for (const missing of report.assets.skills.missingSkillMd) {
    assetRows.push({ label: missing, detail: "sem SKILL.md", status: "fail" });
  }
  for (const invalid of report.assets.skills.invalid) {
    assetRows.push({
      label: invalid.file,
      detail: `campos ausentes: ${invalid.missingFields.join(", ")}`,
      status: "fail"
    });
  }

  return [
    renderKeyValuePanel("Diagnostico", summaryEntries),
    "",
    renderStatusPanel("Assets", assetRows),
    "",
    report.ok ? "Status: OK" : "Status: PROBLEMAS ENCONTRADOS"
  ].join("\n");
}

