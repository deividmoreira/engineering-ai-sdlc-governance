import { describe, expect, it } from "vitest";
import { detectJiraDrift } from "../../src/jira/driftCheck";
import type { JiraIssueEnvelope } from "../../src/jira/types";

function envelope(overrides: Partial<JiraIssueEnvelope["issue"]["fields"]> = {}, contentHash = "h1"): JiraIssueEnvelope {
  return {
    source: "live",
    requestedKey: "PROJ-123",
    issue: {
      key: "PROJ-123",
      fields: {
        summary: "S",
        description: "D",
        status: "Aberta",
        issueType: "Task",
        updated: "2026-09-20T00:00:00Z",
        ...overrides
      }
    },
    fetchedAt: "2026-09-20T00:00:00Z",
    freshness: "fresh",
    contentHash,
    warnings: [],
    ageSeconds: 0,
    revalidated: true
  };
}

describe("detectJiraDrift", () => {
  it("reports no drift when content hashes match", () => {
    const baseline = envelope();
    const current = envelope({}, "h1");
    expect(detectJiraDrift(baseline, current)).toEqual({ changed: false, changedFields: [] });
  });

  it("reports the changed fields when content hash differs", () => {
    const baseline = envelope();
    const current = envelope({ status: "Concluida", updated: "2026-09-21T00:00:00Z" }, "h2");

    const result = detectJiraDrift(baseline, current);
    expect(result.changed).toBe(true);
    expect(result.changedFields.sort()).toEqual(["status", "updated"]);
  });
});
