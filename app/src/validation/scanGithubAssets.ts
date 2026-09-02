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
  hooks: { total: number };
  instructions: { total: number };
  templates: { total: number };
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

async function countFiles(directory: string): Promise<number> {
  const entries = await readdir(directory, { withFileTypes: true }).catch(() => []);
  let total = entries.filter((entry) => entry.isFile()).length;

  for (const entry of entries.filter((item) => item.isDirectory())) {
    total += await countFiles(path.join(directory, entry.name));
  }

  return total;
}

// Reutilizado pelo teste de contrato e pelo comando 'doctor': valida a estrutura minima
// (frontmatter com campos obrigatorios) dos agents/skills presentes em uma pasta .github.
export async function scanGithubAssets(githubRoot: string): Promise<GithubAssetsScanReport> {
  const agentsDir = path.join(githubRoot, "agents");
  const skillsDir = path.join(githubRoot, "skills");
  const hooksDir = path.join(githubRoot, "hooks");
  const instructionsDir = path.join(githubRoot, "instructions");
  const templatesDir = path.join(path.dirname(githubRoot), "templates");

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
    skills: { total: skillDirNames.length, invalid: invalidSkills, missingSkillMd },
    hooks: { total: await countFiles(hooksDir) },
    instructions: { total: await countFiles(instructionsDir) },
    templates: { total: await countFiles(templatesDir) }
  };
}
