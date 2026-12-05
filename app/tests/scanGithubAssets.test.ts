import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { scanGithubAssets } from "../src/validation/scanGithubAssets";

const tempRoots: string[] = [];

async function createGithubRoot(): Promise<string> {
  const directory = await mkdtemp(path.join(os.tmpdir(), "scan-github-assets-"));
  tempRoots.push(directory);
  const githubRoot = path.join(directory, ".github");
  await mkdir(githubRoot, { recursive: true });
  return githubRoot;
}

async function writeFixture(filePath: string, content: string): Promise<void> {
  await mkdir(path.dirname(filePath), { recursive: true });
  await writeFile(filePath, content, "utf8");
}

const VALID_FRONTMATTER = "---\nname: x\ndescription: y\n---\n";

afterEach(async () => {
  await Promise.all(tempRoots.splice(0).map((dir) => rm(dir, { recursive: true, force: true })));
});

describe("scanGithubAssets", () => {
  it("reports zero totals when asset directories are absent", async () => {
    const githubRoot = await createGithubRoot();

    const report = await scanGithubAssets(githubRoot);

    expect(report.agents).toEqual({ total: 0, invalid: [] });
    expect(report.skills).toEqual({ total: 0, invalid: [], missingSkillMd: [] });
    expect(report.hooks).toEqual({ total: 0 });
    expect(report.instructions).toEqual({ total: 0 });
    expect(report.templates).toEqual({ total: 0 });
  });

  it("counts valid agents and skills without flagging them", async () => {
    const githubRoot = await createGithubRoot();
    await writeFixture(path.join(githubRoot, "agents", "foo.agent.md"), VALID_FRONTMATTER);
    await writeFixture(path.join(githubRoot, "skills", "bar", "SKILL.md"), VALID_FRONTMATTER);

    const report = await scanGithubAssets(githubRoot);

    expect(report.agents.total).toBe(1);
    expect(report.agents.invalid).toEqual([]);
    expect(report.skills.total).toBe(1);
    expect(report.skills.invalid).toEqual([]);
    expect(report.skills.missingSkillMd).toEqual([]);
  });

  it("counts hooks, instructions, and templates", async () => {
    const githubRoot = await createGithubRoot();
    await writeFixture(path.join(githubRoot, "hooks", "governance-guard.sh"), "#!/bin/sh\n");
    await writeFixture(path.join(githubRoot, "instructions", "quality.instructions.md"), "quality\n");
    await writeFixture(path.join(path.dirname(githubRoot), "templates", "plan-template.md"), "plan\n");

    const report = await scanGithubAssets(githubRoot);

    expect(report.hooks.total).toBe(1);
    expect(report.instructions.total).toBe(1);
    expect(report.templates.total).toBe(1);
  });

  it("flags an agent missing required frontmatter fields", async () => {
    const githubRoot = await createGithubRoot();
    await writeFixture(path.join(githubRoot, "agents", "broken.agent.md"), "---\nname: x\n---\n");

    const report = await scanGithubAssets(githubRoot);

    expect(report.agents.invalid).toEqual([
      { file: path.join("agents", "broken.agent.md"), missingFields: ["description"] }
    ]);
  });

  it("flags a skill folder without SKILL.md", async () => {
    const githubRoot = await createGithubRoot();
    await mkdir(path.join(githubRoot, "skills", "empty-skill"), { recursive: true });

    const report = await scanGithubAssets(githubRoot);

    expect(report.skills.missingSkillMd).toEqual([path.join("skills", "empty-skill")]);
  });

  it("flags a SKILL.md missing required frontmatter fields", async () => {
    const githubRoot = await createGithubRoot();
    await writeFixture(path.join(githubRoot, "skills", "bad-skill", "SKILL.md"), "no frontmatter");

    const report = await scanGithubAssets(githubRoot);

    expect(report.skills.invalid).toHaveLength(1);
    expect(report.skills.invalid[0]?.file).toBe(path.join("skills", "bad-skill", "SKILL.md"));
  });

  it("ignores files that are not .agent.md inside agents/", async () => {
    const githubRoot = await createGithubRoot();
    await writeFixture(path.join(githubRoot, "agents", "README.md"), "not an agent");

    const report = await scanGithubAssets(githubRoot);

    expect(report.agents.total).toBe(0);
  });
});
