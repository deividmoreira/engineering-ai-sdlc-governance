import { mkdir, readFile, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";

export interface VersionCacheEntry {
  lastCheckedAt: number;
  latestVersion: string;
}

const CACHE_DIR = path.join(os.homedir(), ".onefiserv-ai-flow");
const CACHE_FILE = path.join(CACHE_DIR, "version-check.json");

function isValidEntry(value: unknown): value is VersionCacheEntry {
  if (typeof value !== "object" || value === null) {
    return false;
  }

  const candidate = value as Partial<VersionCacheEntry>;
  return typeof candidate.lastCheckedAt === "number" && typeof candidate.latestVersion === "string";
}

// Cache e apenas otimizacao: qualquer falha de leitura/escrita e ignorada silenciosamente.
export async function readVersionCache(): Promise<VersionCacheEntry | null> {
  try {
    const raw = await readFile(CACHE_FILE, "utf8");
    const parsed: unknown = JSON.parse(raw);
    return isValidEntry(parsed) ? parsed : null;
  } catch {
    return null;
  }
}

export async function writeVersionCache(entry: VersionCacheEntry): Promise<void> {
  try {
    await mkdir(CACHE_DIR, { recursive: true });
    await writeFile(CACHE_FILE, JSON.stringify(entry), "utf8");
  } catch {
    // Falha ao persistir o cache nao deve afetar o restante do comando.
  }
}

export function isCacheExpired(entry: VersionCacheEntry, ttlMs: number, now: number): boolean {
  return now - entry.lastCheckedAt > ttlMs;
}
