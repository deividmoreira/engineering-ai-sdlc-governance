import { readdir, readFile, stat } from "node:fs/promises";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { loadManifest } from "../src/manifest/loadManifest";
import { resolveSelection } from "../src/presets/resolveSelection";

const MANIFEST_PATH = path.resolve(__dirname, "..", "manifest", "assets-manifest.json");
const GITHUB_ROOT = path.resolve(__dirname, "..", "..", ".github");

async function assetExists(assetRelativePath: string): Promise<boolean> {
  const absolutePath = path.join(GITHUB_ROOT, assetRelativePath);
  const metadata = await stat(absolutePath).catch(() => null);
  return metadata !== null;
}

async function collectMarkdownFiles(dir: string): Promise<string[]> {
  const entries = await readdir(dir, { withFileTypes: true }).catch(() => []);
  const out: string[] = [];
  for (const entry of entries) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      out.push(...(await collectMarkdownFiles(full)));
    } else if (entry.isFile() && full.endsWith(".md")) {
      out.push(full);
    }
  }
  return out;
}

/**
 * Deriva a chave de asset (no mesmo formato usado em manifest.dependencies) a partir do
 * caminho absoluto de um arquivo .md sob .github/agents ou .github/skills. Ex.:
 * '.github/agents/fiserv-dod.agent.md' -> 'agents/fiserv-dod.agent.md';
 * '.github/skills/task-context-discovery/SKILL.md' -> 'skills/task-context-discovery'.
 */
