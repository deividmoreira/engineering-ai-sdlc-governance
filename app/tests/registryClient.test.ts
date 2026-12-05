import { afterEach, describe, expect, it, vi, type Mock } from "vitest";

vi.mock("../src/utils/corporateTlsTransport", async (importOriginal) => {
  const actual = await importOriginal<typeof import("../src/utils/corporateTlsTransport")>();
  return { ...actual, createCorporateTransport: vi.fn() };
});

import { fetchLatestVersion } from "../src/update/registryClient";
import { createCorporateTransport } from "../src/utils/corporateTlsTransport";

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

  it("retries via the corporate TLS transport when fetch fails with a trust error, and succeeds", async () => {
    const tlsError = new TypeError("fetch failed", {
      cause: Object.assign(new Error("x"), { code: "UNABLE_TO_GET_ISSUER_CERT_LOCALLY" })
    });
    vi.stubGlobal("fetch", vi.fn().mockRejectedValue(tlsError));
    const corporateFetchMock = vi.fn().mockResolvedValue({
      ok: true,
      json: async () => ({ "dist-tags": { latest: "9.9.9" } })
    });
    (createCorporateTransport as Mock).mockReturnValue(corporateFetchMock);

    const result = await fetchLatestVersion("https://registry.example.com/", "onefiserv-ai-flow", 1000);

    expect(result).toBe("9.9.9");
    expect(corporateFetchMock).toHaveBeenCalledTimes(1);
  });

  it("returns null when the corporate TLS transport retry also fails", async () => {
    const tlsError = new TypeError("fetch failed", {
      cause: Object.assign(new Error("x"), { code: "UNABLE_TO_GET_ISSUER_CERT_LOCALLY" })
    });
    vi.stubGlobal("fetch", vi.fn().mockRejectedValue(tlsError));
    (createCorporateTransport as Mock).mockReturnValue(vi.fn().mockRejectedValue(new Error("still down")));

    const result = await fetchLatestVersion("https://registry.example.com/", "onefiserv-ai-flow", 1000);
    expect(result).toBeNull();
  });

  it("returns null without retrying the corporate transport for a non-TLS fetch failure", async () => {
    vi.stubGlobal("fetch", vi.fn().mockRejectedValue(new Error("network error")));
    const corporateFetchMock = vi.fn();
    (createCorporateTransport as Mock).mockReturnValue(corporateFetchMock);

    const result = await fetchLatestVersion("https://registry.example.com/", "onefiserv-ai-flow", 1000);

    expect(result).toBeNull();
    expect(corporateFetchMock).not.toHaveBeenCalled();
  });

  it("returns null when the corporate transport retry resolves but response is not ok", async () => {
    const tlsError = new TypeError("fetch failed", {
      cause: Object.assign(new Error("x"), { code: "UNABLE_TO_GET_ISSUER_CERT_LOCALLY" })
    });
    vi.stubGlobal("fetch", vi.fn().mockRejectedValue(tlsError));
    (createCorporateTransport as Mock).mockReturnValue(vi.fn().mockResolvedValue({ ok: false, status: 404 }));

    const result = await fetchLatestVersion("https://registry.example.com/", "onefiserv-ai-flow", 1000);
    expect(result).toBeNull();
  });
});
