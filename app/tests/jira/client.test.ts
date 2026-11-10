import { afterEach, describe, expect, it, vi } from "vitest";
import { fetchJiraIssue } from "../../src/jira/client";
import { JiraCommandError } from "../../src/jira/types";

const config = { baseUrl: "https://jira.example.com", authToken: null };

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

  it("includes the nested transport cause and network metadata in the error", async () => {
    const cause = Object.assign(new Error("getaddrinfo ENOTFOUND jira.example.com"), {
      code: "ENOTFOUND",
      syscall: "getaddrinfo",
      hostname: "jira.example.com"
    });
    const fetchError = Object.assign(new TypeError("fetch failed"), { cause });
    const fetchMock = vi.fn().mockRejectedValue(fetchError);

    await expect(
      fetchJiraIssue(config, "PROJ-123", fetchMock as unknown as typeof fetch)
    ).rejects.toMatchObject({
      code: "unavailable",
      message: expect.stringContaining(
        "TypeError: fetch failed; caused by Error: getaddrinfo ENOTFOUND jira.example.com (code=ENOTFOUND, syscall=getaddrinfo, hostname=jira.example.com)"
      )
    });
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it("includes Authorization header when a token is configured", async () => {
    const fetchMock = vi.fn().mockResolvedValue(jsonResponse(200, { issues: [], total: 0 }));
    await fetchJiraIssue({ baseUrl: config.baseUrl, authToken: "tok" }, "PROJ-123", fetchMock as unknown as typeof fetch);

    const [, init] = fetchMock.mock.calls[0];
    expect(init.headers.Authorization).toBe("Bearer tok");
  });
});
