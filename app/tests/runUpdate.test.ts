import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const execFileCalls: unknown[][] = [];
let execFileError: (NodeJS.ErrnoException & { message: string }) | null = null;

vi.mock("node:child_process", () => ({
  execFile: (...args: unknown[]) => {
    execFileCalls.push(args.slice(0, -1));
    const callback = args[args.length - 1] as (error: Error | null) => void;
    callback(execFileError);
  }
}));

vi.mock("../src/update/versionResolver", () => ({
  resolveLatestVersion: vi.fn()
}));

vi.mock("../src/update/versionCache", () => ({
  readVersionCache: vi.fn(),
  writeVersionCache: vi.fn(),
  isCacheExpired: vi.fn()
}));

import { resolveLatestVersion } from "../src/update/versionResolver";
import { readVersionCache, writeVersionCache, isCacheExpired } from "../src/update/versionCache";
import { runSelfUpdate } from "../src/update/runUpdate";
import { NO_UPDATE_CHECK_ENV_VAR } from "../src/update/constants";

const fetchLatestVersionMock = vi.mocked(resolveLatestVersion);
const readVersionCacheMock = vi.mocked(readVersionCache);
const writeVersionCacheMock = vi.mocked(writeVersionCache);
const isCacheExpiredMock = vi.mocked(isCacheExpired);

