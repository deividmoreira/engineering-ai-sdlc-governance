export interface AssetsManifest {
  version: string;
  assetGroups: Record<string, string[]>;
  presets: Record<string, string[]>;
  /**
   * Dependencias obrigatorias entre assets (ex: uma pasta de hook e seu registro JSON raiz,
   * consumido pelo editor para descobrir eventos como PreToolUse/Stop). Resolvidas em fechamento
   * transitivo por `resolveSelection` — qualquer asset presente na selecao final arrasta consigo
   * suas dependencias, mesmo que o preset nao as liste explicitamente. Opcional: ausencia de
   * entrada para um asset significa "sem dependencias declaradas".
   */
  dependencies?: Record<string, string[]>;
}

export interface ManifestLoadResult {
  manifest: AssetsManifest;
  sourcePath: string;
}
