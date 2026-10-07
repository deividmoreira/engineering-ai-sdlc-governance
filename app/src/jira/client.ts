import { JiraCommandError } from "./types";
import {
  JIRA_MAX_ATTEMPTS,
  JIRA_REQUEST_TIMEOUT_MS,
  JIRA_RETRY_BASE_DELAY_MS,
  type JiraServiceConfig
} from "./config";

const RETRYABLE_STATUS = new Set([429, 502, 503, 504]);

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function parseRetryAfterMs(headerValue: string | null): number | null {
  if (!headerValue) {
    return null;
  }
  const seconds = Number(headerValue);
  return Number.isFinite(seconds) && seconds >= 0 ? seconds * 1000 : null;
}

// Busca exatamente uma issue via POST /api/jira/issues/search. Somente leitura: seguro reter em retry.
export async function fetchJiraIssue(
  config: JiraServiceConfig,
  jiraKey: string,
  attempt = (globalThis as { fetch?: typeof fetch }).fetch
): Promise<unknown> {
  const url = `${config.baseUrl}/api/jira/issues/search`;
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (config.authToken) {
    headers.Authorization = `Bearer ${config.authToken}`;
  }

  const body = JSON.stringify({
    jiraKeys: [jiraKey],
    fields: ["summary", "description", "updated", "issuetype", "status"]
  });

  const doFetch = attempt ?? fetch;
  let lastError: unknown;

  for (let attemptIndex = 1; attemptIndex <= JIRA_MAX_ATTEMPTS; attemptIndex += 1) {
    try {
      const response = await doFetch(url, {
        method: "POST",
        headers,
        body,
        signal: AbortSignal.timeout(JIRA_REQUEST_TIMEOUT_MS)
      });

      if (response.status === 401 || response.status === 403) {
        throw new JiraCommandError("auth", "fiserv-core-jira recusou a credencial (401/403).");
      }

      if (response.status === 404) {
        throw new JiraCommandError("not_found", "fiserv-core-jira retornou 404 para a issue solicitada.");
      }

      // Observado em ambiente real: o Jira upstream rejeita com 400 quando a JQL nao resolve a chave
      // informada (issue inexistente), em vez de devolver array vazio. Tratamos como not_found, nunca
      // como falha transiente de servico.
      if (response.status === 400) {
        throw new JiraCommandError(
          "not_found",
          "fiserv-core-jira retornou 400: Jira nao reconhece a chave informada (issue inexistente)."
        );
      }

      if (!response.ok) {
        if (RETRYABLE_STATUS.has(response.status) && attemptIndex < JIRA_MAX_ATTEMPTS) {
          const retryAfterMs = parseRetryAfterMs(response.headers.get("Retry-After"));
          await sleep(retryAfterMs ?? JIRA_RETRY_BASE_DELAY_MS * attemptIndex);
          continue;
        }
        throw new JiraCommandError("unavailable", `fiserv-core-jira retornou status ${response.status}.`);
      }

      return await response.json();
    } catch (error) {
      if (error instanceof JiraCommandError) {
        throw error;
      }

      lastError = error;
      if (attemptIndex < JIRA_MAX_ATTEMPTS) {
        await sleep(JIRA_RETRY_BASE_DELAY_MS * attemptIndex);
        continue;
      }
    }
  }

  const detail = lastError instanceof Error ? lastError.message : String(lastError);
  throw new JiraCommandError("unavailable", `Falha de transporte ao consultar fiserv-core-jira: ${detail}`);
}
