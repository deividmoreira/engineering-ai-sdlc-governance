import { beforeEach, describe, expect, it, vi } from "vitest";

const execFileCalls: unknown[][] = [];

vi.mock("node:child_process", () => ({
  execFile: (...args: unknown[]) => {
    execFileCalls.push(args.slice(0, -1));
    const callback = args[args.length - 1] as (error: Error | null) => void;
    callback(null);
  }
}));

vi.mock("../src/update/versionResolver", () => ({
  resolveLatestVersion: vi.fn()
}));

import { resolveLatestVersion } from "../src/update/versionResolver";
import { runSelfUpdate } from "../src/update/runUpdate";

const fetchLatestVersionMock = vi.mocked(resolveLatestVersion);

describe("runSelfUpdate", () => {
  beforeEach(() => {
    execFileCalls.length = 0;
    fetchLatestVersionMock.mockReset();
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
    expect(execFileCalls).toHaveLength(0);
  });
});
