import { afterEach, describe, expect, it, vi } from "vitest";

const spawnSyncMock = vi.fn();

vi.mock("node:child_process", () => ({
  spawnSync: (...args: unknown[]) => spawnSyncMock(...args)
}));

import { fetchLatestVersionViaNpmView } from "../src/update/npmViewClient";

describe("fetchLatestVersionViaNpmView", () => {
  afterEach(() => {
    spawnSyncMock.mockReset();
    vi.doUnmock("../src/update/npmCommand");
  });

  it("parses a json-encoded version string", () => {
    spawnSyncMock.mockReturnValue({ status: 0, stdout: '"2.3.4"\n', error: undefined });

    const result = fetchLatestVersionViaNpmView("onefiserv-ai-flow", "https://registry.example.com/", 1000);

    expect(result).toBe("2.3.4");
    expect(spawnSyncMock).toHaveBeenCalledWith(
      "npm",
      ["view", "onefiserv-ai-flow", "version", "--json", "--registry=https://registry.example.com/"],
      { encoding: "utf-8", timeout: 1000, shell: false }
    );
  });

  it("returns null without spawning when resolveNpmInvocation reports UNSAFE_ARGS", async () => {
    vi.doMock("../src/update/npmCommand", () => ({
      resolveNpmInvocation: () => ({ error: "UNSAFE_ARGS" })
    }));
    vi.resetModules();
    const { fetchLatestVersionViaNpmView: fetchWithMockedInvocation } = await import("../src/update/npmViewClient");

    const result = fetchWithMockedInvocation("onefiserv-ai-flow", "https://registry.example.com/", 1000);

    expect(result).toBeNull();
    expect(spawnSyncMock).not.toHaveBeenCalled();
  });

  it("falls back to plain-text stdout when it is not valid json", () => {
    spawnSyncMock.mockReturnValue({ status: 0, stdout: "2.3.4\n", error: undefined });

    const result = fetchLatestVersionViaNpmView("onefiserv-ai-flow", "https://registry.example.com/", 1000);

    expect(result).toBe("2.3.4");
  });

  it("returns null when npm exits with a non-zero status", () => {
    spawnSyncMock.mockReturnValue({ status: 1, stdout: "", error: undefined });

    const result = fetchLatestVersionViaNpmView("onefiserv-ai-flow", "https://registry.example.com/", 1000);

    expect(result).toBeNull();
  });

  it("returns null when spawnSync reports an error (e.g. npm not found)", () => {
    spawnSyncMock.mockReturnValue({ status: null, stdout: "", error: new Error("ENOENT") });

    const result = fetchLatestVersionViaNpmView("onefiserv-ai-flow", "https://registry.example.com/", 1000);

    expect(result).toBeNull();
  });

  it("returns null when spawnSync throws synchronously", () => {
    spawnSyncMock.mockImplementation(() => {
      throw new Error("boom");
    });

    const result = fetchLatestVersionViaNpmView("onefiserv-ai-flow", "https://registry.example.com/", 1000);

    expect(result).toBeNull();
  });

  it("returns null when stdout is empty", () => {
    spawnSyncMock.mockReturnValue({ status: 0, stdout: "", error: undefined });

    const result = fetchLatestVersionViaNpmView("onefiserv-ai-flow", "https://registry.example.com/", 1000);

    expect(result).toBeNull();
  });

  it("returns null when stdout is only whitespace", () => {
    spawnSyncMock.mockReturnValue({ status: 0, stdout: "   \n", error: undefined });

    const result = fetchLatestVersionViaNpmView("onefiserv-ai-flow", "https://registry.example.com/", 1000);

    expect(result).toBeNull();
  });
});
