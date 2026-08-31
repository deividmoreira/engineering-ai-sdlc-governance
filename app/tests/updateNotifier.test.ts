import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

vi.mock("../src/update/versionCache", () => ({
  readVersionCache: vi.fn(),
  writeVersionCache: vi.fn(),
  isCacheExpired: vi.fn()
}));

vi.mock("../src/update/versionResolver", () => ({
  resolveLatestVersion: vi.fn()
}));

import { resolveLatestVersion } from "../src/update/versionResolver";
import { readVersionCache, writeVersionCache, isCacheExpired } from "../src/update/versionCache";
import { buildUpdateBanner, checkForUpdateNotification } from "../src/update/notifier";

const readVersionCacheMock = vi.mocked(readVersionCache);
const writeVersionCacheMock = vi.mocked(writeVersionCache);
const isCacheExpiredMock = vi.mocked(isCacheExpired);
const fetchLatestVersionMock = vi.mocked(resolveLatestVersion);

const KILL_SWITCH_ENV_VAR = "ONEFISERV_AI_FLOW_NO_UPDATE_CHECK";

describe("buildUpdateBanner", () => {
  it("returns null when there is no latest version", () => {
    expect(buildUpdateBanner("1.6.0", null)).toBeNull();
  });

  it("returns null when the latest version is not newer", () => {
    expect(buildUpdateBanner("1.6.0", "1.6.0")).toBeNull();
  });

  it("returns a banner mentioning both versions when a newer one exists", () => {
    const banner = buildUpdateBanner("1.6.0", "1.7.0");
    expect(banner).toContain("1.6.0");
    expect(banner).toContain("1.7.0");
    expect(banner).toContain("onefiserv-ai-flow update");
    expect(banner).toContain("agente de IA");
  });
});

describe("checkForUpdateNotification", () => {
  const originalEnvValue = process.env[KILL_SWITCH_ENV_VAR];

  beforeEach(() => {
    delete process.env[KILL_SWITCH_ENV_VAR];
    readVersionCacheMock.mockReset();
    writeVersionCacheMock.mockReset();
    isCacheExpiredMock.mockReset();
    fetchLatestVersionMock.mockReset();
  });

  afterEach(() => {
    if (originalEnvValue === undefined) {
      delete process.env[KILL_SWITCH_ENV_VAR];
    } else {
      process.env[KILL_SWITCH_ENV_VAR] = originalEnvValue;
    }
  });

  it("returns null when the kill-switch env var is set", async () => {
    process.env[KILL_SWITCH_ENV_VAR] = "1";

    const banner = await checkForUpdateNotification("1.6.0");

    expect(banner).toBeNull();
    expect(readVersionCacheMock).not.toHaveBeenCalled();
  });

  it("uses a fresh cache without calling the registry", async () => {
    readVersionCacheMock.mockResolvedValue({ lastCheckedAt: 1, latestVersion: "2.0.0" });
    isCacheExpiredMock.mockReturnValue(false);

    const banner = await checkForUpdateNotification("1.6.0");

    expect(banner).toContain("2.0.0");
    expect(fetchLatestVersionMock).not.toHaveBeenCalled();
  });

  it("refreshes an expired cache from the registry", async () => {
    readVersionCacheMock.mockResolvedValue({ lastCheckedAt: 1, latestVersion: "1.6.0" });
    isCacheExpiredMock.mockReturnValue(true);
    fetchLatestVersionMock.mockResolvedValue("2.0.0");

    const banner = await checkForUpdateNotification("1.6.0");

    expect(banner).toContain("2.0.0");
    expect(writeVersionCacheMock).toHaveBeenCalledWith(expect.objectContaining({ latestVersion: "2.0.0" }));
  });

  it("returns null when there is no cache and the registry is unreachable", async () => {
    readVersionCacheMock.mockResolvedValue(null);
    fetchLatestVersionMock.mockResolvedValue(null);

    const banner = await checkForUpdateNotification("1.6.0");

    expect(banner).toBeNull();
    expect(writeVersionCacheMock).not.toHaveBeenCalled();
  });

  it("returns null and swallows unexpected errors", async () => {
    readVersionCacheMock.mockRejectedValue(new Error("disk error"));

    const banner = await checkForUpdateNotification("1.6.0");

    expect(banner).toBeNull();
  });
});
