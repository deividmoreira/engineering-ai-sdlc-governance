import {
  NO_UPDATE_CHECK_ENV_VAR,
  PACKAGE_NAME,
  REGISTRY_FETCH_TIMEOUT_MS,
  UPDATE_CHECK_TTL_MS,
  resolveRegistryUrl
} from "./constants";
import { fetchLatestVersion } from "./registryClient";
import { isNewerVersion } from "./semver";
import { isCacheExpired, readVersionCache, writeVersionCache } from "./versionCache";

export function buildUpdateBanner(currentVersion: string, latestVersion: string | null): string | null {
  if (!latestVersion || !isNewerVersion(currentVersion, latestVersion)) {
    return null;
  }

  return [
    "",
    `Nova versao disponivel: ${PACKAGE_NAME} ${latestVersion} (atual: ${currentVersion})`,
    "Execute: onefiserv-ai-flow update"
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
      const fetched = await fetchLatestVersion(registryUrl, PACKAGE_NAME, REGISTRY_FETCH_TIMEOUT_MS);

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
