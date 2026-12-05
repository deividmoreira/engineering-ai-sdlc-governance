import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { readInstallReceipt, writeInstallReceipt } from "../src/receipt/installReceipt";

const tempRoots: string[] = [];

async function createTempRoot(): Promise<string> {
  const directory = await mkdtemp(path.join(os.tmpdir(), "install-receipt-"));
  tempRoots.push(directory);
  return directory;
}

afterEach(async () => {
  await Promise.all(tempRoots.splice(0).map((dir) => rm(dir, { recursive: true, force: true })));
});

describe("installReceipt", () => {
  it("returns null when no receipt exists", async () => {
    const targetRoot = await createTempRoot();

    expect(await readInstallReceipt(targetRoot)).toBeNull();
  });

  it("writes and reads back a receipt", async () => {
    const targetRoot = await createTempRoot();
    await mkdir(path.join(targetRoot, ".github"), { recursive: true });

    const receipt = {
      cliVersion: "1.6.4",
      installedAt: "2026-08-31T00:00:00.000Z",
      presets: ["cucumber"],
      includes: [],
      excludes: [],
      fileCount: 3
    };

    await writeInstallReceipt(targetRoot, receipt);

    expect(await readInstallReceipt(targetRoot)).toEqual(receipt);
  });

  it("does not throw when the .github directory does not exist yet", async () => {
    const targetRoot = await createTempRoot();

    await expect(
      writeInstallReceipt(targetRoot, {
        cliVersion: "1.6.4",
        installedAt: "2026-08-31T00:00:00.000Z",
        presets: [],
        includes: [],
        excludes: [],
        fileCount: 0
      })
    ).resolves.toBeUndefined();
  });

  it("returns null when the receipt file has the wrong shape", async () => {
    const targetRoot = await createTempRoot();
    await mkdir(path.join(targetRoot, ".github"), { recursive: true });
    await writeFile(path.join(targetRoot, ".github", ".onefiserv-ai-flow-install.json"), "{}", "utf8");

    expect(await readInstallReceipt(targetRoot)).toBeNull();
  });

  it("returns null when the receipt file is not valid json", async () => {
    const targetRoot = await createTempRoot();
    await mkdir(path.join(targetRoot, ".github"), { recursive: true });
    await writeFile(path.join(targetRoot, ".github", ".onefiserv-ai-flow-install.json"), "not-json", "utf8");

    expect(await readInstallReceipt(targetRoot)).toBeNull();
  });
});