describe("runSelfUpdate", () => {
  const originalEnvValue = process.env[NO_UPDATE_CHECK_ENV_VAR];

  beforeEach(() => {
    execFileCalls.length = 0;
    execFileError = null;
    delete process.env[NO_UPDATE_CHECK_ENV_VAR];
    fetchLatestVersionMock.mockReset();
    readVersionCacheMock.mockReset();
    writeVersionCacheMock.mockReset();
    isCacheExpiredMock.mockReset();
  });

  afterEach(() => {
    if (originalEnvValue === undefined) {
      delete process.env[NO_UPDATE_CHECK_ENV_VAR];
    } else {
      process.env[NO_UPDATE_CHECK_ENV_VAR] = originalEnvValue;
    }
  });

  it("reports failure to reach the registry", async () => {
    fetchLatestVersionMock.mockResolvedValue(null);

    const result = await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: false,
      assumeYes: false
    });

    expect(result.updateAvailable).toBe(false);
    expect(result.message).toContain("Nao foi possivel consultar");
    expect(result.source).toBe("unavailable");
    expect(result.latestVersion).toBeNull();
    expect(writeVersionCacheMock).not.toHaveBeenCalled();
  });

  it("reports already up to date", async () => {
    fetchLatestVersionMock.mockResolvedValue("1.6.0");

    const result = await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: false,
      assumeYes: false
    });

    expect(result.updateAvailable).toBe(false);
    expect(result.message).toContain("ja esta na versao mais recente");
    expect(result.source).toBe("registry");
  });

  it("only reports when checkOnly is true, without touching the system", async () => {
    fetchLatestVersionMock.mockResolvedValue("2.0.0");

    const result = await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: true,
      assumeYes: false
    });

    expect(result.updateAvailable).toBe(true);
    expect(result.currentVersion).toBe("1.6.0");
    expect(result.latestVersion).toBe("2.0.0");
    expect(execFileCalls).toHaveLength(0);
  });

  it("suggests the command instead of running it when assumeYes is false", async () => {
    fetchLatestVersionMock.mockResolvedValue("2.0.0");

    const result = await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: false,
      assumeYes: false
    });

    expect(result.updateAvailable).toBe(true);
    expect(result.message).toContain("npm install -g onefiserv-ai-flow@2.0.0");
    expect(result.message).toContain("agente de IA");
    expect(execFileCalls).toHaveLength(0);
  });

  it("executes npm install when assumeYes is true", async () => {
    fetchLatestVersionMock.mockResolvedValue("2.0.0");

    const result = await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: false,
      assumeYes: true
    });

    expect(result.updateAvailable).toBe(true);
    expect(result.installed).toBe(true);
    expect(execFileCalls).toHaveLength(1);
    expect(execFileCalls[0][0]).toBe("npm");
    expect(execFileCalls[0][1]).toEqual([
      "install",
      "-g",
      "onefiserv-ai-flow@2.0.0",
      "--registry=https://registry.example.com/"
    ]);
  });

  it("aborts without executing when the registry returns an unsafe version string", async () => {
    fetchLatestVersionMock.mockResolvedValue("2.0.0; rm -rf /");

    const result = await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: false,
      assumeYes: true
    });

    expect(result.updateAvailable).toBe(true);
    expect(result.message).toContain("invalida");
    expect(result.errorCode).toBe("NPM_FAILED");
    expect(execFileCalls).toHaveLength(0);
  });

  it("maps an EACCES install failure to an actionable errorCode, without suggesting sudo", async () => {
    fetchLatestVersionMock.mockResolvedValue("2.0.0");
    const eacces = Object.assign(new Error("EACCES: permission denied"), { code: "EACCES" });
    execFileError = eacces as NodeJS.ErrnoException;

    const result = await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: false,
      assumeYes: true
    });

    expect(result.installed).toBe(false);
    expect(result.errorCode).toBe("EACCES");
    expect(result.message).toContain("npm config set prefix");
    // Nunca deve sugerir rodar o install elevado (ex.: "sudo npm install") — o texto pode
    // mencionar a palavra "sudo" apenas para reforcar que a solucao e sem ela.
    expect(result.message).not.toMatch(/sudo\s+npm/i);
  });

  it("maps an ENOENT install failure to NPM_NOT_FOUND", async () => {
    fetchLatestVersionMock.mockResolvedValue("2.0.0");
    const enoent = Object.assign(new Error("ENOENT"), { code: "ENOENT" });
    execFileError = enoent as NodeJS.ErrnoException;

    const result = await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: false,
      assumeYes: true
    });

    expect(result.installed).toBe(false);
    expect(result.errorCode).toBe("NPM_NOT_FOUND");
  });

  it("maps any other install failure to NPM_FAILED", async () => {
    fetchLatestVersionMock.mockResolvedValue("2.0.0");
    execFileError = Object.assign(new Error("boom"), { code: "EOTHER" }) as NodeJS.ErrnoException;

    const result = await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: false,
      assumeYes: true
    });

    expect(result.installed).toBe(false);
    expect(result.errorCode).toBe("NPM_FAILED");
  });

  it("checkOnly: returns source=disabled and skips the network when the kill-switch is set", async () => {
    process.env[NO_UPDATE_CHECK_ENV_VAR] = "1";

    const result = await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: true,
      assumeYes: false
    });

    expect(result.updateAvailable).toBe(false);
    expect(result.source).toBe("disabled");
    expect(fetchLatestVersionMock).not.toHaveBeenCalled();
    expect(readVersionCacheMock).not.toHaveBeenCalled();
  });

  it("assumeYes: the kill-switch does NOT suppress an explicit --yes update", async () => {
    process.env[NO_UPDATE_CHECK_ENV_VAR] = "1";
    fetchLatestVersionMock.mockResolvedValue("2.0.0");

    const result = await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: false,
      assumeYes: true
    });

    expect(result.installed).toBe(true);
    expect(fetchLatestVersionMock).toHaveBeenCalled();
  });

  it("checkOnly with maxAgeMs: reuses a fresh cache without calling the registry", async () => {
    readVersionCacheMock.mockResolvedValue({ lastCheckedAt: 1000, latestVersion: "2.0.0" });
    isCacheExpiredMock.mockReturnValue(false);

    const result = await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: true,
      assumeYes: false,
      maxAgeMs: 86_400_000
    });

    expect(result.source).toBe("cache");
    expect(result.latestVersion).toBe("2.0.0");
    expect(result.checkedAt).toBe(1000);
    expect(fetchLatestVersionMock).not.toHaveBeenCalled();
  });

  it("checkOnly with maxAgeMs: an expired cache forces a registry call and rewrites the cache", async () => {
    readVersionCacheMock.mockResolvedValue({ lastCheckedAt: 1000, latestVersion: "1.6.0" });
    isCacheExpiredMock.mockReturnValue(true);
    fetchLatestVersionMock.mockResolvedValue("2.0.0");

    const result = await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: true,
      assumeYes: false,
      maxAgeMs: 0
    });

    expect(result.source).toBe("registry");
    expect(result.latestVersion).toBe("2.0.0");
    expect(writeVersionCacheMock).toHaveBeenCalledWith(expect.objectContaining({ latestVersion: "2.0.0" }));
  });

  it("checkOnly with maxAgeMs: no cache at all also forces a registry call", async () => {
    readVersionCacheMock.mockResolvedValue(null);
    fetchLatestVersionMock.mockResolvedValue("2.0.0");

    const result = await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: true,
      assumeYes: false,
      maxAgeMs: 86_400_000
    });

    expect(result.source).toBe("registry");
    expect(result.latestVersion).toBe("2.0.0");
  });

  it("assumeYes ignores maxAgeMs entirely and always resolves live", async () => {
    fetchLatestVersionMock.mockResolvedValue("2.0.0");

    await runSelfUpdate({
      currentVersion: "1.6.0",
      registryUrl: "https://registry.example.com/",
      checkOnly: false,
      assumeYes: true,
      maxAgeMs: 86_400_000
    });

    expect(readVersionCacheMock).not.toHaveBeenCalled();
    expect(fetchLatestVersionMock).toHaveBeenCalled();
  });
});
