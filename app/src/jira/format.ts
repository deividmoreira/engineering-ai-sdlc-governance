import type { JiraIssueEnvelope } from "./types";

function formatAge(ageSeconds: number): string {
  if (ageSeconds < 60) {
    return `${ageSeconds}s`;
  }
  const minutes = Math.round(ageSeconds / 60);
  if (minutes < 60) {
    return `${minutes}min`;
  }
  return `${Math.round(minutes / 60)}h`;
}

export function formatJiraIssueText(envelope: JiraIssueEnvelope): string {
  const { issue } = envelope;
  const originLabel = envelope.source === "live" ? "fiserv-core-jira (consulta ao vivo)" : "cache local";
  const revalidationLabel = envelope.revalidated ? "revalidado nesta execucao" : "nao revalidado nesta execucao";

  const lines = [
    `Issue: ${issue.key}`,
    `Tipo: ${issue.fields.issueType ?? "(nao informado)"}`,
    `Status: ${issue.fields.status ?? "(nao informado)"}`,
    `Atualizado em: ${issue.fields.updated ?? "(nao informado)"}`,
    `Resumo: ${issue.fields.summary ?? "(sem resumo)"}`,
    "",
    "Descricao:",
    issue.fields.description ?? "(sem descricao)",
    "",
    `Origem: ${originLabel}`,
    `Obtido em: ${envelope.fetchedAt}${envelope.freshness === "stale" ? " (desatualizado)" : ""}`,
    `Idade: ${formatAge(envelope.ageSeconds)} (${revalidationLabel})`
  ];

  if (envelope.warnings.length > 0) {
    lines.push("", "Avisos:", ...envelope.warnings.map((warning) => `- ${warning}`));
  }

  return lines.join("\n");
}

export function formatJiraIssueJson(envelope: JiraIssueEnvelope): string {
  return JSON.stringify(envelope, null, 2);
}
