import { execFileSync } from "node:child_process";
import { stat } from "node:fs/promises";
import path from "node:path";
import { readFile } from "node:fs/promises";
import { describe, expect, it } from "vitest";
import { loadManifest } from "../src/manifest/loadManifest";

const PACKAGE_ROOT = path.resolve(__dirname, "..");
const DIST_ENTRY = path.join(PACKAGE_ROOT, "dist", "cli", "index.js");
const MANIFEST_PATH = path.join(PACKAGE_ROOT, "manifest", "assets-manifest.json");

async function distExists(): Promise<boolean> {
  return (await stat(DIST_ENTRY).catch(() => null)) !== null;
}

// Garante que 'npm publish'/'npm pack' nunca rode sem antes rodar o build:
// evita publicar um dist/ desatualizado em relacao ao src/ (ex: sem o comando 'update').
describe("cli dist gate", () => {
  it("prepack script always runs the build before packaging", async () => {
    const packageJsonPath = path.join(PACKAGE_ROOT, "package.json");
    const packageJson = JSON.parse(await readFile(packageJsonPath, "utf8")) as {
      scripts?: Record<string, string>;
    };

    expect(packageJson.scripts?.prepack).toContain("npm run build");
  });

  it("dist/cli/index.js --help lists every command defined in src/cli/args.ts", async () => {
    const hasDist = await distExists();
    if (!hasDist) {
      // dist/ so existe apos 'npm run build'; nao falha quando os testes rodam antes do build.
      return;
    }

    const output = execFileSync("node", [DIST_ENTRY, "--help"], { encoding: "utf8" });

    expect(output).toMatch(/│ init\s/);
    expect(output).toMatch(/│ help\s/);
    expect(output).toMatch(/│ update\s/);
  });

  // Previne grupo novo em assetGroups (ex.: "templates") ficar fora do pacote npm
  // publicado — o manifesto referencia o asset, mas 'npm pack'/'npm publish' nunca o leva.
  it("every assetGroups entry in the manifest has its .github/<group> folder listed in package.json files", async () => {
    const [{ manifest }, packageJson] = await Promise.all([
      loadManifest(MANIFEST_PATH),
      readFile(path.join(PACKAGE_ROOT, "package.json"), "utf8").then(
        (raw) => JSON.parse(raw) as { files?: string[] }
      )
    ]);

    const files = packageJson.files ?? [];
    const missing = Object.keys(manifest.assetGroups).filter(
      (groupName) => !files.includes(`.github/${groupName}`)
    );

    expect(missing).toEqual([]);
  });
});
