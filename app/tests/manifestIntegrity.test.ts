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

      const selectedHookFolders = selectedAssets.filter((asset) => /^hooks\/[^./]+$/.test(asset));
      for (const hookFolder of selectedHookFolders) {
        expect(
          selectedAssets,
          `preset '${presetName}' selects '${hookFolder}' but is missing its root registry '${hookFolder}.json'`
        ).toContain(`${hookFolder}.json`);
      }
    }
  });
});
