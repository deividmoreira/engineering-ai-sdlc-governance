#!/usr/bin/env node

import path from "node:path";
import process from "node:process";
import { readFile, stat } from "node:fs/promises";
import { createInterface } from "node:readline/promises";
import { collectAssetFiles } from "../copy/collectFiles";
import { copySelectedAssets } from "../copy/copyEngine";
import { loadManifest } from "../manifest/loadManifest";
import { resolveSelection } from "../presets/resolveSelection";
import { buildSummary } from "../reporting/summary";
import { writeInstallReceipt } from "../receipt/installReceipt";
import { formatDoctorReport, runDoctor } from "../doctor/runDoctor";
import { formatCheckReport, runCheck } from "../check/runCheck";
import { resolveRegistryUrl } from "../update/constants";
import { checkForUpdateNotification } from "../update/notifier";
import { runSelfUpdate } from "../update/runUpdate";
import { parseCliArgs, getHelpText, type CliArgs } from "./args";
import { renderBanner } from "./banner";

const INSTALL_DOC_RELATIVE_PATH = path.join("docs", "Install-doc.md");
const PRESET_DOC_RELATIVE_PATHS: Record<string, string> = {
  cucumber: path.join("docs", "presets", "cucumber", "Cucumber-doc.md")
};

// Node.js automatically provides __filename and __dirname in CommonJS modules
declare const __filename: string;
declare const __dirname: string;

async function pathExists(filePath: string): Promise<boolean> {
  return (await stat(filePath).catch(() => null)) !== null;
}

async function askOverwrite(relativeAssetPath: string): Promise<boolean> {
  const rl = createInterface({
    input: process.stdin,
    output: process.stdout
  });

  try {
    const answer = await rl.question(`Conflito em '${relativeAssetPath}'. Sobrescrever? (y/N): `);
    const normalized = answer.trim().toLowerCase();
    return normalized === "y" || normalized === "yes";
  } finally {
    rl.close();
  }
}

async function resolveSourceGithubRoot(packageRoot: string): Promise<string> {
  // Check multiple possible locations for .github folder
  const searchPaths = [
    path.resolve(packageRoot, ".github"),                           // root/.github
    path.resolve(packageRoot, "..", ".github"),                    // root/../.github (one level up)
    path.resolve(packageRoot, "app", ".github"),                  // root/app/.github (for dev monorepo)
    path.resolve(__dirname, "..", "..", ".github"),               // relative to current script (dev)
    path.resolve(__dirname, "..", "..", "..", ".github"),         // nested modules case
  ];

  for (const searchPath of searchPaths) {
    if (await pathExists(searchPath)) {
      return searchPath;
    }
  }

  const attemptedPaths = searchPaths.map((p) => `  - ${p}`).join("\n");
  throw new Error(`Pasta .github de origem nao encontrada. Tentei em:\n${attemptedPaths}`);
}

async function loadCliVersion(packageRoot: string): Promise<string> {
  const packageJsonPath = path.resolve(packageRoot, "package.json");
  const rawContent = await readFile(packageJsonPath, "utf8");
  const parsed = JSON.parse(rawContent) as { version?: unknown };

  if (typeof parsed.version !== "string" || parsed.version.trim().length === 0) {
    throw new Error("Campo version ausente ou invalido no package.json");
  }

  return parsed.version;
}

