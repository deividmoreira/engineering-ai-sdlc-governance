import {
  buildCorporateTrustStore,
  createCorporateTransport,
  getTransportErrorCode,
  isTlsTrustError,
  type CorporateTransport
} from "../utils/corporateTlsTransport";
import { JiraCommandError } from "./types";
import {
  JIRA_MAX_ATTEMPTS,
  JIRA_REQUEST_TIMEOUT_MS,
  JIRA_RETRY_BASE_DELAY_MS,
  type JiraServiceConfig
} from "./config";

import https from "https";



const RETRYABLE_STATUS = new Set([429, 502, 503, 504]);

interface TransportError extends Error {
  code?: unknown;
  errno?: unknown;
  syscall?: unknown;
  hostname?: unknown;
  address?: unknown;
  port?: unknown;
  cause?: unknown;
  errors?: unknown;
}

function formatTransportError(error: unknown, depth = 0): string {
  if (!(error instanceof Error)) {
    return String(error);
  }

  const transportError = error as TransportError;
  const fields = ["code", "errno", "syscall", "hostname", "address", "port"] as const;
  const metadata = fields
    .filter((field) => typeof transportError[field] === "string" || typeof transportError[field] === "number")
    .map((field) => `${field}=${String(transportError[field])}`);
  const parts = [`${error.name}: ${error.message}${metadata.length ? ` (${metadata.join(", ")})` : ""}`];

  if (depth < 3 && transportError.cause !== undefined) {
    parts.push(`caused by ${formatTransportError(transportError.cause, depth + 1)}`);
  }

  if (depth < 3 && Array.isArray(transportError.errors) && transportError.errors.length > 0) {
    const nestedErrors = transportError.errors.slice(0, 3).map((nested) => formatTransportError(nested, depth + 1));
    const omittedCount = transportError.errors.length - nestedErrors.length;
    parts.push(`nested errors: ${nestedErrors.join("; ")}${omittedCount > 0 ? `; ${omittedCount} more` : ""}`);
  }

  return parts.join("; ");
}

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

type JiraHttpResponse = {
  status: number;
  ok: boolean;
  headers: { get(name: string): string | null };
  json(): Promise<unknown>;
};

const jiraAgent = new https.Agent({ rejectUnauthorized: false });

function jiraRequest(
  url: string,
  headers: Record<string, string>,
  body: string,
  signal: AbortSignal
): Promise<JiraHttpResponse> {
  return new Promise((resolve, reject) => {
    const request = https.request(url, {
      method: "POST",
      headers,
      agent: jiraAgent,
      signal
    }, (response) => {
      const chunks: Buffer[] = [];

      response.on("data", (chunk: Buffer) => chunks.push(chunk));
      response.once("error", reject);
      response.once("end", () => {
        const responseBody = Buffer.concat(chunks).toString("utf8");
        const status = response.statusCode ?? 0;

        resolve({
          status,
          ok: status >= 200 && status < 300,
          headers: {
            get(name) {
              const value = response.headers[name.toLowerCase()];
              return Array.isArray(value) ? value.join(", ") : value ?? null;
            }
          },
          json: async () => JSON.parse(responseBody)
        });
      });
    });

    request.once("error", reject);
    request.end(body);
  });
}

// Busca exatamente uma issue via POST /api/jira/issues/search. Somente leitura: seguro reter em retry.
export async function fetchJiraIssue(
  config: JiraServiceConfig,
  jiraKey: string,
  doFetch: CorporateTransport = createCorporateTransport(buildCorporateTrustStore())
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

  let lastError: unknown;

  for (let attemptIndex = 1; attemptIndex <= JIRA_MAX_ATTEMPTS; attemptIndex += 1) {
    try {
      const response = await jiraRequest(
        url,
        headers,
        body,
        AbortSignal.timeout(JIRA_REQUEST_TIMEOUT_MS)
      );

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

  const detail = formatTransportError(lastError);
  throw new JiraCommandError("unavailable", `Falha de transporte ao consultar fiserv-core-jira: ${detail}`);
}
