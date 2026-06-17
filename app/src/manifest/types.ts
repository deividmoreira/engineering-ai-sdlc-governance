export interface AssetsManifest {
  version: string;
  assetGroups: Record<string, string[]>;
  presets: Record<string, string[]>;
}

export interface ManifestLoadResult {
  manifest: AssetsManifest;
  sourcePath: string;
}
