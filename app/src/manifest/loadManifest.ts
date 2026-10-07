import { readFile } from "node:fs/promises";
import path from "node:path";
import { normalizeRelativeAssetPath } from "../utils/path";
import type { AssetsManifest, ManifestLoadResult } from "./types";

function isStringArray(value: unknown): value is string[] {
  return Array.isArray(value) && value.every((item) => typeof item === "string");
}

function normalizeManifest(manifest: AssetsManifest): AssetsManifest {
  const normalizedAssetGroups: Record<string, string[]> = {};
  for (const [groupName, assets] of Object.entries(manifest.assetGroups)) {
    normalizedAssetGroups[groupName] = assets.map((asset) => normalizeRelativeAssetPath(asset));
  }

  const normalizedPresets: Record<string, string[]> = {};
  for (const [presetName, assets] of Object.entries(manifest.presets)) {
    normalizedPresets[presetName] = assets.map((asset) => normalizeRelativeAssetPath(asset));
  }

  let normalizedDependencies: Record<string, string[]> | undefined;
  if (manifest.dependencies) {
    normalizedDependencies = {};
    for (const [asset, requiredAssets] of Object.entries(manifest.dependencies)) {
      normalizedDependencies[normalizeRelativeAssetPath(asset)] = requiredAssets.map(
        (required) => normalizeRelativeAssetPath(required)
      );
    }
  }

  return {
    version: manifest.version,
    assetGroups: normalizedAssetGroups,
    presets: normalizedPresets,
    dependencies: normalizedDependencies
  };
}

export async function loadManifest(manifestPath: string): Promise<ManifestLoadResult> {
  const resolvedPath = path.resolve(manifestPath);
  const content = await readFile(resolvedPath, "utf8");
  const parsed: unknown = JSON.parse(content);

  if (typeof parsed !== "object" || parsed === null) {
    throw new Error("Manifesto invalido: estrutura raiz ausente.");
  }

  const candidate = parsed as Partial<AssetsManifest>;

  if (typeof candidate.version !== "string" || candidate.version.trim() === "") {
    throw new Error("Manifesto invalido: campo 'version' obrigatorio.");
  }

  if (typeof candidate.assetGroups !== "object" || candidate.assetGroups === null) {
    throw new Error("Manifesto invalido: campo 'assetGroups' obrigatorio.");
  }

  if (typeof candidate.presets !== "object" || candidate.presets === null) {
    throw new Error("Manifesto invalido: campo 'presets' obrigatorio.");
  }

  for (const [groupName, assets] of Object.entries(candidate.assetGroups)) {
    if (!isStringArray(assets)) {
      throw new Error(`Manifesto invalido: assetGroups.${groupName} deve ser lista de strings.`);
    }
  }

  for (const [presetName, assets] of Object.entries(candidate.presets)) {
    if (!isStringArray(assets)) {
      throw new Error(`Manifesto invalido: presets.${presetName} deve ser lista de strings.`);
    }
  }

  if (candidate.dependencies !== undefined) {
    if (typeof candidate.dependencies !== "object" || candidate.dependencies === null) {
      throw new Error("Manifesto invalido: campo 'dependencies', quando presente, deve ser um objeto.");
    }
    for (const [asset, requiredAssets] of Object.entries(candidate.dependencies)) {
      if (!isStringArray(requiredAssets)) {
        throw new Error(`Manifesto invalido: dependencies.${asset} deve ser lista de strings.`);
      }
    }
  }

  return {
    sourcePath: resolvedPath,
    manifest: normalizeManifest(candidate as AssetsManifest)
  };
}
