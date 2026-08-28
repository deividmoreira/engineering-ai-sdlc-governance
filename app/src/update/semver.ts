interface ParsedVersion {
  major: number;
  minor: number;
  patch: number;
}

function parseVersion(version: string): ParsedVersion | null {
  const match = /^(\d+)\.(\d+)\.(\d+)/.exec(version.trim());
  if (!match) {
    return null;
  }

  return {
    major: Number(match[1]),
    minor: Number(match[2]),
    patch: Number(match[3])
  };
}

// Entrada invalida em qualquer lado retorna false (fail-safe: nunca notifica por engano).
export function isNewerVersion(current: string, latest: string): boolean {
  const currentParsed = parseVersion(current);
  const latestParsed = parseVersion(latest);

  if (!currentParsed || !latestParsed) {
    return false;
  }

  if (latestParsed.major !== currentParsed.major) {
    return latestParsed.major > currentParsed.major;
  }

  if (latestParsed.minor !== currentParsed.minor) {
    return latestParsed.minor > currentParsed.minor;
  }

  return latestParsed.patch > currentParsed.patch;
}
