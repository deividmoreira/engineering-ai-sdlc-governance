import { readdir, stat } from "node:fs/promises";
import path from "node:path";

export interface CollectedFile {
  sourceAbsolutePath: string;
  relativeAssetPath: string;
}

async function collectDirectoryFiles(
  sourceGithubRoot: string,
  currentDirectory: string,
  output: CollectedFile[]
): Promise<void> {
  const children = await readdir(currentDirectory, { withFileTypes: true });
  for (const child of children) {
    const absolutePath = path.join(currentDirectory, child.name);
    if (child.isDirectory()) {
      await collectDirectoryFiles(sourceGithubRoot, absolutePath, output);
      continue;
    }
    if (!child.isFile()) {
      continue;
    }

    const relativePath = path.relative(sourceGithubRoot, absolutePath).replace(/\\/g, "/");
    output.push({
      sourceAbsolutePath: absolutePath,
      relativeAssetPath: relativePath
    });
  }
}

export async function collectAssetFiles(
  sourceGithubRoot: string,
  selectedAssets: string[]
): Promise<CollectedFile[]> {
  const found: CollectedFile[] = [];

  for (const asset of selectedAssets) {
    const absolutePath = path.join(sourceGithubRoot, asset);
    const metadata = await stat(absolutePath).catch(() => null);
    if (!metadata) {
      throw new Error(`Asset nao encontrado na origem: ${asset}`);
    }

    if (metadata.isFile()) {
      found.push({
        sourceAbsolutePath: absolutePath,
        relativeAssetPath: asset
      });
      continue;
    }

    if (metadata.isDirectory()) {
      await collectDirectoryFiles(sourceGithubRoot, absolutePath, found);
      continue;
    }

    throw new Error(`Asset invalido (nao e arquivo nem diretorio): ${asset}`);
  }

  const unique = new Map<string, CollectedFile>();
  for (const entry of found) {
    unique.set(entry.relativeAssetPath, entry);
  }

  return [...unique.values()].sort((a, b) => a.relativeAssetPath.localeCompare(b.relativeAssetPath));
}
