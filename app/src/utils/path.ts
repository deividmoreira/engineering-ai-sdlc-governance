import path from "node:path";

export function normalizeRelativeAssetPath(input: string): string {
  const normalized = input.trim().replace(/\\/g, "/").replace(/^\.\/?/, "");
  const withoutGithubPrefix = normalized.replace(/^\.github\//, "").replace(/^\//, "");

  if (!withoutGithubPrefix) {
    throw new Error("Asset path vazio nao e permitido.");
  }

  const parsed = path.posix.normalize(withoutGithubPrefix);
  if (path.posix.isAbsolute(parsed) || parsed.startsWith("../") || parsed === "..") {
    throw new Error(`Asset path invalido: ${input}`);
  }

  return parsed;
}

export function toGithubDestinationRoot(targetRoot: string): string {
  return path.resolve(targetRoot, ".github");
}
