import { afterEach, describe, expect, it, vi } from "vitest";
import { fetchLatestVersion } from "../src/update/registryClient";

describe("fetchLatestVersion", () => {
  afterEach(() => {
    vi.unstubAllGlobals();
  });

  it("returns the latest version on success", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn().mockResolvedValue({
        ok: true,
        json: async () => ({ "dist-tags": { latest: "2.3.4" } })
      })
    );

    const result = await fetchLatestVersion("https://registry.example.com/", "onefiserv-ai-flow", 1000);
    expect(result).toBe("2.3.4");
  });

  it("returns null when response is not ok (e.g. 401)", async () => {
    vi.stubGlobal("fetch", vi.fn().mockResolvedValue({ ok: false, status: 401 }));

    const result = await fetchLatestVersion("https://registry.example.com/", "onefiserv-ai-flow", 1000);
    expect(result).toBeNull();
  });

  it("returns null when fetch rejects (timeout/network error)", async () => {
    vi.stubGlobal("fetch", vi.fn().mockRejectedValue(new Error("network error")));

    const result = await fetchLatestVersion("https://registry.example.com/", "onefiserv-ai-flow", 1000);
    expect(result).toBeNull();
  });

  it("returns null when json payload has no dist-tags.latest", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn().mockResolvedValue({
        ok: true,
        json: async () => ({})
      })
    );

    const result = await fetchLatestVersion("https://registry.example.com/", "onefiserv-ai-flow", 1000);
    expect(result).toBeNull();
  });

  it("returns null and skips fetch for a non-http(s) registry url", async () => {
    const fetchMock = vi.fn();
    vi.stubGlobal("fetch", fetchMock);

    const result = await fetchLatestVersion("ftp://registry.example.com/", "onefiserv-ai-flow", 1000);
    expect(result).toBeNull();
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("returns null when the registry url cannot be parsed at all", async () => {
    const fetchMock = vi.fn();
    vi.stubGlobal("fetch", fetchMock);

    const result = await fetchLatestVersion("not a valid url", "onefiserv-ai-flow", 1000);
    expect(result).toBeNull();
    expect(fetchMock).not.toHaveBeenCalled();
  });
});
