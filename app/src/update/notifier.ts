import {
  CLI_BIN_NAME,
  NO_UPDATE_CHECK_ENV_VAR,
  PACKAGE_NAME,
  REGISTRY_FETCH_TIMEOUT_MS,
  UPDATE_CHECK_TTL_MS,
  resolveRegistryUrl
} from "./constants";
import { isNewerVersion } from "./semver";
import { isCacheExpired, readVersionCache, writeVersionCache } from "./versionCache";
import { resolveLatestVersion } from "./versionResolver";

export function buildUpdateBanner(currentVersion: string, latestVersion: string | null): string | null {
  if (!latestVersion || !isNewerVersion(currentVersion, latestVersion)) {
    return null;
  }

  return [
    "",
    `Nova versao disponivel: ${PACKAGE_NAME} ${latestVersion} (atual: ${currentVersion})`,
    `Execute: ${CLI_BIN_NAME} update`,
    "Se um agente de IA estiver executando este comando, peca aprovacao explicita do usuario antes de rodar --yes."
  ].join("\n");
}

// Ponto unico chamado pelo CLI: sempre fail-open, nunca lanca nem atrasa o comando principal.
export async function checkForUpdateNotification(currentVersion: string): Promise<string | null> {
  if (process.env[NO_UPDATE_CHECK_ENV_VAR] === "1") {
    return null;
  }

  try {
    const now = Date.now();
    const cached = await readVersionCache();
    let latestVersion = cached?.latestVersion ?? null;

    if (!cached || isCacheExpired(cached, UPDATE_CHECK_TTL_MS, now)) {
      const registryUrl = resolveRegistryUrl(undefined);
      const fetched = await resolveLatestVersion(registryUrl, PACKAGE_NAME, REGISTRY_FETCH_TIMEOUT_MS);

      if (fetched) {
        latestVersion = fetched;
        await writeVersionCache({ lastCheckedAt: now, latestVersion: fetched });
      } else if (!cached) {
        return null;
      }
    }

    return buildUpdateBanner(currentVersion, latestVersion);
  } catch {
    return null;
  }
}
