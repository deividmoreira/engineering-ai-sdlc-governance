import { fetchLatestVersionViaNpmView } from "./npmViewClient";
import { fetchLatestVersion } from "./registryClient";

// Estrategia em duas camadas (padrao adotado do ai-sdlc-cli): tenta HTTP direto primeiro
// (rapido, sem depender do npm instalado); se falhar (ex: 401 em registry autenticado),
// cai para 'npm view', que resolve auth via .npmrc automaticamente.
export async function resolveLatestVersion(
  registryUrl: string,
  packageName: string,
  timeoutMs: number
): Promise<string | null> {
  const direct = await fetchLatestVersion(registryUrl, packageName, timeoutMs);
  if (direct) {
    return direct;
  }

  return fetchLatestVersionViaNpmView(packageName, registryUrl, timeoutMs);
}
