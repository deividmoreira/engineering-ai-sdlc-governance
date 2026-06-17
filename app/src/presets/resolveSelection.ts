import { normalizeRelativeAssetPath } from "../utils/path";
import type { AssetsManifest } from "../manifest/types";

export interface ResolveSelectionInput {
  manifest: AssetsManifest;
  presets: string[];
  includes: string[];
  excludes: string[];
}

export interface ResolveSelectionResult {
  selectedAssets: string[];
  errors: string[];
}

function shouldExclude(asset: string, exclusions: Set<string>): boolean {
  for (const exclusion of exclusions) {
    if (asset === exclusion || asset.startsWith(`${exclusion}/`)) {
      return true;
    }
  }
  return false;
}

export function resolveSelection(input: ResolveSelectionInput): ResolveSelectionResult {
  const errors: string[] = [];
  const selected = new Set<string>();

  for (const preset of input.presets) {
    const mapped = input.manifest.presets[preset];
    if (!mapped) {
      errors.push(`Preset inexistente: ${preset}`);
      continue;
    }
    for (const asset of mapped) {
      selected.add(asset);
    }
  }

  for (const include of input.includes) {
    try {
      selected.add(normalizeRelativeAssetPath(include));
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      errors.push(`Include invalido '${include}': ${message}`);
    }
  }

  const exclusions = new Set<string>();
  for (const exclude of input.excludes) {
    try {
      exclusions.add(normalizeRelativeAssetPath(exclude));
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      errors.push(`Exclude invalido '${exclude}': ${message}`);
    }
  }

  const finalAssets = [...selected].filter((asset) => !shouldExclude(asset, exclusions));
  finalAssets.sort((a, b) => a.localeCompare(b));

  return {
    selectedAssets: finalAssets,
    errors
  };
}
