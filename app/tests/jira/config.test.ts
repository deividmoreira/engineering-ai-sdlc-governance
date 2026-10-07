import { describe, expect, it } from "vitest";
import { JIRA_DEFAULT_BASE_URL, resolveJiraServiceConfig } from "../../src/jira/config";
import { JiraCommandError } from "../../src/jira/types";

describe("resolveJiraServiceConfig", () => {
  it("falls back to the default base url when the env var is missing", () => {
    const config = resolveJiraServiceConfig({});
    expect(config.baseUrl).toBe(JIRA_DEFAULT_BASE_URL);
    expect(config.authToken).toBeNull();
    expect(config.usedDefaultBaseUrl).toBe(true);
  });

  it("falls back to the default base url when the env var is blank", () => {
    const config = resolveJiraServiceConfig({ ONEFISERV_AI_FLOW_JIRA_BASE_URL: "   " });
    expect(config.baseUrl).toBe(JIRA_DEFAULT_BASE_URL);
    expect(config.usedDefaultBaseUrl).toBe(true);
  });

  it("resolves https base url and trims trailing slash", () => {
    const config = resolveJiraServiceConfig({
      ONEFISERV_AI_FLOW_JIRA_BASE_URL: "https://jira.example.com/fiserv-core-jira/"
    });

    expect(config.baseUrl).toBe("https://jira.example.com/fiserv-core-jira");
    expect(config.authToken).toBeNull();
    expect(config.usedDefaultBaseUrl).toBe(false);
  });

  it("accepts http only for localhost", () => {
    const config = resolveJiraServiceConfig({ ONEFISERV_AI_FLOW_JIRA_BASE_URL: "http://localhost:8089" });
    expect(config.baseUrl).toBe("http://localhost:8089");
  });

  it("rejects http for a non-loopback host", () => {
    expect(() =>
      resolveJiraServiceConfig({ ONEFISERV_AI_FLOW_JIRA_BASE_URL: "http://jira.example.com" })
    ).toThrow(/HTTPS/);
  });

  it("rejects a malformed url", () => {
    expect(() => resolveJiraServiceConfig({ ONEFISERV_AI_FLOW_JIRA_BASE_URL: "not a url" })).toThrow(
      JiraCommandError
    );
  });

  it("reads the auth token when present", () => {
    const config = resolveJiraServiceConfig({
      ONEFISERV_AI_FLOW_JIRA_BASE_URL: "https://jira.example.com",
      ONEFISERV_AI_FLOW_JIRA_TOKEN: "  secret-token  "
    });

    expect(config.authToken).toBe("secret-token");
  });
});
