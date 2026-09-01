import path from "node:path";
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
export async function runDoctor(targetRoot: string): Promise<DoctorReport> {
  const githubRoot = path.join(targetRoot, ".github");
  const receipt = await readInstallReceipt(targetRoot);
  const assets = await scanGithubAssets(githubRoot);

  const ok =
    assets.agents.invalid.length === 0 &&
    assets.skills.invalid.length === 0 &&
    assets.skills.missingSkillMd.length === 0;

  return { targetRoot, receipt, assets, ok };
}

export function formatDoctorReport(report: DoctorReport): string {
  const lines: string[] = [`Diagnostico de: ${report.targetRoot}`, ""];

  if (report.receipt) {
    lines.push(
      `Instalado por onefiserv-ai-flow v${report.receipt.cliVersion} em ${report.receipt.installedAt}`
    );
    lines.push(`Presets: ${report.receipt.presets.join(", ") || "(nenhum)"}`);
  } else {
    lines.push("Nenhum recibo de instalacao encontrado (.github/.onefiserv-ai-flow-install.json ausente).");
  }
  lines.push("");

  lines.push(`Agents encontrados: ${report.assets.agents.total}`);
  for (const invalid of report.assets.agents.invalid) {
    lines.push(`  [INVALIDO] ${invalid.file} - campos ausentes: ${invalid.missingFields.join(", ")}`);
  }

  lines.push(`Skills encontradas: ${report.assets.skills.total}`);
  for (const missing of report.assets.skills.missingSkillMd) {
    lines.push(`  [INVALIDO] ${missing} - sem SKILL.md`);
  }
  for (const invalid of report.assets.skills.invalid) {
    lines.push(`  [INVALIDO] ${invalid.file} - campos ausentes: ${invalid.missingFields.join(", ")}`);
  }

  lines.push("");
  lines.push(report.ok ? "Status: OK" : "Status: PROBLEMAS ENCONTRADOS");

  return lines.join("\n");
}
