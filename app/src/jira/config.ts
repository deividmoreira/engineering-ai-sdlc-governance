import { JiraCommandError } from "./types";

export const JIRA_BASE_URL_ENV_VAR = "ONEFISERV_AI_FLOW_JIRA_BASE_URL";
export const JIRA_TOKEN_ENV_VAR = "ONEFISERV_AI_FLOW_JIRA_TOKEN";

export const JIRA_REQUEST_TIMEOUT_MS = 10_000;
export const JIRA_MAX_ATTEMPTS = 2;
export const JIRA_RETRY_BASE_DELAY_MS = 300;
export const JIRA_CACHE_TTL_MS = 15 * 60 * 1000;
export const JIRA_CACHE_MAX_STALE_AGE_MS = 24 * 60 * 60 * 1000;
export const JIRA_CACHE_MAX_ENTRIES = 200;
export const JIRA_BREAKER_FAILURE_THRESHOLD = 3;
export const JIRA_BREAKER_COOLDOWN_MS = 60 * 1000;

export interface JiraServiceConfig {
  baseUrl: string;
  authToken: string | null;
}

function isLoopbackHost(hostname: string): boolean {
  return hostname === "localhost" || hostname === "127.0.0.1" || hostname === "::1";
}

export function resolveJiraServiceConfig(env: NodeJS.ProcessEnv = process.env): JiraServiceConfig {
  const rawBaseUrl = env[JIRA_BASE_URL_ENV_VAR]?.trim();

  if (!rawBaseUrl) {
    throw new JiraCommandError(
      "config",
      `Variavel de ambiente ${JIRA_BASE_URL_ENV_VAR} nao configurada. Defina a URL base do fiserv-core-jira.`
    );
  }

  let parsed: URL;
  try {
    parsed = new URL(rawBaseUrl);
  } catch {
    throw new JiraCommandError("config", `${JIRA_BASE_URL_ENV_VAR} nao e uma URL valida: ${rawBaseUrl}`);
  }

  const isHttps = parsed.protocol === "https:";
  const isHttpLoopback = parsed.protocol === "http:" && isLoopbackHost(parsed.hostname);

  if (!isHttps && !isHttpLoopback) {
    throw new JiraCommandError(
      "config",
      `${JIRA_BASE_URL_ENV_VAR} deve usar HTTPS (HTTP so e aceito para localhost em desenvolvimento/teste).`
    );
  }

  const authToken = env[JIRA_TOKEN_ENV_VAR]?.trim();

  return {
    baseUrl: rawBaseUrl.endsWith("/") ? rawBaseUrl.slice(0, -1) : rawBaseUrl,
    authToken: authToken && authToken.length > 0 ? authToken : null
  };
}