async function runInitOrHelp(parsed: CliArgs, packageRoot: string, cliVersion: string): Promise<void> {
  if (parsed.help) {
    process.stdout.write(`${renderBanner()}\n`);

    const docsRoot = path.resolve(packageRoot, "docs");
    const installDocPath = path.resolve(packageRoot, INSTALL_DOC_RELATIVE_PATH);
    const requestedPresets = parsed.presets.length > 0
      ? parsed.presets
      : Object.keys(PRESET_DOC_RELATIVE_PATHS).sort((a, b) => a.localeCompare(b));

    const lines: string[] = [
      getHelpText(cliVersion),
      "",
      "Documentacao no filesystem:",
      `- Pasta de docs: ${docsRoot}`,
      `- Guia do installer: ${installDocPath}`
    ];

    if (requestedPresets.length > 0) {
      lines.push("- Docs por preset:");
    }

    for (const preset of requestedPresets) {
      const mappedPath = PRESET_DOC_RELATIVE_PATHS[preset];

      if (!mappedPath) {
        lines.push(`  - ${preset}: sem documentacao dedicada mapeada no pacote`);
        continue;
      }

      const absolutePath = path.resolve(packageRoot, mappedPath);
      const exists = await pathExists(absolutePath);
      if (exists) {
        lines.push(`  - ${preset}: ${absolutePath}`);
      } else {
        lines.push(`  - ${preset}: caminho esperado nao encontrado (${absolutePath})`);
      }
    }

    process.stdout.write(`${lines.join("\n")}\n`);
    return;
  }

  const manifestPath = parsed.manifestPath
    ? path.resolve(parsed.manifestPath)
    : path.resolve(packageRoot, "manifest", "assets-manifest.json");

  const manifestLoad = await loadManifest(manifestPath);

  if (parsed.listPresets) {
    const names = Object.keys(manifestLoad.manifest.presets).sort((a, b) => a.localeCompare(b));
    process.stdout.write(`Presets disponiveis (${names.length}):\n`);
    for (const name of names) {
      process.stdout.write(`- ${name}\n`);
    }
    return;
  }

  const resolved = resolveSelection({
    manifest: manifestLoad.manifest,
    presets: parsed.presets.length > 0 ? parsed.presets : ["all"],
    includes: parsed.includes,
    excludes: parsed.excludes
  });

  if (resolved.errors.length > 0) {
    throw new Error(`Falha ao resolver selecao:\n- ${resolved.errors.join("\n- ")}`);
  }

  if (resolved.selectedAssets.length === 0) {
    throw new Error("Nenhum asset selecionado. Use --all, --preset, --cucumber ou --include.");
  }

  if (parsed.conflictPolicy === "ask" && !parsed.yes && !process.stdin.isTTY) {
    throw new Error("Conflitos requerem input interativo. Use --yes ou --on-conflict overwrite|skip|abort.");
  }

  const sourceGithubRoot = await resolveSourceGithubRoot(packageRoot);
  const files = await collectAssetFiles(sourceGithubRoot, resolved.selectedAssets);
  const targetRoot = path.resolve(parsed.targetRoot);

  const report = await copySelectedAssets({
    files,
    targetRoot,
    dryRun: parsed.dryRun,
    conflictPolicy: parsed.conflictPolicy,
    confirmOverwrite: async (relativeAssetPath) => {
      if (parsed.dryRun) {
        return false;
      }

      if (parsed.conflictPolicy !== "ask") {
        return parsed.conflictPolicy === "overwrite";
      }
      if (parsed.yes) {
        return true;
      }
      return askOverwrite(relativeAssetPath);
    }
  });

  const summary = buildSummary({
    dryRun: parsed.dryRun,
    targetRoot,
    selectedAssets: resolved.selectedAssets,
    totalFilesResolved: files.length,
    report
  });

  if (!parsed.dryRun) {
    await writeInstallReceipt(targetRoot, {
      cliVersion,
      installedAt: new Date().toISOString(),
      presets: parsed.presets,
      includes: parsed.includes,
      excludes: parsed.excludes,
      fileCount: files.length
    });
  }

  if (parsed.json) {
    process.stdout.write(
      `${JSON.stringify(
        {
          dryRun: parsed.dryRun,
          targetRoot,
          selectedAssets: resolved.selectedAssets,
          totalFilesResolved: files.length,
          report
        },
        null,
        2
      )}\n`
    );
    return;
  }

  process.stdout.write(`${summary}\n`);
}

async function run(): Promise<void> {
  const parsed = parseCliArgs(process.argv.slice(2));
  const packageRoot = path.resolve(__dirname, "..", "..");
  const cliVersion = await loadCliVersion(packageRoot);

  if (parsed.command === "update") {
    const result = await runSelfUpdate({
      currentVersion: cliVersion,
      registryUrl: resolveRegistryUrl(parsed.registryUrl),
      checkOnly: parsed.checkOnly,
      assumeYes: parsed.yes
    });
    if (parsed.json) {
      process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
    } else {
      process.stdout.write(`${result.message}\n`);
    }
    return;
  }

  if (parsed.command === "doctor") {
    const targetRoot = path.resolve(parsed.targetRoot);
    const report = await runDoctor(targetRoot);
    if (parsed.json) {
      process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
    } else {
      process.stdout.write(`${formatDoctorReport(report)}\n`);
    }
    if (!report.ok) {
      process.exitCode = 1;
    }
    return;
  }

  if (parsed.command === "check") {
    const targetRoot = path.resolve(parsed.targetRoot);
    const manifestPath = parsed.manifestPath
      ? path.resolve(parsed.manifestPath)
      : path.resolve(packageRoot, "manifest", "assets-manifest.json");
    const report = await runCheck(targetRoot, manifestPath);
    if (parsed.json) {
      process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
    } else {
      process.stdout.write(`${formatCheckReport(report)}\n`);
    }
    if (!report.ok) {
      process.exitCode = 1;
    }
    return;
  }

  await runInitOrHelp(parsed, packageRoot, cliVersion);

  const updateBanner = await checkForUpdateNotification(cliVersion);
  if (updateBanner) {
    process.stderr.write(`${updateBanner}\n`);
  }
}

run().catch((error: unknown) => {
  const message = error instanceof Error ? error.message : String(error);
  process.stderr.write(`Erro: ${message}\n`);
  process.exitCode = 1;
});
