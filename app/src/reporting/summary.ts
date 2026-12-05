import { renderKeyValuePanel, renderListPanel, type KeyValueEntry } from "../cli/helpPanels";
import type { CopyReport } from "../copy/copyEngine";

export interface SummaryInput {
  dryRun: boolean;
  targetRoot: string;
  selectedAssets: string[];
  totalFilesResolved: number;
  report: CopyReport;
}

export function buildSummary(input: SummaryInput): string {
  const metrics: KeyValueEntry[] = [
    { key: "Modo", value: input.dryRun ? "DRY-RUN" : "EXECUCAO" },
    { key: "Destino", value: input.targetRoot },
    { key: "Assets selecionados", value: String(input.selectedAssets.length) },
    { key: "Arquivos resolvidos", value: String(input.totalFilesResolved) },
    { key: "Copiados", value: String(input.report.copied.length) },
    { key: "Sobrescritos", value: String(input.report.overwritten.length) },
    { key: "Ignorados", value: String(input.report.skipped.length) },
    { key: "Conflitos", value: String(input.report.conflicts.length) }
  ];

  const copiedTitle = input.dryRun ? "Arquivos que seriam copiados" : "Arquivos copiados";
  const overwrittenTitle = input.dryRun ? "Arquivos que seriam sobrescritos" : "Arquivos sobrescritos";
  const skippedTitle = input.dryRun ? "Arquivos que seriam ignorados" : "Arquivos ignorados";

  const sections: string[] = [renderKeyValuePanel("Resumo", metrics)];

  if (input.report.copied.length > 0) {
    sections.push("", renderListPanel(copiedTitle, input.report.copied));
  }
  if (input.report.overwritten.length > 0) {
    sections.push("", renderListPanel(overwrittenTitle, input.report.overwritten));
  }
  if (input.report.skipped.length > 0) {
    sections.push("", renderListPanel(skippedTitle, input.report.skipped));
  }
  if (input.report.conflicts.length > 0) {
    sections.push("", renderListPanel("Conflitos detectados", input.report.conflicts));
  }

  return sections.join("\n");
}

