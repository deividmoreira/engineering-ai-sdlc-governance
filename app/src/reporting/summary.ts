import type { CopyReport } from "../copy/copyEngine";

export interface SummaryInput {
  dryRun: boolean;
  targetRoot: string;
  selectedAssets: string[];
  totalFilesResolved: number;
  report: CopyReport;
}

function section(title: string, items: string[]): string[] {
  if (items.length === 0) {
    return [`${title}: 0`];
  }

  return [
    `${title}: ${items.length}`,
    ...items.map((item) => `  - ${item}`)
  ];
}

export function buildSummary(input: SummaryInput): string {
  const lines: string[] = [];
  lines.push(input.dryRun ? "Modo: DRY-RUN" : "Modo: EXECUCAO");
  lines.push(`Destino: ${input.targetRoot}`);
  lines.push(`Assets selecionados: ${input.selectedAssets.length}`);
  lines.push(`Arquivos resolvidos para copia: ${input.totalFilesResolved}`);
  lines.push("");

  lines.push(...section("Arquivos copiados", input.report.copied));
  lines.push("");
  lines.push(...section("Arquivos sobrescritos", input.report.overwritten));
  lines.push("");
  lines.push(...section("Arquivos ignorados", input.report.skipped));
  lines.push("");
  lines.push(...section("Conflitos detectados", input.report.conflicts));

  return lines.join("\n");
}