function deriveReferencingAssetKey(absoluteMarkdownPath: string): string | null {
  const relative = path.relative(GITHUB_ROOT, absoluteMarkdownPath).replace(/\\/g, "/");
  const agentsMatch = relative.match(/^agents\/(.+\.agent\.md)$/);
  if (agentsMatch) {
    return `agents/${agentsMatch[1]}`;
  }
  const skillsMatch = relative.match(/^skills\/([^/]+)\//);
  if (skillsMatch) {
    return `skills/${skillsMatch[1]}`;
  }
  return null;
}

describe("manifest integrity", () => {
  it("every assetGroups entry exists under .github", async () => {
    const { manifest } = await loadManifest(MANIFEST_PATH);
    const missing: string[] = [];

    for (const [groupName, assets] of Object.entries(manifest.assetGroups)) {
      for (const asset of assets) {
        if (!(await assetExists(asset))) {
          missing.push(`assetGroups.${groupName} -> ${asset}`);
        }
      }
    }

    expect(missing).toEqual([]);
  });

  it("every preset entry exists under .github", async () => {
    const { manifest } = await loadManifest(MANIFEST_PATH);
    const missing: string[] = [];

    for (const [presetName, assets] of Object.entries(manifest.presets)) {
      for (const asset of assets) {
        if (!(await assetExists(asset))) {
          missing.push(`presets.${presetName} -> ${asset}`);
        }
      }
    }

    expect(missing).toEqual([]);
  });

  it("every dependencies entry (key and declared dependencies) exists under .github", async () => {
    const { manifest } = await loadManifest(MANIFEST_PATH);
    const missing: string[] = [];

    for (const [asset, requiredAssets] of Object.entries(manifest.dependencies ?? {})) {
      if (!(await assetExists(asset))) {
        missing.push(`dependencies key -> ${asset}`);
      }
      for (const required of requiredAssets) {
        if (!(await assetExists(required))) {
          missing.push(`dependencies.${asset} -> ${required}`);
        }
      }
    }

    expect(missing).toEqual([]);
  });

  it("resolving each selective preset always pulls in every hooks/*.json registry required by a selected hook folder", async () => {
    const { manifest } = await loadManifest(MANIFEST_PATH);
    const selectivePresets = Object.keys(manifest.presets).filter(
      (presetName) => !["all", "governance-maintainer"].includes(presetName)
    );

    for (const presetName of selectivePresets) {
      const { selectedAssets, errors } = resolveSelection({
        manifest,
        presets: [presetName],
        includes: [],
        excludes: []
      });

      expect(errors, `preset '${presetName}' should resolve without errors`).toEqual([]);

      // "hooks/usage-telemetry" e um hook de Git puro (wired via dependencies ->
      // pre-commit-dispatcher.sh), nao um agent hook do VS Code — nao segue a convencao
      // <nome>.json usada pelos demais (coverage-guard.json, dod-gate.json, lint-guard.json etc.).
      // "hooks/lib" e "hooks/json-normalize" sao bibliotecas/scripts de suporte
      // compartilhados (portabilidade Windows e normalizacao de JSON do
      // DoD/telemetria — ver docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md),
      // sem registro de agent hook proprio.
      const HOOK_FOLDERS_WITHOUT_OWN_REGISTRY = ["hooks/usage-telemetry", "hooks/lib", "hooks/json-normalize"];
      const selectedHookFolders = selectedAssets.filter(
        (asset) => /^hooks\/[^./]+$/.test(asset) && !HOOK_FOLDERS_WITHOUT_OWN_REGISTRY.includes(asset)
      );
      for (const hookFolder of selectedHookFolders) {
        expect(
          selectedAssets,
          `preset '${presetName}' selects '${hookFolder}' but is missing its root registry '${hookFolder}.json'`
        ).toContain(`${hookFolder}.json`);
      }
    }
  });

  it("every selective preset that explicitly lists hooks/usage-telemetry also resolves the pre-commit dispatcher and the usage-telemetry shim", async () => {
    const { manifest } = await loadManifest(MANIFEST_PATH);
    const selectivePresets = Object.keys(manifest.presets).filter(
      (presetName) => !["all", "governance-maintainer"].includes(presetName)
    );

    for (const presetName of selectivePresets) {
      const assets = manifest.presets[presetName];
      const promisesTelemetry = assets.some(
        (asset) => asset === "hooks/usage-telemetry" || asset.startsWith("hooks/usage-telemetry/")
      );
      if (!promisesTelemetry) {
        continue;
      }

      const { selectedAssets, errors } = resolveSelection({
        manifest,
        presets: [presetName],
        includes: [],
        excludes: []
      });

      expect(errors, `preset '${presetName}' should resolve without errors`).toEqual([]);
      // resolveSelection trabalha com tokens de preset, nao com a arvore de arquivos expandida
      // (essa expansao e feita depois por collectAssetFiles) — por isso validamos a pasta
      // inteira do coletor (token "hooks/usage-telemetry") mais os dois arquivos individuais
      // que vivem FORA dela (dispatcher e shim), que sao os que realmente fecham a cadeia.
      expect(
        selectedAssets,
        `preset '${presetName}' promises usage telemetry but is missing the hooks/usage-telemetry folder (collector/aggregator)`
      ).toContain("hooks/usage-telemetry");
      expect(
        selectedAssets,
        `preset '${presetName}' promises usage telemetry but is missing the pre-commit dispatcher`
      ).toContain("hooks/pre-commit-dispatcher.sh");
      expect(
        selectedAssets,
        `preset '${presetName}' promises usage telemetry but is missing the usage-telemetry pre-commit shim`
      ).toContain("hooks/pre-commit.d/10-usage-telemetry.sh");
      expect(
        await assetExists("hooks/usage-telemetry/install.sh"),
        "hooks/usage-telemetry/install.sh deveria existir no .github de origem"
      ).toBe(true);
      expect(
        await assetExists("hooks/usage-telemetry/aggregate.sh"),
        "hooks/usage-telemetry/aggregate.sh deveria existir no .github de origem"
      ).toBe(true);
    }
  });

  it("every selective preset that selects a PreToolUse advisory guard also resolves the shared pre-tool-use dispatcher", async () => {
    const { manifest } = await loadManifest(MANIFEST_PATH);
    const selectivePresets = Object.keys(manifest.presets).filter(
      (presetName) => !["all", "governance-maintainer"].includes(presetName)
    );
    // Guards consultivos cujo PreToolUse foi consolidado no dispatcher unico (evita 1
    // processo/janela por guard a cada edicao de arquivo). "instructions-guard" fica de
    // fora de proposito: emite decisao de bloqueio (deny) via JSON, nao um banner
    // consultivo, e continua com registro PreToolUse proprio.
    const advisoryGuardFolders = [
      "hooks/api-docs-guard",
      "hooks/code-review-guard",
      "hooks/coverage-guard",
      "hooks/governance-guard",
      "hooks/lint-guard",
      "hooks/logging-guard",
      "hooks/resilience-guard"
    ];

    for (const presetName of selectivePresets) {
      const assets = manifest.presets[presetName];
      const selectsAdvisoryGuard = assets.some((asset) => advisoryGuardFolders.includes(asset));
      if (!selectsAdvisoryGuard) {
        continue;
      }

      const { selectedAssets, errors } = resolveSelection({
        manifest,
        presets: [presetName],
        includes: [],
        excludes: []
      });

      expect(errors, `preset '${presetName}' should resolve without errors`).toEqual([]);
      expect(
        selectedAssets,
        `preset '${presetName}' selects an advisory guard but is missing the pre-tool-use dispatcher registry`
      ).toContain("hooks/pre-tool-use-guard-dispatcher.json");
      expect(
        selectedAssets,
        `preset '${presetName}' selects an advisory guard but is missing the pre-tool-use dispatcher script`
      ).toContain("hooks/pre-tool-use-guard-dispatcher.sh");
    }
  });

  it("preset 'all' resolves the templates group (dod + checkpoint)", async () => {
    const { manifest } = await loadManifest(MANIFEST_PATH);
    const { selectedAssets, errors } = resolveSelection({
      manifest,
      presets: ["all"],
      includes: [],
      excludes: []
    });

    expect(errors).toEqual([]);
    expect(selectedAssets).toContain("templates");
    expect(selectedAssets).toContain("1flow-version");
  });

  it("every selective preset includes 1flow-version so consumers always receive the framework version file", async () => {
    const { manifest } = await loadManifest(MANIFEST_PATH);
    const selectivePresets = Object.keys(manifest.presets).filter(
      (presetName) => !["all", "governance-maintainer"].includes(presetName)
    );

    expect(selectivePresets.length).toBeGreaterThan(0);

    for (const presetName of selectivePresets) {
      const { selectedAssets, errors } = resolveSelection({
        manifest,
        presets: [presetName],
        includes: [],
        excludes: []
      });

      expect(errors, `preset '${presetName}' should resolve without errors`).toEqual([]);
      expect(
        selectedAssets,
        `preset '${presetName}' should include 1flow-version`
      ).toContain("1flow-version");
    }
  });

  it("every selective preset that lists agents/fiserv-dod.agent.md resolves its required templates via dependencies", async () => {
    const { manifest } = await loadManifest(MANIFEST_PATH);
    const selectivePresets = Object.keys(manifest.presets).filter(
      (presetName) => presetName !== "all" && manifest.presets[presetName].includes("agents/fiserv-dod.agent.md")
    );

    expect(selectivePresets.length).toBeGreaterThan(0);

    for (const presetName of selectivePresets) {
      const { selectedAssets, errors } = resolveSelection({
        manifest,
        presets: [presetName],
        includes: [],
        excludes: []
      });

      expect(errors, `preset '${presetName}' should resolve without errors`).toEqual([]);
      expect(
        selectedAssets,
        `preset '${presetName}' selects fiserv-dod but is missing the DoD JSON template`
      ).toContain("templates/dod/fiserv-dod-report.template.json");
      expect(
        selectedAssets,
        `preset '${presetName}' selects fiserv-dod but is missing the checkpoint template`
      ).toContain("templates/checkpoint/task-checkpoint.template.md");
    }
  });

  it("a preset without agents/skills that depend on templates does not pull them in", async () => {
    const { manifest } = await loadManifest(MANIFEST_PATH);
    const { selectedAssets, errors } = resolveSelection({
      manifest,
      presets: ["zephyr-qtest-migration"],
      includes: [],
      excludes: []
    });

    expect(errors).toEqual([]);
    expect(selectedAssets.some((asset) => asset.startsWith("templates/"))).toBe(false);
  });

  it("every '.github/templates/...' reference inside agents/skills exists and is declared as a dependency of the referencing asset", async () => {
    const { manifest } = await loadManifest(MANIFEST_PATH);
    const dependencies = manifest.dependencies ?? {};
    const markdownFiles = [
      ...(await collectMarkdownFiles(path.join(GITHUB_ROOT, "agents"))),
      ...(await collectMarkdownFiles(path.join(GITHUB_ROOT, "skills")))
    ];

    const problems: string[] = [];

    for (const markdownFile of markdownFiles) {
      const content = await readFile(markdownFile, "utf8");
      const matches = content.match(/\.github\/templates\/[A-Za-z0-9_\-./]+/g) ?? [];
      if (matches.length === 0) {
        continue;
      }

      const referencingAssetKey = deriveReferencingAssetKey(markdownFile);
      const relativeMarkdownPath = path.relative(GITHUB_ROOT, markdownFile).replace(/\\/g, "/");

      for (const match of new Set(matches)) {
        const templateRelativePath = match.replace(/^\.github\//, "");

        if (!(await assetExists(templateRelativePath))) {
          problems.push(`${relativeMarkdownPath} referencia '${match}' mas o arquivo nao existe sob .github`);
          continue;
        }

        if (!referencingAssetKey) {
          problems.push(`${relativeMarkdownPath} referencia '${match}' mas nao foi possivel derivar sua chave de asset`);
          continue;
        }

        const declaredDependencies = dependencies[referencingAssetKey] ?? [];
        if (!declaredDependencies.includes(templateRelativePath)) {
          problems.push(
            `${relativeMarkdownPath} referencia '${match}' mas 'dependencies.${referencingAssetKey}' nao declara '${templateRelativePath}'`
          );
        }
      }
    }

    expect(problems).toEqual([]);
  });
});

