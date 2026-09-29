import { readFile } from "node:fs/promises";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { loadManifest } from "../src/manifest/loadManifest";
import { resolveSelection } from "../src/presets/resolveSelection";

const MANIFEST_PATH = path.resolve(__dirname, "..", "manifest", "assets-manifest.json");
const GITHUB_ROOT = path.resolve(__dirname, "..", "..", ".github");

// Agentes de gate/orquestracao do fluxo de desenvolvimento geral, intencionalmente
// fora do preset 'qa' (instalar via 'all'/'bankworks' quando o repo QA tambem
// precisar do gate de DoD completo). Documentado em docs/qa-workflow/README.md.
const CROSS_CUTTING_SDLC_AGENTS = new Set([
  "fiserv-dod",
  "fiserv-security",
  "fiserv-architect",
  "fiserv-reviewer",
  "fiserv-plan",
  "fiserv-release",
  "fiserv-logger"
]);

function extractHandoffAgents(agentFileContent: string): string[] {
  const handoffsBlockMatch = agentFileContent.match(/^handoffs:\n([\s\S]*?)\n---/m);
  if (!handoffsBlockMatch) {
    return [];
  }
  const agentLineMatches = handoffsBlockMatch[1].matchAll(/^\s*agent:\s*(\S+)/gm);
  return [...agentLineMatches].map((match) => match[1]);
}

describe("qa preset handoff closure", () => {
  it("every handoff target declared by a qa-preset agent is either in the preset or a documented cross-cutting SDLC agent", async () => {
    const { manifest } = await loadManifest(MANIFEST_PATH);
    const { selectedAssets, errors } = resolveSelection({
      manifest,
      presets: ["qa"],
      includes: [],
      excludes: []
    });

    expect(errors).toEqual([]);

    const selectedAgentSlugs = new Set(
      selectedAssets
        .filter((asset) => asset.startsWith("agents/") && asset.endsWith(".agent.md"))
        .map((asset) => path.basename(asset, ".agent.md"))
    );

    const missingHandoffTargets: string[] = [];

    for (const asset of selectedAssets) {
      if (!asset.startsWith("agents/") || !asset.endsWith(".agent.md")) {
        continue;
      }

      const content = await readFile(path.join(GITHUB_ROOT, asset), "utf8");
      const handoffAgents = extractHandoffAgents(content);

      for (const targetAgent of handoffAgents) {
        if (selectedAgentSlugs.has(targetAgent) || CROSS_CUTTING_SDLC_AGENTS.has(targetAgent)) {
          continue;
        }
        missingHandoffTargets.push(`${asset} -> ${targetAgent}`);
      }
    }

    expect(missingHandoffTargets).toEqual([]);
  });
});
