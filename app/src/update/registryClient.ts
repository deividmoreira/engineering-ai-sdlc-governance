interface NpmPackument {
  "dist-tags"?: {
    latest?: unknown;
  };
}

function buildPackageUrl(registryUrl: string, packageName: string): URL | null {
  try {
    const base = registryUrl.endsWith("/") ? registryUrl : `${registryUrl}/`;
    const url = new URL(packageName, base);

    if (url.protocol !== "http:" && url.protocol !== "https:") {
      return null;
    }

    return url;
  } catch {
    return null;
  }
}

// Consulta o registry por 'dist-tags.latest'. Fail-open: qualquer falha retorna null, nunca lanca.
export async function fetchLatestVersion(
  registryUrl: string,
  packageName: string,
  timeoutMs: number
): Promise<string | null> {
  const targetUrl = buildPackageUrl(registryUrl, packageName);
  if (!targetUrl) {
    return null;
  }

  try {
    const response = await fetch(targetUrl, {
      headers: { Accept: "application/vnd.npm.install-v1+json" },
      signal: AbortSignal.timeout(timeoutMs)
    });

    if (!response.ok) {
      return null;
    }

    const payload = (await response.json()) as NpmPackument;
    const latest = payload["dist-tags"]?.latest;

    return typeof latest === "string" && latest.trim().length > 0 ? latest.trim() : null;
  } catch {
    return null;
  }
}
