import { mkdtemp, rm } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

let tempHomeDir: string;

vi.mock("node:os", async (importOriginal) => {
  const actual = await importOriginal<typeof import("node:os")>();
  return { ...actual, default: { ...actual, homedir: () => tempHomeDir }, homedir: () => tempHomeDir };
});

async function loadBreakerModule() {
  vi.resetModules();
  return import("../../src/jira/circuitBreaker");
}

const BASE_URL = "https://jira.example.com";

describe("jira circuit breaker", () => {
  beforeEach(async () => {
    tempHomeDir = await mkdtemp(path.join(os.tmpdir(), "onefiserv-jira-breaker-"));
  });

  afterEach(async () => {
    await rm(tempHomeDir, { recursive: true, force: true });
  });

  it("is closed by default", async () => {
    const { isCircuitOpen } = await loadBreakerModule();
    expect(await isCircuitOpen(BASE_URL)).toBe(false);
  });

  it("stays closed below the failure threshold", async () => {
    const module = await loadBreakerModule();
    await module.recordFailure(BASE_URL, 1000);
    await module.recordFailure(BASE_URL, 1000);
    expect(await module.isCircuitOpen(BASE_URL, 1000)).toBe(false);
  });

  it("opens after reaching the failure threshold and respects cooldown", async () => {
    const module = await loadBreakerModule();
    await module.recordFailure(BASE_URL, 1000);
    await module.recordFailure(BASE_URL, 1000);
    await module.recordFailure(BASE_URL, 1000);

    expect(await module.isCircuitOpen(BASE_URL, 1000)).toBe(true);
    expect(await module.isCircuitOpen(BASE_URL, 1000 + 60_000)).toBe(false);
  });

  it("recordSuccess resets the failure count", async () => {
    const module = await loadBreakerModule();
    await module.recordFailure(BASE_URL, 1000);
    await module.recordFailure(BASE_URL, 1000);
    await module.recordFailure(BASE_URL, 1000);
    await module.recordSuccess(BASE_URL);

    expect(await module.isCircuitOpen(BASE_URL, 1000)).toBe(false);
  });

  it("isolates breaker state by base url", async () => {
    const module = await loadBreakerModule();
    await module.recordFailure(BASE_URL, 1000);
    await module.recordFailure(BASE_URL, 1000);
    await module.recordFailure(BASE_URL, 1000);

    expect(await module.isCircuitOpen("https://other.example.com", 1000)).toBe(false);
  });
});
