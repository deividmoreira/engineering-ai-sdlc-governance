import { copyFile, mkdir, stat } from "node:fs/promises";
import path from "node:path";
import type { CollectedFile } from "./collectFiles";

export type ConflictPolicy = "ask" | "overwrite" | "skip" | "abort";

export interface CopyRequest {
  files: CollectedFile[];
  targetRoot: string;
  dryRun: boolean;
  conflictPolicy: ConflictPolicy;
  confirmOverwrite: (filePath: string) => Promise<boolean>;
}

export interface CopyReport {
  copied: string[];
  overwritten: string[];
  skipped: string[];
  conflicts: string[];
}

async function exists(filePath: string): Promise<boolean> {
  const metadata = await stat(filePath).catch(() => null);
  return metadata !== null;
}

export async function copySelectedAssets(request: CopyRequest): Promise<CopyReport> {
  const report: CopyReport = {
    copied: [],
    overwritten: [],
    skipped: [],
    conflicts: []
  };

  for (const entry of request.files) {
    const destination = path.resolve(request.targetRoot, ".github", entry.relativeAssetPath);
    const alreadyExists = await exists(destination);

    if (alreadyExists) {
      report.conflicts.push(entry.relativeAssetPath);

      if (request.conflictPolicy === "abort") {
        throw new Error(`Conflito detectado em '${entry.relativeAssetPath}'.`);
      }

      if (request.conflictPolicy === "skip") {
        report.skipped.push(entry.relativeAssetPath);
        continue;
      }

      if (request.conflictPolicy === "ask") {
        if (request.dryRun) {
          // In dry-run with ask policy, report potential conflicts without deciding overwrite/skip.
          continue;
        }

        const shouldOverwrite = await request.confirmOverwrite(entry.relativeAssetPath);
        if (!shouldOverwrite) {
          report.skipped.push(entry.relativeAssetPath);
          continue;
        }
      }
    }

    if (!request.dryRun) {
      await mkdir(path.dirname(destination), { recursive: true });
      await copyFile(entry.sourceAbsolutePath, destination);
    }

    if (alreadyExists) {
      report.overwritten.push(entry.relativeAssetPath);
    } else {
      report.copied.push(entry.relativeAssetPath);
    }
  }

  return report;
}
