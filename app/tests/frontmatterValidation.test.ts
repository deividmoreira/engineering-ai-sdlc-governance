import path from "node:path";
import { describe, expect, it } from "vitest";
import { scanGithubAssets } from "../src/validation/scanGithubAssets";

const GITHUB_ROOT = path.resolve(__dirname, "..", "..", ".github");

describe("github assets frontmatter contract", () => {
  it("every .agent.md has the required frontmatter fields", async () => {
    const report = await scanGithubAssets(GITHUB_ROOT);

    expect(report.agents.total).toBeGreaterThan(0);
    expect(report.agents.invalid).toEqual([]);
  });

  it("every skill has a SKILL.md with the required frontmatter fields", async () => {
    const report = await scanGithubAssets(GITHUB_ROOT);

    expect(report.skills.total).toBeGreaterThan(0);
    expect(report.skills.missingSkillMd).toEqual([]);
    expect(report.skills.invalid).toEqual([]);
  });
});
