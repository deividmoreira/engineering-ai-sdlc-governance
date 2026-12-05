import { describe, expect, it } from "vitest";
import { normalizeJiraKey } from "../../src/jira/keyValidation";
import { JiraCommandError } from "../../src/jira/types";

describe("normalizeJiraKey", () => {
  it("normalizes a valid key to uppercase", () => {
    expect(normalizeJiraKey("proj-123")).toBe("PROJ-123");
  });

  it("trims surrounding whitespace", () => {
    expect(normalizeJiraKey("  PROJ-123  ")).toBe("PROJ-123");
  });

  it("throws JiraCommandError(validation) for empty input", () => {
    expect(() => normalizeJiraKey(undefined)).toThrow(JiraCommandError);
    expect(() => normalizeJiraKey("   ")).toThrow(/requer <jira-id>/);
  });

  it("rejects a numeric-only id", () => {
    expect(() => normalizeJiraKey("12345")).toThrow(/Chave Jira invalida/);
  });

  it("rejects a key without a dash", () => {
    expect(() => normalizeJiraKey("PROJ123")).toThrow(/Chave Jira invalida/);
  });

  it("rejects a key with lowercase-only project after uppercasing check bypass attempt", () => {
    expect(() => normalizeJiraKey("1PROJ-123")).toThrow(/Chave Jira invalida/);
  });
});
