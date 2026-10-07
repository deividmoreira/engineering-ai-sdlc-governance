import { describe, expect, it } from "vitest";
import { normalizeJiraResponse } from "../../src/jira/normalize";
import { JiraCommandError } from "../../src/jira/types";

function buildPayload(overrides: Partial<{ key: string; status: string; issuetype: { name: string } }> = {}) {
  return {
    issues: [
      {
        id: "10001",
        key: overrides.key ?? "PROJ-123",
        fields: {
          summary: "Titulo da issue",
          description: "Descricao detalhada",
          status: overrides.status ?? "Em andamento",
          issuetype: overrides.issuetype ?? { name: "Task" },
          updated: "2026-09-20T10:00:00.000-0300"
        }
      }
    ],
    total: 1
  };
}

describe("normalizeJiraResponse", () => {
  it("normalizes a well-formed single-issue payload", () => {
    const issue = normalizeJiraResponse(buildPayload(), "PROJ-123");

    expect(issue).toEqual({
      key: "PROJ-123",
      fields: {
        summary: "Titulo da issue",
        description: "Descricao detalhada",
        status: "Em andamento",
        issueType: "Task",
        updated: "2026-09-20T10:00:00.000-0300"
      }
    });
  });

  it("throws not_found when issues array is empty", () => {
    expect(() => normalizeJiraResponse({ issues: [], total: 0 }, "PROJ-123")).toThrow(JiraCommandError);
  });

  it("throws contract error when more than one issue is returned", () => {
    const payload = buildPayload();
    payload.issues.push(buildPayload().issues[0]);
    expect(() => normalizeJiraResponse(payload, "PROJ-123")).toThrow(/Resposta ambigua/);
  });

  it("throws contract error when returned key differs from requested key", () => {
    expect(() => normalizeJiraResponse(buildPayload({ key: "OTHER-1" }), "PROJ-123")).toThrow(
      /Resposta divergente/
    );
  });

  it("throws contract error when payload is not an object", () => {
    expect(() => normalizeJiraResponse(null, "PROJ-123")).toThrow(/objeto JSON valido/);
    expect(() => normalizeJiraResponse("string", "PROJ-123")).toThrow(JiraCommandError);
  });

  it("maps missing/blank fields to null instead of guessing", () => {
    const payload = {
      issues: [{ key: "PROJ-123", fields: { summary: "", description: null, status: undefined } }],
      total: 1
    };

    const issue = normalizeJiraResponse(payload, "PROJ-123");
    expect(issue.fields).toEqual({
      summary: null,
      description: null,
      status: null,
      issueType: null,
      updated: null
    });
  });

  it("strips HTML markup from description, matching the payload observed em ambiente real", () => {
    const payload = {
      issues: [
        {
          key: "PROJ-123",
          fields: {
            summary: "Titulo da issue",
            description: '<p dir="auto">Implemtar o comando Jira issue no CLI do One FIserv AI Flow</p>\r\n',
            status: "Development",
            issuetype: { name: "Task" },
            updated: "2026-09-23T19:52:56.000+0000"
          }
        }
      ],
      total: 1
    };

    const issue = normalizeJiraResponse(payload, "PROJ-123");
    expect(issue.fields.description).toBe("Implemtar o comando Jira issue no CLI do One FIserv AI Flow");
  });

  it("strips HTML markup from summary when present, but leaves plain summary untouched", () => {
    const withHtml = normalizeJiraResponse(
      {
        issues: [{ key: "PROJ-123", fields: { summary: "<b>Titulo</b> com marcacao" } }],
        total: 1
      },
      "PROJ-123"
    );
    expect(withHtml.fields.summary).toBe("Titulo com marcacao");

    const plain = normalizeJiraResponse(
      { issues: [{ key: "PROJ-123", fields: { summary: "Titulo simples sem tags" } }], total: 1 },
      "PROJ-123"
    );
    expect(plain.fields.summary).toBe("Titulo simples sem tags");
  });

  it("does not misinterpret loose angle brackets in plain text as HTML", () => {
    const issue = normalizeJiraResponse(
      { issues: [{ key: "PROJ-123", fields: { description: "condicao: if x < y > z entao ok" } }], total: 1 },
      "PROJ-123"
    );
    expect(issue.fields.description).toBe("condicao: if x < y > z entao ok");
  });

  it("does not html-strip status/issueType/updated (nao sao campos de texto livre)", () => {
    const issue = normalizeJiraResponse(
      {
        issues: [
          {
            key: "PROJ-123",
            fields: { status: "Em <andamento>", issuetype: { name: "Task" }, updated: "2026-09-20T10:00:00Z" }
          }
        ],
        total: 1
      },
      "PROJ-123"
    );
    expect(issue.fields.status).toBe("Em <andamento>");
  });
});
