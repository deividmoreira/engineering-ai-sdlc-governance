import { describe, expect, it } from "vitest";
import { formatJiraIssueJson, formatJiraIssueText } from "../../src/jira/format";
import type { JiraIssueEnvelope } from "../../src/jira/types";

const envelope: JiraIssueEnvelope = {
  source: "live",
  requestedKey: "PROJ-123",
  issue: {
    key: "PROJ-123",
    fields: { summary: "Resumo", description: "Descricao", status: "Aberta", issueType: "Task", updated: "2026-09-20T00:00:00Z" }
  },
  fetchedAt: "2026-09-20T00:00:00Z",
  freshness: "fresh",
  contentHash: "hash",
  warnings: [],
  ageSeconds: 0,
  revalidated: true
};

describe("formatJiraIssueText", () => {
  it("renders key fields and origin", () => {
    const text = formatJiraIssueText(envelope);
    expect(text).toContain("Issue: PROJ-123");
    expect(text).toContain("Status: Aberta");
    expect(text).toContain("fiserv-core-jira (consulta ao vivo)");
  });

  it("renders placeholders for null fields", () => {
    const withNulls: JiraIssueEnvelope = {
      ...envelope,
      issue: { key: "PROJ-123", fields: { summary: null, description: null, status: null, issueType: null, updated: null } }
    };
    const text = formatJiraIssueText(withNulls);
    expect(text).toContain("(sem resumo)");
    expect(text).toContain("(sem descricao)");
  });

  it("includes warnings and stale marker when present", () => {
    const stale: JiraIssueEnvelope = {
      ...envelope,
      source: "cache",
      freshness: "stale",
      warnings: ["aviso 1"],
      ageSeconds: 7200,
      revalidated: false
    };
    const text = formatJiraIssueText(stale);
    expect(text).toContain("(desatualizado)");
    expect(text).toContain("cache local");
    expect(text).toContain("- aviso 1");
    expect(text).toContain("2h");
    expect(text).toContain("nao revalidado nesta execucao");
  });
});

describe("formatJiraIssueJson", () => {
  it("round-trips the envelope as pretty json", () => {
    const json = formatJiraIssueJson(envelope);
    expect(JSON.parse(json)).toEqual(envelope);
  });
});
