import { readFile, stat } from "node:fs/promises";
import path from "node:path";
import { collectAssetFiles, type CollectedFile } from "../copy/collectFiles";
import type { AssetsManifest } from "../manifest/types";
import { resolveSelection } from "../presets/resolveSelection";
import { parseFrontmatter } from "../validation/frontmatter";

type ContextKind = "globalInstructions" | "scopedInstructions" | "agentBodies" | "skillMetadata";

interface ContextFile {
  path: string;
  kind: ContextKind;
  bytes: number;
}

interface PresetBudget {
  preset: string;
  bytes: Record<ContextKind, number>;
  files: ContextFile[];
}

interface ContextBudgetReport {
  unit: "utf8-bytes";
  workspaceAgentsBytes?: number | null;
  presets: PresetBudget[];
}

interface ContextBudgetOptions {
  manifest: AssetsManifest;
  sourceGithubRoot: string;
  workspaceRoot?: string;
  presets: string[];
  includes: string[];
  excludes: string[];
}

async function measureFile(file: CollectedFile): Promise<ContextFile | null> {
  const asset = file.relativeAssetPath;
  const result = (kind: ContextKind, bytes: number): ContextFile => ({
    path: `.github/${asset}`, kind, bytes
  });

  if (asset === "copilot-instructions.md") {
    return result("globalInstructions", (await stat(file.sourceAbsolutePath)).size);
  }
  if (asset === "AGENTS.md" || asset.endsWith("/AGENTS.md")) {
    return result("scopedInstructions", (await stat(file.sourceAbsolutePath)).size);
  }

  const instruction = asset.startsWith("instructions/") && asset.endsWith(".instructions.md");
  const agent = asset.startsWith("agents/") && asset.endsWith(".agent.md");
  const skill = /^skills\/[^/]+\/SKILL\.md$/.test(asset);
  if (!instruction && !agent && !skill) {
    return null;
  }

  const content = await readFile(file.sourceAbsolutePath);
  const parsed = parseFrontmatter(content.toString("utf8"));
  if (instruction) {
    const applyTo = parsed?.data.applyTo;
    const global = typeof applyTo === "string" && applyTo.split(",").some((glob) => glob.trim() === "**");
    return result(global ? "globalInstructions" : "scopedInstructions", content.length);
  }
  if (!parsed) {
    throw new Error(`Frontmatter ausente ou invalido em .github/${asset}`);
  }
  if (agent) {
    return result("agentBodies", Buffer.byteLength(parsed.body, "utf8"));
  }

  const { name, description } = parsed.data;
  if (typeof name !== "string" || !name.trim() || typeof description !== "string" || !description.trim()) {
    throw new Error(`Skill sem nome ou descricao em .github/${asset}`);
  }
  return result("skillMetadata", Buffer.byteLength(name, "utf8") + Buffer.byteLength(description, "utf8"));
}

async function measureWorkspaceAgents(workspaceRoot: string): Promise<number | null> {
  const root = await stat(workspaceRoot);
  if (!root.isDirectory()) {
    throw new Error(`Workspace invalido: ${workspaceRoot}`);
  }
  try {
    const file = await stat(path.join(workspaceRoot, "AGENTS.md"));
    return file.isFile() ? file.size : null;
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === "ENOENT") {
      return null;
    }
    throw error;
  }
}

export async function measureContextBudget(options: ContextBudgetOptions): Promise<ContextBudgetReport> {
  const presets = options.presets.length ? [...new Set(options.presets)] : Object.keys(options.manifest.presets).sort();
  const report: ContextBudgetReport = { unit: "utf8-bytes", presets: [] };
  if (options.workspaceRoot) {
    report.workspaceAgentsBytes = await measureWorkspaceAgents(options.workspaceRoot);
  }

  for (const preset of presets) {
    const { selectedAssets, errors } = resolveSelection({ ...options, presets: [preset] });
    if (errors.length > 0) {
      throw new Error(`Falha ao resolver preset '${preset}':\n- ${errors.join("\n- ")}`);
    }

    const selectedFiles = await collectAssetFiles(options.sourceGithubRoot, selectedAssets);
    const files: ContextFile[] = [];
    const bytes: PresetBudget["bytes"] = { globalInstructions: 0, scopedInstructions: 0, agentBodies: 0, skillMetadata: 0 };
    for (const file of selectedFiles) {
      const measured = await measureFile(file);
      if (measured) {
        files.push(measured);
        bytes[measured.kind] += measured.bytes;
      }
    }
    report.presets.push({ preset, bytes, files });
  }
  return report;
}

export function formatContextBudget(report: ContextBudgetReport): string {
  const lines = ["Inventario de contexto (bytes UTF-8 de assets, por preset)"];
  if (report.workspaceAgentsBytes !== undefined) {
    lines.push(`AGENTS.md raiz do workspace: ${report.workspaceAgentsBytes ?? "ausente"}`);
  }
  for (const { preset, bytes } of report.presets) {
    lines.push(`- ${preset}: instrucoes globais ${bytes.globalInstructions}, instrucoes por escopo ${bytes.scopedInstructions}, corpos de agentes ${bytes.agentBodies}, metadados de skills ${bytes.skillMetadata}`);
  }
  lines.push("Use --json para ver a medicao por arquivo. O inventario nao mede tokens nem o contexto carregado pelo Copilot.");
  return lines.join("\n");
}
