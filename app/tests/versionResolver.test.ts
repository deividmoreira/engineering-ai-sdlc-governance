import { afterEach, describe, expect, it, vi } from "vitest";

vi.mock("../src/update/registryClient", () => ({
  fetchLatestVersion: vi.fn()
}));

vi.mock("../src/update/npmViewClient", () => ({
  fetchLatestVersionViaNpmView: vi.fn()
}));

import { fetchLatestVersion } from "../src/update/registryClient";
import { fetchLatestVersionViaNpmView } from "../src/update/npmViewClient";
import { resolveLatestVersion } from "../src/update/versionResolver";

const fetchLatestVersionMock = vi.mocked(fetchLatestVersion);
const fetchLatestVersionViaNpmViewMock = vi.mocked(fetchLatestVersionViaNpmView);

describe("resolveLatestVersion", () => {
  afterEach(() => {
    fetchLatestVersionMock.mockReset();
    fetchLatestVersionViaNpmViewMock.mockReset();
  });

  it("returns the direct fetch result without falling back to npm view", async () => {
    fetchLatestVersionMock.mockResolvedValue("2.0.0");

    const result = await resolveLatestVersion("https://registry.example.com/", "onefiserv-ai-flow", 1000);

    expect(result).toBe("2.0.0");
    expect(fetchLatestVersionViaNpmViewMock).not.toHaveBeenCalled();
  });

  it("falls back to npm view when the direct fetch fails (e.g. registry requires auth)", async () => {
    fetchLatestVersionMock.mockResolvedValue(null);
    fetchLatestVersionViaNpmViewMock.mockReturnValue("2.0.0");

    const result = await resolveLatestVersion("https://registry.example.com/", "onefiserv-ai-flow", 1000);

    expect(result).toBe("2.0.0");
    expect(fetchLatestVersionViaNpmViewMock).toHaveBeenCalledWith(
      "onefiserv-ai-flow",
      "https://registry.example.com/",
      1000
    );
  });

  it("returns null when both strategies fail", async () => {
    fetchLatestVersionMock.mockResolvedValue(null);
    fetchLatestVersionViaNpmViewMock.mockReturnValue(null);

    const result = await resolveLatestVersion("https://registry.example.com/", "onefiserv-ai-flow", 1000);

    expect(result).toBeNull();
  });
});
