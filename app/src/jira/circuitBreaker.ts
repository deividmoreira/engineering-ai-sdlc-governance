import { mkdir, readFile, writeFile } from "node:fs/promises";
import crypto from "node:crypto";
import os from "node:os";
import path from "node:path";
import { JIRA_BREAKER_COOLDOWN_MS, JIRA_BREAKER_FAILURE_THRESHOLD } from "./config";

const BREAKER_DIR = path.join(os.homedir(), ".onefiserv-ai-flow", "jira-cache");

interface BreakerState {
  failureCount: number;
  openedUntil: number | null;
}

function breakerFilePath(baseUrl: string): string {
  const hash = crypto.createHash("sha256").update(baseUrl).digest("hex").slice(0, 16);
  return path.join(BREAKER_DIR, `breaker-${hash}.json`);
}

function isValidState(value: unknown): value is BreakerState {
  if (typeof value !== "object" || value === null) {
    return false;
  }
  const candidate = value as Partial<BreakerState>;
  return (
    typeof candidate.failureCount === "number" &&
    (candidate.openedUntil === null || typeof candidate.openedUntil === "number")
  );
}

async function readState(baseUrl: string): Promise<BreakerState> {
  try {
    const raw = await readFile(breakerFilePath(baseUrl), "utf8");
    const parsed: unknown = JSON.parse(raw);
    return isValidState(parsed) ? parsed : { failureCount: 0, openedUntil: null };
  } catch {
    return { failureCount: 0, openedUntil: null };
  }
}

async function writeState(baseUrl: string, state: BreakerState): Promise<void> {
  try {
    await mkdir(BREAKER_DIR, { recursive: true });
    await writeFile(breakerFilePath(baseUrl), JSON.stringify(state), "utf8");
  } catch {
    // Persistencia do breaker e apenas defesa extra; falha de escrita nao bloqueia o comando.
  }
}

// Aberto: pula chamada de rede ate o cooldown expirar (evita martelar um servico indisponivel).
export async function isCircuitOpen(baseUrl: string, now: number = Date.now()): Promise<boolean> {
  const state = await readState(baseUrl);
  return state.openedUntil !== null && now < state.openedUntil;
}

export async function recordSuccess(baseUrl: string): Promise<void> {
  await writeState(baseUrl, { failureCount: 0, openedUntil: null });
}

export async function recordFailure(baseUrl: string, now: number = Date.now()): Promise<void> {
  const state = await readState(baseUrl);
  const failureCount = state.failureCount + 1;
  const openedUntil = failureCount >= JIRA_BREAKER_FAILURE_THRESHOLD ? now + JIRA_BREAKER_COOLDOWN_MS : null;
  await writeState(baseUrl, { failureCount, openedUntil });
}
