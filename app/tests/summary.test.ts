import { describe, expect, it } from "vitest";
import { buildSummary } from "../src/reporting/summary";

describe("buildSummary", () => {
  it("renders execution mode metrics and a panel per non-empty file list", () => {
    const summary = buildSummary({
      dryRun: false,
      targetRoot: "/repo",
      selectedAssets: ["cucumber"],
      totalFilesResolved: 3,
      report: {
        copied: ["agents/foo.agent.md"],
        overwritten: ["instructions/bar.md"],
        skipped: [],
        conflicts: []
      }
    });

    expect(summary).toContain("EXECUCAO");
    expect(summary).toContain("/repo");
    expect(summary).toContain("Arquivos copiados");
    expect(summary).toContain("agents/foo.agent.md");
    expect(summary).toContain("Arquivos sobrescritos");
    expect(summary).toContain("instructions/bar.md");
    expect(summary).not.toContain("Arquivos ignorados"); // skipped vazio: painel omitido
    expect(summary).not.toContain("Conflitos detectados"); // conflicts vazio: painel omitido
  });

  it("renders dry-run titles and a panel for skipped/conflicting files", () => {
    const summary = buildSummary({
      dryRun: true,
      targetRoot: "/repo",
      selectedAssets: [],
      totalFilesResolved: 0,
      report: {
        copied: [],
        overwritten: [],
        skipped: ["agents/skip.agent.md"],
        conflicts: ["agents/conflict.agent.md"]
      }
    });

    expect(summary).toContain("DRY-RUN");
    expect(summary).toContain("Arquivos que seriam ignorados");
    expect(summary).toContain("agents/skip.agent.md");
    expect(summary).toContain("Conflitos detectados");
    expect(summary).toContain("agents/conflict.agent.md");
  });

  it("renders only the metrics panel when every file list is empty", () => {
    const summary = buildSummary({
      dryRun: false,
      targetRoot: "/repo",
      selectedAssets: [],
      totalFilesResolved: 0,
      report: { copied: [], overwritten: [], skipped: [], conflicts: [] }
    });

    expect(summary).toContain("Resumo");
    expect(summary.split("╭─").length - 1).toBe(1); // apenas um painel renderizado
  });
});
