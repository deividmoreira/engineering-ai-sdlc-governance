import type { JiraIssueEnvelope } from "./types";

export interface DriftResult {
  changed: boolean;
  changedFields: string[];
}

// Compara o hash/conteudo de uma baseline aprovada anteriormente contra um envelope recem-obtido.
// Uso pretendido: agentes SDLC decidem se apresentam a divergencia para realinhamento, nunca ampliam
// escopo automaticamente com base no resultado.
export function detectJiraDrift(baseline: JiraIssueEnvelope, current: JiraIssueEnvelope): DriftResult {
  if (baseline.contentHash === current.contentHash) {
    return { changed: false, changedFields: [] };
  }

  const changedFields: string[] = [];
  const fieldNames = ["summary", "description", "status", "issueType", "updated"] as const;

  for (const field of fieldNames) {
    if (baseline.issue.fields[field] !== current.issue.fields[field]) {
      changedFields.push(field);
    }
  }

  return { changed: true, changedFields };
}
