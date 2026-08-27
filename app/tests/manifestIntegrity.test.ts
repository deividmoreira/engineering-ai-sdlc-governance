import { stat } from "node:fs/promises";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { loadManifest } from "../src/manifest/loadManifest";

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
});
