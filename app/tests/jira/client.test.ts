import { createServer, type Server } from "node:http";
import type { AddressInfo } from "node:net";
import { afterEach, describe, expect, it, vi } from "vitest";
import { fetchJiraIssue } from "../../src/jira/client";
import { JiraCommandError } from "../../src/jira/types";

const config = { baseUrl: "https://jira.example.com", authToken: null, usedDefaultBaseUrl: false };

function jsonResponse(status: number, body: unknown, headers: Record<string, string> = {}) {
  return {
    ok: status >= 200 && status < 300,
    status,
    headers: { get: (name: string) => headers[name] ?? null },
    json: async () => body
  };
}

describe("fetchJiraIssue", () => {
  afterEach(() => {
    vi.useRealTimers();
  });

  it("returns the parsed json on a 200 response", async () => {
    const fetchMock = vi.fn().mockResolvedValue(jsonResponse(200, { issues: [], total: 0 }));
    const result = await fetchJiraIssue(config, "PROJ-123", fetchMock as unknown as typeof fetch);

    expect(result).toEqual({ issues: [], total: 0 });
    expect(fetchMock).toHaveBeenCalledTimes(1);
    const [, init] = fetchMock.mock.calls[0];
    expect(JSON.parse(init.body)).toEqual({
      jiraKeys: ["PROJ-123"],
      fields: ["summary", "description", "updated", "issuetype", "status"]
    });
  });

  it("throws auth error on 401 without retrying", async () => {
    const fetchMock = vi.fn().mockResolvedValue(jsonResponse(401, {}));
    await expect(fetchJiraIssue(config, "PROJ-123", fetchMock as unknown as typeof fetch)).rejects.toMatchObject({
      code: "auth"
    });
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it("throws not_found on 404 without retrying", async () => {
    const fetchMock = vi.fn().mockResolvedValue(jsonResponse(404, {}));
    await expect(fetchJiraIssue(config, "PROJ-123", fetchMock as unknown as typeof fetch)).rejects.toMatchObject({
      code: "not_found"
    });
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it("retries once on a 503 and succeeds on the second attempt", async () => {
    const fetchMock = vi
      .fn()
      .mockResolvedValueOnce(jsonResponse(503, {}, { "Retry-After": "0" }))
      .mockResolvedValueOnce(jsonResponse(200, { issues: [], total: 0 }));

    const result = await fetchJiraIssue(config, "PROJ-123", fetchMock as unknown as typeof fetch);
    expect(result).toEqual({ issues: [], total: 0 });
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it("gives up after max attempts on repeated 503", async () => {
    const fetchMock = vi.fn().mockResolvedValue(jsonResponse(503, {}, { "Retry-After": "0" }));
    await expect(
      fetchJiraIssue(config, "PROJ-123", fetchMock as unknown as typeof fetch)
    ).rejects.toMatchObject({ code: "unavailable" });
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it("maps a 400 response to not_found without retrying (Jira upstream nao reconhece a chave)", async () => {
    const fetchMock = vi.fn().mockResolvedValue(jsonResponse(400, { error: "Jira API error", status: 400, detail: "" }));
    await expect(
      fetchJiraIssue(config, "PROJ-123", fetchMock as unknown as typeof fetch)
    ).rejects.toMatchObject({ code: "not_found" });
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it("retries a transport-level failure and eventually throws unavailable", async () => {
    const fetchMock = vi.fn().mockRejectedValue(new Error("network error"));
    await expect(
      fetchJiraIssue(config, "PROJ-123", fetchMock as unknown as typeof fetch)
    ).rejects.toMatchObject({ code: "unavailable" });
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it("surfaces a TLS trust cause with a NODE_EXTRA_CA_CERTS hint", async () => {
    const error = new TypeError("fetch failed", {
      cause: Object.assign(new Error("unable to get local issuer certificate"), {
        code: "UNABLE_TO_GET_ISSUER_CERT_LOCALLY"
      })
    });
    const fetchMock = vi.fn().mockRejectedValue(error);
    const rejection = fetchJiraIssue(config, "PROJ-123", fetchMock as unknown as typeof fetch);

    await expect(rejection).rejects.toMatchObject({ code: "unavailable" });
    await expect(rejection).rejects.toThrow(/fetch failed \(UNABLE_TO_GET_ISSUER_CERT_LOCALLY\).*NODE_EXTRA_CA_CERTS/);
  });

  it("surfaces a non-TLS cause code without the certificate hint", async () => {
    const error = new TypeError("fetch failed", { cause: Object.assign(new Error("refused"), { code: "ECONNREFUSED" }) });
    const fetchMock = vi.fn().mockRejectedValue(error);
    const rejection = fetchJiraIssue(config, "PROJ-123", fetchMock as unknown as typeof fetch);

    await expect(rejection).rejects.toThrow("Falha de transporte ao consultar fiserv-core-jira: fetch failed (ECONNREFUSED)");
  });

  it("stringifies non-Error transport rejections", async () => {
    const fetchMock = vi.fn().mockRejectedValue("socket closed");
    await expect(
      fetchJiraIssue(config, "PROJ-123", fetchMock as unknown as typeof fetch)
    ).rejects.toThrow("Falha de transporte ao consultar fiserv-core-jira: socket closed");
  });

  it("surfaces a TLS code set directly on the error (node:https)", async () => {
    const error = Object.assign(new Error("unable to get local issuer certificate"), {
      code: "UNABLE_TO_GET_ISSUER_CERT_LOCALLY"
    });
    const fetchMock = vi.fn().mockRejectedValue(error);
    await expect(
      fetchJiraIssue(config, "PROJ-123", fetchMock as unknown as typeof fetch)
    ).rejects.toThrow(/\(UNABLE_TO_GET_ISSUER_CERT_LOCALLY\).*CA corporativa embutida/);
  });

  it("includes Authorization header when a token is configured", async () => {
    const fetchMock = vi.fn().mockResolvedValue(jsonResponse(200, { issues: [], total: 0 }));
    await fetchJiraIssue({ ...config, authToken: "tok" }, "PROJ-123", fetchMock as unknown as typeof fetch);

    const [, init] = fetchMock.mock.calls[0];
    expect(init.headers.Authorization).toBe("Bearer tok");
  });

  it("uses the built-in corporate transport by default and retries a 503 without Retry-After", async () => {
    let calls = 0;
    let server: Server | undefined;

    try {
      server = createServer((_req, res) => {
        calls += 1;
        res.writeHead(calls === 1 ? 503 : 200, { "Content-Type": "application/json" });
        res.end(calls === 1 ? "{}" : '{"issues":[],"total":0}');
      });
      await new Promise<void>((resolve) => server!.listen(0, "127.0.0.1", resolve));
      const baseUrl = `http://127.0.0.1:${(server!.address() as AddressInfo).port}`;

      await expect(
        fetchJiraIssue({ baseUrl, authToken: null, usedDefaultBaseUrl: false }, "PROJ-1")
      ).resolves.toEqual({ issues: [], total: 0 });
      expect(calls).toBe(2);
    } finally {
      await new Promise<void>((resolve) => (server ? server.close(() => resolve()) : resolve()));
    }
  });
});
