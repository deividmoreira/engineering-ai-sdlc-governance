import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

let tempHomeDir: string;

vi.mock("node:os", async (importOriginal) => {
  const actual = await importOriginal<typeof import("node:os")>();
  return {
    ...actual,
    default: { ...actual, homedir: () => tempHomeDir },
    homedir: () => tempHomeDir
  };
});

async function loadVersionCacheModule() {
  vi.resetModules();
  return import("../src/update/versionCache");
}

describe("versionCache", () => {
  beforeEach(async () => {
    tempHomeDir = await mkdtemp(path.join(os.tmpdir(), "onefiserv-ai-flow-home-"));
  });

  afterEach(async () => {
    await rm(tempHomeDir, { recursive: true, force: true });
  });

  it("returns null when the cache file does not exist", async () => {
    const { readVersionCache } = await loadVersionCacheModule();
    expect(await readVersionCache()).toBeNull();
  });

  it("writes and reads back a valid entry", async () => {
    const module = await loadVersionCacheModule();
    await module.writeVersionCache({ lastCheckedAt: 123, latestVersion: "9.9.9" });
    expect(await module.readVersionCache()).toEqual({ lastCheckedAt: 123, latestVersion: "9.9.9" });
  });

  it("returns null for a corrupted cache file", async () => {
    const module = await loadVersionCacheModule();
    const cacheDir = path.join(tempHomeDir, ".onefiserv-ai-flow");
    await mkdir(cacheDir, { recursive: true });
    await writeFile(path.join(cacheDir, "version-check.json"), "not-json", "utf8");

    expect(await module.readVersionCache()).toBeNull();
  });

  it("isCacheExpired respects the ttl boundary", async () => {
    const { isCacheExpired } = await loadVersionCacheModule();
    const entry = { lastCheckedAt: 1000, latestVersion: "1.0.0" };

    expect(isCacheExpired(entry, 500, 1400)).toBe(false);
    expect(isCacheExpired(entry, 500, 1600)).toBe(true);
  });

  it("returns null when the parsed json has the wrong shape", async () => {
    const module = await loadVersionCacheModule();
    const cacheDir = path.join(tempHomeDir, ".onefiserv-ai-flow");
    await mkdir(cacheDir, { recursive: true });
    await writeFile(path.join(cacheDir, "version-check.json"), JSON.stringify({ foo: "bar" }), "utf8");

    expect(await module.readVersionCache()).toBeNull();
  });

  it("returns null when the parsed json is not an object", async () => {
    const module = await loadVersionCacheModule();
    const cacheDir = path.join(tempHomeDir, ".onefiserv-ai-flow");
    await mkdir(cacheDir, { recursive: true });
    await writeFile(path.join(cacheDir, "version-check.json"), JSON.stringify(null), "utf8");

    expect(await module.readVersionCache()).toBeNull();
  });

  it("does not throw when the cache directory cannot be created", async () => {
    const fileAsHome = path.join(tempHomeDir, "not-a-directory");
    await writeFile(fileAsHome, "x", "utf8");
    tempHomeDir = fileAsHome;

    const module = await loadVersionCacheModule();
    await expect(
      module.writeVersionCache({ lastCheckedAt: 1, latestVersion: "1.0.0" })
    ).resolves.toBeUndefined();
  });
});
