import { mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { loadManifest } from "../src/manifest/loadManifest";

const tempFiles: string[] = [];

async function writeManifestFixture(content: unknown): Promise<string> {
  const directory = await mkdtemp(path.join(os.tmpdir(), "load-manifest-"));
  const filePath = path.join(directory, "assets-manifest.json");
  await writeFile(filePath, JSON.stringify(content), "utf8");
  tempFiles.push(directory);
  return filePath;
}

afterEach(async () => {
  await Promise.all(tempFiles.splice(0).map((dir) => rm(dir, { recursive: true, force: true })));
});

const BASE_MANIFEST = {
  version: "1.0.0",
  assetGroups: { agents: ["agents"] },
  presets: { all: ["agents"] }
};

describe("loadManifest dependencies validation", () => {
  it("accepts a manifest without a dependencies field", async () => {
    const manifestPath = await writeManifestFixture(BASE_MANIFEST);

    const { manifest } = await loadManifest(manifestPath);

    expect(manifest.dependencies).toBeUndefined();
  });

  it("normalizes a well-formed dependencies map", async () => {
    const manifestPath = await writeManifestFixture({
      ...BASE_MANIFEST,
      dependencies: { "agents/foo.agent.md": ["agents/foo.json"] }
    });

    const { manifest } = await loadManifest(manifestPath);

    expect(manifest.dependencies).toEqual({ "agents/foo.agent.md": ["agents/foo.json"] });
  });

  it("rejects a dependencies field that is not an object", async () => {
    const manifestPath = await writeManifestFixture({
      ...BASE_MANIFEST,
      dependencies: "not-an-object"
    });

    await expect(loadManifest(manifestPath)).rejects.toThrow(
      "Manifesto invalido: campo 'dependencies', quando presente, deve ser um objeto."
    );
  });

  it("rejects a dependencies field that is an array (fails per-entry validation, not the object check)", async () => {
    const manifestPath = await writeManifestFixture({
      ...BASE_MANIFEST,
      dependencies: ["agents/foo.agent.md"]
    });

    // Arrays pass typeof === "object", so this is caught by the per-entry
    // string-array check (numeric index key), not the top-level object check.
    await expect(loadManifest(manifestPath)).rejects.toThrow(
      "Manifesto invalido: dependencies.0 deve ser lista de strings."
    );
  });

  it("rejects a dependencies entry whose value is not a string array", async () => {
    const manifestPath = await writeManifestFixture({
      ...BASE_MANIFEST,
      dependencies: { "agents/foo.agent.md": "agents/foo.json" }
    });

    await expect(loadManifest(manifestPath)).rejects.toThrow(
      "Manifesto invalido: dependencies.agents/foo.agent.md deve ser lista de strings."
    );
  });

  it("rejects a dependencies entry whose array contains a non-string item", async () => {
    const manifestPath = await writeManifestFixture({
      ...BASE_MANIFEST,
      dependencies: { "agents/foo.agent.md": ["agents/foo.json", 42] }
    });

    await expect(loadManifest(manifestPath)).rejects.toThrow(
      "Manifesto invalido: dependencies.agents/foo.agent.md deve ser lista de strings."
    );
  });
});
