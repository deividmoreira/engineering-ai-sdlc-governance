import { mkdir, readdir, readFile, unlink, writeFile } from "node:fs/promises";
import crypto from "node:crypto";
import os from "node:os";
import path from "node:path";
import { JIRA_CACHE_MAX_ENTRIES, JIRA_CACHE_MAX_STALE_AGE_MS } from "./config";
import type { JiraIssueContext } from "./types";

const CACHE_DIR = path.join(os.homedir(), ".onefiserv-ai-flow", "jira-cache");

export interface JiraCacheEntry {
  fetchedAt: string;
  contentHash: string;
  issue: JiraIssueContext;
}

export interface JiraCacheKeyParts {
  baseUrl: string;
  repo: string;
  worktree: string;
  branch: string;
  jiraKey: string;
}

function isValidEntry(value: unknown): value is JiraCacheEntry {
  if (typeof value !== "object" || value === null) {
    return false;
  }
  const candidate = value as Partial<JiraCacheEntry>;
  return (
    typeof candidate.fetchedAt === "string" &&
    typeof candidate.contentHash === "string" &&
    typeof candidate.issue === "object" &&
    candidate.issue !== null
  );
}

function cacheFilePath(parts: JiraCacheKeyParts): string {
  const composite = [parts.baseUrl, parts.repo, parts.worktree, parts.branch, parts.jiraKey].join("|");
  const hash = crypto.createHash("sha256").update(composite).digest("hex").slice(0, 24);
  return path.join(CACHE_DIR, `issue-${hash}.json`);
}

export function computeContentHash(issue: JiraIssueContext): string {
  return crypto.createHash("sha256").update(JSON.stringify(issue)).digest("hex");
}

// Cache e apenas retencao para comparacao/contingencia: falha de leitura/escrita nunca bloqueia o comando.
export async function readJiraCache(parts: JiraCacheKeyParts): Promise<JiraCacheEntry | null> {
  try {
    const raw = await readFile(cacheFilePath(parts), "utf8");
    const parsed: unknown = JSON.parse(raw);
    return isValidEntry(parsed) ? parsed : null;
  } catch {
    return null;
  }
}

export async function writeJiraCache(parts: JiraCacheKeyParts, entry: JiraCacheEntry): Promise<void> {
  try {
    await mkdir(CACHE_DIR, { recursive: true });
    await writeFile(cacheFilePath(parts), JSON.stringify(entry), "utf8");
  } catch {
    // Falha ao persistir o cache nao deve afetar o restante do comando.
  }
}

export function isCacheStale(entry: JiraCacheEntry, ttlMs: number, now: number): boolean {
  const fetchedAtMs = Date.parse(entry.fetchedAt);
  if (Number.isNaN(fetchedAtMs)) {
    return true;
  }
  return now - fetchedAtMs > ttlMs;
}

export function cacheAgeMs(entry: JiraCacheEntry, now: number): number {
  const fetchedAtMs = Date.parse(entry.fetchedAt);
  return Number.isNaN(fetchedAtMs) ? Number.POSITIVE_INFINITY : Math.max(0, now - fetchedAtMs);
}

// Melhor esforco: remove entradas expiradas (alem do teto de idade) e limita o total retido.
// Falha ao ler/apagar um arquivo individual nunca interrompe a poda nem o comando.
export async function pruneJiraCache(now: number = Date.now()): Promise<void> {
  let fileNames: string[];
  try {
    fileNames = await readdir(CACHE_DIR);
  } catch {
    return;
  }

  const survivors: Array<{ filePath: string; fetchedAtMs: number }> = [];

  for (const fileName of fileNames) {
    if (!fileName.startsWith("issue-") || !fileName.endsWith(".json")) {
      continue;
    }

    const filePath = path.join(CACHE_DIR, fileName);
    try {
      const raw = await readFile(filePath, "utf8");
      const parsed: unknown = JSON.parse(raw);
      if (!isValidEntry(parsed)) {
        await unlink(filePath).catch(() => undefined);
        continue;
      }

      const fetchedAtMs = Date.parse(parsed.fetchedAt);
      if (Number.isNaN(fetchedAtMs) || now - fetchedAtMs > JIRA_CACHE_MAX_STALE_AGE_MS) {
        await unlink(filePath).catch(() => undefined);
        continue;
      }

      survivors.push({ filePath, fetchedAtMs });
    } catch {
      await unlink(filePath).catch(() => undefined);
    }
  }

  if (survivors.length > JIRA_CACHE_MAX_ENTRIES) {
    survivors.sort((a, b) => a.fetchedAtMs - b.fetchedAtMs);
    const excess = survivors.slice(0, survivors.length - JIRA_CACHE_MAX_ENTRIES);
    await Promise.all(excess.map((entry) => unlink(entry.filePath).catch(() => undefined)));
  }
}
