import { stat } from "node:fs/promises";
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
      const selectedHookFolders = selectedAssets.filter(
        (asset) => /^hooks\/[^./]+$/.test(asset) && asset !== "hooks/usage-telemetry"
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
});

