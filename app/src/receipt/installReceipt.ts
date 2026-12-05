import { readFile, writeFile } from "node:fs/promises";
import path from "node:path";

export const RECEIPT_RELATIVE_PATH = path.join(".github", ".onefiserv-ai-flow-install.json");

export interface InstallReceipt {
  cliVersion: string;
  installedAt: string;
  presets: string[];
  includes: string[];
  excludes: string[];
  fileCount: number;
}

function isValidReceipt(value: unknown): value is InstallReceipt {
  if (typeof value !== "object" || value === null) {
    return false;
  }

  const candidate = value as Partial<InstallReceipt>;
  return (
    typeof candidate.cliVersion === "string" &&
    typeof candidate.installedAt === "string" &&
    Array.isArray(candidate.presets) &&
    Array.isArray(candidate.includes) &&
    Array.isArray(candidate.excludes) &&
    typeof candidate.fileCount === "number"
  );
}

// Metadado auxiliar consumido pelo comando 'doctor'. Nunca deve quebrar o 'init':
// qualquer falha de escrita e ignorada silenciosamente.
export async function writeInstallReceipt(targetRoot: string, receipt: InstallReceipt): Promise<void> {
  try {
    const receiptPath = path.join(targetRoot, RECEIPT_RELATIVE_PATH);
    await writeFile(receiptPath, JSON.stringify(receipt, null, 2), "utf8");
  } catch {
    // Receipt e apenas metadado auxiliar; falha ao grava-lo nao deve quebrar o init.
  }
}

export async function readInstallReceipt(targetRoot: string): Promise<InstallReceipt | null> {
  try {
    const receiptPath = path.join(targetRoot, RECEIPT_RELATIVE_PATH);
    const raw = await readFile(receiptPath, "utf8");
    const parsed: unknown = JSON.parse(raw);
    return isValidReceipt(parsed) ? parsed : null;
  } catch {
    return null;
  }
}
