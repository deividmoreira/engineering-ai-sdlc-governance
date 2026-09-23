import { JiraCommandError } from "./types";

// Chave publica Jira: projeto (letra + letras/digitos) + traco + numero. Rejeita ID numerico interno.
const JIRA_KEY_PATTERN = /^[A-Z][A-Z0-9]+-[0-9]+$/;

export function normalizeJiraKey(rawKey: string | undefined): string {
  const trimmed = (rawKey ?? "").trim();

  if (trimmed.length === 0) {
    throw new JiraCommandError("validation", "jira issue requer <jira-id>, por exemplo PROJ-123.");
  }

  const normalized = trimmed.toUpperCase();

  if (!JIRA_KEY_PATTERN.test(normalized)) {
    throw new JiraCommandError(
      "validation",
      `Chave Jira invalida: ${trimmed}. Use o formato PROJETO-NUMERO (chave publica, nao ID numerico interno).`
    );
  }

  return normalized;
}
