import { readdir, readFile, stat } from "node:fs/promises";
import path from "node:path";
import { AGENT_REQUIRED_FIELDS, SKILL_REQUIRED_FIELDS, validateRequiredFields } from "./frontmatter";

export interface InvalidFile {
  file: string;
  missingFields: string[];
}

export interface GithubAssetsScanReport {
  agents: { total: number; invalid: InvalidFile[] };
  skills: { total: number; invalid: InvalidFile[]; missingSkillMd: string[] };
}

async function listDirNames(directory: string): Promise<string[]> {
  const entries = await readdir(directory, { withFileTypes: true }).catch(() => []);
  return entries.filter((entry) => entry.isDirectory()).map((entry) => entry.name);
}

async function listAgentFiles(agentsDir: string): Promise<string[]> {
  const entries = await readdir(agentsDir, { withFileTypes: true }).catch(() => []);
  return entries
    .filter((entry) => entry.isFile() && entry.name.endsWith(".agent.md"))
    .map((entry) => entry.name);
}

// Reutilizado pelo teste de contrato e pelo comando 'doctor': valida a estrutura minima
// (frontmatter com campos obrigatorios) dos agents/skills presentes em uma pasta .github.
export async function scanGithubAssets(githubRoot: string): Promise<GithubAssetsScanReport> {
  const agentsDir = path.join(githubRoot, "agents");
  const skillsDir = path.join(githubRoot, "skills");

  const agentFiles = await listAgentFiles(agentsDir);
  const invalidAgents: InvalidFile[] = [];

  for (const fileName of agentFiles) {
    const filePath = path.join(agentsDir, fileName);
    const content = await readFile(filePath, "utf8");
    const result = validateRequiredFields(content, AGENT_REQUIRED_FIELDS);
    if (!result.valid) {
      invalidAgents.push({ file: path.join("agents", fileName), missingFields: result.missingFields });
    }
  }

  const skillDirNames = await listDirNames(skillsDir);
  const invalidSkills: InvalidFile[] = [];
  const missingSkillMd: string[] = [];

  for (const dirName of skillDirNames) {
    const skillMdPath = path.join(skillsDir, dirName, "SKILL.md");
    const exists = await stat(skillMdPath).then(() => true).catch(() => false);

    if (!exists) {
      missingSkillMd.push(path.join("skills", dirName));
      continue;
    }

    const content = await readFile(skillMdPath, "utf8");
    const result = validateRequiredFields(content, SKILL_REQUIRED_FIELDS);
    if (!result.valid) {
      invalidSkills.push({
        file: path.join("skills", dirName, "SKILL.md"),
        missingFields: result.missingFields
      });
    }
  }

  return {
    agents: { total: agentFiles.length, invalid: invalidAgents },
    skills: { total: skillDirNames.length, invalid: invalidSkills, missingSkillMd }
  };
}
