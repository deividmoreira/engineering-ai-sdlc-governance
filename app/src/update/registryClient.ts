import {
  buildCorporateTrustStore,
  createCorporateTransport,
  isTlsTrustError,
  type CorporateHttpResponse
} from "../utils/corporateTlsTransport";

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

function extractLatestVersion(payload: NpmPackument): string | null {
  const latest = payload["dist-tags"]?.latest;
  return typeof latest === "string" && latest.trim().length > 0 ? latest.trim() : null;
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

  const requestInit = {
    headers: { Accept: "application/vnd.npm.install-v1+json" },
    signal: AbortSignal.timeout(timeoutMs)
  };

  try {
    const response = await fetch(targetUrl, requestInit);
    if (!response.ok) {
      return null;
    }
    return extractLatestVersion((await response.json()) as NpmPackument);
  } catch (error) {
    // Registry hospedado na mesma infraestrutura corporativa do fiserv-core-jira pode sofrer o
    // mesmo problema de PKI interna nao reconhecida pelo bundle de CAs publicas do Node. Em vez
    // de desistir, tenta uma vez com o trust store corporativo antes de cair no fallback 'npm view'.
    if (!isTlsTrustError(error)) {
      return null;
    }

    try {
      const response: CorporateHttpResponse = await createCorporateTransport(buildCorporateTrustStore())(
        targetUrl,
        requestInit
      );
      if (!response.ok) {
        return null;
      }
      return extractLatestVersion((await response.json()) as NpmPackument);
    } catch {
      return null;
    }
  }
}
