import { JiraCommandError, type JiraIssueContext } from "./types";
import { containsHtmlMarkup, stripHtmlToText } from "./htmlToText";

interface RawJiraIssue {
  key?: unknown;
  fields?: {
    summary?: unknown;
    description?: unknown;
    status?: unknown;
    issuetype?: { name?: unknown } | null;
    updated?: unknown;
  } | null;
}

interface RawJiraDetails {
  issues?: RawJiraIssue[] | null;
  total?: unknown;
}

function toNullableString(value: unknown): string | null {
  return typeof value === "string" && value.trim().length > 0 ? value : null;
}

// summary/description do Jira podem vir renderizados em HTML (observado em ambiente real); os agentes
// consumidores esperam texto simples, entao removemos marcacao aqui, uma unica vez, no ponto de entrada.
function toPlainText(value: unknown): string | null {
  if (typeof value !== "string") {
    return null;
  }
  const trimmed = value.trim();
  if (trimmed.length === 0) {
    return null;
  }
  return containsHtmlMarkup(trimmed) ? stripHtmlToText(trimmed) : trimmed;
}

// Valida o payload do fiserv-core-jira e recusa qualquer resultado que nao seja exatamente a chave pedida.
export function normalizeJiraResponse(payload: unknown, requestedKey: string): JiraIssueContext {
  if (typeof payload !== "object" || payload === null) {
    throw new JiraCommandError("contract", "Resposta do fiserv-core-jira nao e um objeto JSON valido.");
  }

  const details = payload as RawJiraDetails;
  const issues = Array.isArray(details.issues) ? details.issues : [];

  if (issues.length === 0) {
    throw new JiraCommandError("not_found", `Issue nao encontrada: ${requestedKey}.`);
  }

  if (issues.length > 1) {
    throw new JiraCommandError(
      "contract",
      `Resposta ambigua: esperada 1 issue para ${requestedKey}, recebidas ${issues.length}.`
    );
  }

  const [rawIssue] = issues;
  const key = typeof rawIssue.key === "string" ? rawIssue.key.trim().toUpperCase() : "";

  if (key !== requestedKey) {
    throw new JiraCommandError(
      "contract",
      `Resposta divergente: solicitado ${requestedKey}, recebido ${key || "(vazio)"}.`
    );
  }

  const rawFields = rawIssue.fields ?? {};

  return {
    key,
    fields: {
      summary: toPlainText(rawFields.summary),
      description: toPlainText(rawFields.description),
      status: toNullableString(rawFields.status),
      issueType: toNullableString(rawFields.issuetype?.name),
      updated: toNullableString(rawFields.updated)
    }
  };
}
