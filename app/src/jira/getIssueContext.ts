import { isCircuitOpen, recordFailure, recordSuccess } from "./circuitBreaker";
import {
  cacheAgeMs,
  computeContentHash,
  isCacheStale,
  pruneJiraCache,
  readJiraCache,
  writeJiraCache,
  type JiraCacheEntry
} from "./cache";
import { JIRA_BASE_URL_ENV_VAR, JIRA_CACHE_MAX_STALE_AGE_MS, JIRA_CACHE_TTL_MS, resolveJiraServiceConfig } from "./config";
import { fetchJiraIssue } from "./client";
import { resolveGitIdentity } from "./gitIdentity";
import { normalizeJiraKey } from "./keyValidation";
import { normalizeJiraResponse } from "./normalize";
import { JiraCommandError, type JiraIssueEnvelope } from "./types";

export interface GetJiraIssueContextOptions {
  env?: NodeJS.ProcessEnv;
  cwd?: string;
  /** Ignora cache fresco e forca consulta de rede (uso tipico: inicio de etapa do fluxo SDLC). */
  refresh?: boolean;
  /** Idade maxima aceitavel (ms) de um cache fresco antes de exigir rede; sobrescreve o TTL padrao. */
  maxAgeMs?: number;
  /** Ponto no tempo usado para calculo de idade/TTL — parametro de teste, default Date.now(). */
  now?: number;
}

const NON_RETRIABLE_CODES = new Set(["auth", "not_found", "validation", "contract"]);

function buildCacheEnvelope(
  requestedKey: string,
  cached: JiraCacheEntry,
  now: number,
  freshness: JiraIssueEnvelope["freshness"],
  revalidated: boolean,
  warnings: string[]
): JiraIssueEnvelope {
  return {
    source: "cache",
    requestedKey,
    issue: cached.issue,
    fetchedAt: cached.fetchedAt,
    freshness,
    contentHash: cached.contentHash,
    warnings,
    ageSeconds: Math.round(cacheAgeMs(cached, now) / 1000),
    revalidated
  };
}

// Orquestra config -> cache fresco -> circuit breaker -> rede -> normalizacao -> cache, nessa ordem.
export async function getJiraIssueContext(
  rawKey: string | undefined,
  options: GetJiraIssueContextOptions = {}
): Promise<JiraIssueEnvelope> {
  const jiraKey = normalizeJiraKey(rawKey);
  const config = resolveJiraServiceConfig(options.env ?? process.env);
  const identity = resolveGitIdentity(options.cwd ?? process.cwd());
  const cacheParts = { baseUrl: config.baseUrl, ...identity, jiraKey };
  const now = options.now ?? Date.now();
  const warnings: string[] = [];

  if (config.usedDefaultBaseUrl) {
    warnings.push(
      `${JIRA_BASE_URL_ENV_VAR} nao definida; usando URL padrao (${config.baseUrl}). Defina a variavel para apontar para outro ambiente.`
    );
  }

  await pruneJiraCache(now);

  const effectiveFreshTtlMs = options.maxAgeMs ?? JIRA_CACHE_TTL_MS;

  if (!options.refresh) {
    const cachedForFreshness = await readJiraCache(cacheParts);
    if (cachedForFreshness && !isCacheStale(cachedForFreshness, effectiveFreshTtlMs, now)) {
      return buildCacheEnvelope(jiraKey, cachedForFreshness, now, "fresh", false, warnings);
    }
  }

  if (await isCircuitOpen(config.baseUrl, now)) {
    const cached = await readJiraCache(cacheParts);
    if (cached && !isCacheStale(cached, JIRA_CACHE_MAX_STALE_AGE_MS, now)) {
      warnings.push("Circuito aberto para fiserv-core-jira: retornando cache local marcado como desatualizado.");
      return buildCacheEnvelope(jiraKey, cached, now, "stale", false, warnings);
    }
    throw new JiraCommandError(
      "unavailable",
      "fiserv-core-jira esta indisponivel (circuito aberto) e nao ha cache local aproveitavel para esta issue."
    );
  }

  try {
    const payload = await fetchJiraIssue(config, jiraKey);
    const issue = normalizeJiraResponse(payload, jiraKey);
    await recordSuccess(config.baseUrl);

    const fetchedAt = new Date(now).toISOString();
    const contentHash = computeContentHash(issue);
    await writeJiraCache(cacheParts, { fetchedAt, contentHash, issue });

    return {
      source: "live",
      requestedKey: jiraKey,
      issue,
      fetchedAt,
      freshness: "fresh",
      contentHash,
      warnings,
      ageSeconds: 0,
      revalidated: true
    };
  } catch (error) {
    if (error instanceof JiraCommandError && NON_RETRIABLE_CODES.has(error.code)) {
      throw error;
    }

    await recordFailure(config.baseUrl, now);

    const cached = await readJiraCache(cacheParts);
    if (cached && !isCacheStale(cached, JIRA_CACHE_MAX_STALE_AGE_MS, now)) {
      warnings.push("Falha ao consultar fiserv-core-jira: retornando cache local marcado como desatualizado.");
      return buildCacheEnvelope(jiraKey, cached, now, "stale", true, warnings);
    }

    throw error;
  }
}
