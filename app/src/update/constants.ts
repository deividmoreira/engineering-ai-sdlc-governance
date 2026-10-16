export const PACKAGE_NAME = "onefiserv-ai-flow";
// Nome do comando executavel exposto pelo bin (pode divergir do nome do pacote npm).
export const CLI_BIN_NAME = "1flow-sdlc";

// Repositorio Nexus de RELEASES (versoes estaveis publicadas) — nao o de snapshots.
// Trocado de "npm-br-gpd-acqu-prd-private-snapshots" porque versoes publicadas la
// nao apareciam para quem consultava/instalava a partir do repositorio de releases.
export const DEFAULT_REGISTRY_URL =
  "https://nexus-ci.onefiserv.net/repository/npm-br-gpd-acqu-prd-private-releases/";

export const REGISTRY_ENV_VAR = "ONEFISERV_AI_FLOW_REGISTRY";
export const NO_UPDATE_CHECK_ENV_VAR = "ONEFISERV_AI_FLOW_NO_UPDATE_CHECK";

export const UPDATE_CHECK_TTL_MS = 24 * 60 * 60 * 1000;
export const REGISTRY_FETCH_TIMEOUT_MS = 3000;

// Precedencia: flag explicita > variavel de ambiente > default hardcoded.
export function resolveRegistryUrl(flagValue: string | undefined): string {
  if (flagValue && flagValue.trim().length > 0) {
    return flagValue.trim();
  }

  const envValue = process.env[REGISTRY_ENV_VAR];
  if (envValue && envValue.trim().length > 0) {
    return envValue.trim();
  }

  return DEFAULT_REGISTRY_URL;
}
