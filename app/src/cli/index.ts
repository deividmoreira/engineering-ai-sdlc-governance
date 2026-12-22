#!/usr/bin/env node

import { runMetrics } from "./metrics";
import path from "node:path";
import process from "node:process";
import { readFile, stat } from "node:fs/promises";
import { createInterface } from "node:readline/promises";
import { collectAssetFiles } from "../copy/collectFiles";
import { formatContextBudget, measureContextBudget } from "../reporting/contextBudget";
import { copySelectedAssets } from "../copy/copyEngine";
import { formatDoctorReport, runDoctor } from "../doctor/runDoctor";
import { runEval } from "../eval/runEval";
import { ensureGitattributesBlock, type EnsureGitattributesBlockResult } from "../gitattributes/managedBlock";
import { ensureGitHooks, usageTelemetryInstallerExists, type GitHooksResult } from "../hooks/gitHooks";
import { loadManifest } from "../manifest/loadManifest";
import { resolveSelection } from "../presets/resolveSelection";
import { buildSummary } from "../reporting/summary";
import { writeInstallReceipt } from "../receipt/installReceipt";
import { resolveRegistryUrl } from "../update/constants";
import { checkForUpdateNotification } from "../update/notifier";
import { runLocalUpdate } from "../update/runLocalUpdate";
import { runSelfUpdate } from "../update/runUpdate";
import { getJiraIssueContext } from "../jira/getIssueContext";
import { formatJiraIssueJson, formatJiraIssueText } from "../jira/format";
import { JiraCommandError } from "../jira/types";
import { parseCliArgs, getHelpText, type CliArgs } from "./args";
import { renderBanner } from "./banner";
import { renderListPanel, renderTextPanel } from "./helpPanels";
import { Spinner } from "./spinner";
import { StepTracker } from "./stepTracker";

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
    process.stdout.write(`${renderBanner(cliVersion)}\n`);

    const docsRoot = path.resolve(packageRoot, "docs");
    const installDocPath = path.resolve(packageRoot, INSTALL_DOC_RELATIVE_PATH);
    const requestedPresets = parsed.presets.length > 0
      ? parsed.presets
      : Object.keys(PRESET_DOC_RELATIVE_PATHS).sort((a, b) => a.localeCompare(b));

    const lines: string[] = [
      getHelpText(),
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

  const tracker = new StepTracker("Instalacao", parsed.json);

  try {
    tracker.add("manifest", "Carregar manifesto");
    tracker.start("manifest");
    const manifestLoad = await loadManifest(manifestPath);
    tracker.complete("manifest");

    if (parsed.listPresets) {
      const names = Object.keys(manifestLoad.manifest.presets).sort((a, b) => a.localeCompare(b));
      tracker.stop();
      process.stdout.write(`${renderListPanel(`Presets disponiveis (${names.length})`, names)}\n`);
      return;
    }

    tracker.add("selection", "Resolver selecao de assets");
    tracker.start("selection");
    const resolved = resolveSelection({
      manifest: manifestLoad.manifest,
      presets: parsed.presets.length > 0 ? parsed.presets : ["all"],
      includes: parsed.includes,
      excludes: parsed.excludes
    });

    if (resolved.errors.length > 0) {
      tracker.error("selection", "falha ao resolver");
      throw new Error(`Falha ao resolver selecao:\n- ${resolved.errors.join("\n- ")}`);
    }

    if (resolved.selectedAssets.length === 0) {
      tracker.error("selection", "nenhum asset selecionado");
      throw new Error("Nenhum asset selecionado. Use --all, --preset, --cucumber ou --include.");
    }
    tracker.complete("selection", `${resolved.selectedAssets.length} assets`);

    if (parsed.conflictPolicy === "ask" && !parsed.yes && !process.stdin.isTTY) {
      throw new Error("Conflitos requerem input interativo. Use --yes ou --on-conflict overwrite|skip|abort.");
    }

    tracker.add("source", "Localizar .github de origem");
    tracker.start("source");
    const sourceGithubRoot = await resolveSourceGithubRoot(packageRoot);
    tracker.complete("source");

    tracker.add("collect", "Coletar arquivos");
    tracker.start("collect");
    const files = await collectAssetFiles(sourceGithubRoot, resolved.selectedAssets);
    tracker.complete("collect", `${files.length} arquivos`);

    const targetRoot = path.resolve(parsed.targetRoot);

    tracker.add("copy", "Copiar arquivos");
    tracker.start("copy");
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
    tracker.complete("copy", `${report.copied.length} copiados`);

    let hooksResult: GitHooksResult | null = null;
    if (!parsed.dryRun) {
      tracker.add("hooks", "Garantir hooks de Git (telemetria)");
      tracker.start("hooks");
      const telemetryApplicable = await usageTelemetryInstallerExists(targetRoot);
      hooksResult = telemetryApplicable ? await ensureGitHooks(targetRoot) : null;
      tracker[hooksResult === null || hooksResult.ok ? "complete" : "error"](
        "hooks",
        hooksResult === null ? "nao aplicavel" : hooksResult.ok ? "OK" : "falhou"
      );
    }

    // Bloco gerenciado no .gitattributes da raiz (ver docs/adr/0011-...): forca
    // eol=lf para os artefatos do framework em qualquer SO. Falha aqui NUNCA
    // bloqueia o init (e apenas preventivo) — so gera aviso.
    let gitattributesResult: EnsureGitattributesBlockResult | null = null;
    if (!parsed.dryRun) {
      tracker.add("gitattributes", "Aplicar bloco .gitattributes (encoding/EOL)");
      tracker.start("gitattributes");
      gitattributesResult = await ensureGitattributesBlock(targetRoot).catch(
        (error): EnsureGitattributesBlockResult => ({
          status: "error",
          path: targetRoot,
          detail: error instanceof Error ? error.message : String(error)
        })
      );
      tracker[gitattributesResult.status === "error" ? "error" : "complete"]("gitattributes", gitattributesResult.status);
    }

    const summary = buildSummary({
      dryRun: parsed.dryRun,
      targetRoot,
      selectedAssets: resolved.selectedAssets,
      totalFilesResolved: files.length,
      report
    });

    if (!parsed.dryRun && hooksResult !== null && !hooksResult.ok) {
      const message =
        "Hooks de Git da telemetria nao puderam ser instalados/verificados. " +
        "Os assets ja copiados foram preservados (nao revertidos). " +
        `Detalhe: ${hooksResult.output || "motivo nao informado"}`;
      if (parsed.json) {
        process.stdout.write(
          `${JSON.stringify(
            {
              dryRun: parsed.dryRun,
              targetRoot,
              selectedAssets: resolved.selectedAssets,
              totalFilesResolved: files.length,
              report,
              hooks: hooksResult,
              error: message
            },
            null,
            2
          )}\n`
        );
      } else {
        process.stderr.write(`❌ ${message}\n`);
      }
      process.exitCode = 1;
      return;
    }

    if (!parsed.dryRun) {
      tracker.add("receipt", "Gravar recibo de instalacao");
      tracker.start("receipt");
      await writeInstallReceipt(targetRoot, {
        cliVersion,
        installedAt: new Date().toISOString(),
        presets: parsed.presets,
        includes: parsed.includes,
        excludes: parsed.excludes,
        fileCount: files.length
      });
      tracker.complete("receipt");
    }

    if (parsed.json) {
      process.stdout.write(
        `${JSON.stringify(
          {
            dryRun: parsed.dryRun,
            targetRoot,
            selectedAssets: resolved.selectedAssets,
            totalFilesResolved: files.length,
            report,
            hooks: hooksResult,
            gitattributes: gitattributesResult
          },
          null,
          2
        )}\n`
      );
      return;
    }

    process.stdout.write(`${summary}\n`);
  } finally {
    tracker.stop();
  }
}

async function run(): Promise<void> {
  const parsed = parseCliArgs(process.argv.slice(2));

  if (parsed.command === "eval") {
    await runEval(parsed);
    return;
  }

  const packageRoot = path.resolve(__dirname, "..", "..");
  const cliVersion = await loadCliVersion(packageRoot);

  if (parsed.command === "context-budget") {
    if (parsed.help) {
      process.stdout.write(`${getHelpText()}\n`);
      return;
    }
    const { manifest } = await loadManifest(
      parsed.manifestPath ?? path.join(packageRoot, "manifest", "assets-manifest.json")
    );
    const report = await measureContextBudget({
      manifest,
      sourceGithubRoot: parsed.contextSourcePath
        ? path.resolve(parsed.contextSourcePath)
        : await resolveSourceGithubRoot(packageRoot),
      workspaceRoot: parsed.targetRootProvided ? path.resolve(parsed.targetRoot) : undefined,
      presets: parsed.presets,
      includes: parsed.includes,
      excludes: parsed.excludes
    });
    process.stdout.write(`${parsed.json ? JSON.stringify(report, null, 2) : formatContextBudget(report)}\n`);
    return;
  }

  if (parsed.command === "metrics") {
    const source = await resolveSourceGithubRoot(packageRoot);
    process.exitCode = await runMetrics(source, parsed.metricsArgs ?? []);
    return;
  }

  if (parsed.command === "jira") {
    try {
      const envelope = await getJiraIssueContext(parsed.jiraKey, {
        refresh: parsed.jiraRefresh,
        maxAgeMs: parsed.jiraMaxAgeSeconds !== undefined ? parsed.jiraMaxAgeSeconds * 1000 : undefined
      });
      process.stdout.write(
        `${parsed.json ? formatJiraIssueJson(envelope) : formatJiraIssueText(envelope)}\n`
      );
    } catch (error) {
      const message =
        error instanceof JiraCommandError
          ? `[${error.code}] ${error.message}`
          : error instanceof Error
            ? error.message
            : String(error);
      process.stderr.write(`Erro: ${message}\n`);
      process.exitCode = 1;
    }
    return;
  }

  if (parsed.command === "update") {
    if (parsed.targetRootProvided) {
      // Reconciliacao local explicita (update --target <repo>) — separada da atualizacao
      // global do pacote npm. Nunca dispara rede nem altera o CLI global.
      const targetRoot = path.resolve(parsed.targetRoot);
      const result = await runLocalUpdate({ targetRoot, checkOnly: parsed.checkOnly });
      if (parsed.json) {
        process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
      } else {
        process.stdout.write(`${renderTextPanel("Atualizacao local (hooks)", result.message)}\n`);
      }
      if (!result.ok) {
        process.exitCode = 1;
      }
      return;
    }

    const spinner = new Spinner(parsed.json);
    const maxAgeMs = parsed.updateMaxAgeSeconds !== undefined ? parsed.updateMaxAgeSeconds * 1000 : undefined;
    const result = await runSelfUpdate(
      {
        currentVersion: cliVersion,
        registryUrl: resolveRegistryUrl(parsed.registryUrl),
        checkOnly: parsed.checkOnly,
        assumeYes: parsed.yes,
        maxAgeMs
      },
      {
        onCheckingRegistry: () => spinner.start("Consultando registry"),
        onInstalling: () => spinner.update("Instalando nova versao (pode levar alguns minutos)")
      }
    ).finally(() => spinner.stop());

    if (parsed.json) {
      process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
    } else {
      process.stdout.write(`${renderTextPanel("Atualizacao", result.message)}\n`);
    }
    // --check nunca falha (fail-open, inclusive registry indisponivel); --yes falha
    // (exit 1) apenas quando a instalacao de fato foi tentada e nao teve sucesso.
    if (!parsed.checkOnly && result.installed === false) {
      process.exitCode = 1;
    }
    return;
  }

  if (parsed.command === "doctor") {
    const targetRoot = path.resolve(parsed.targetRoot);
    const manifestPath = parsed.manifestPath
      ? path.resolve(parsed.manifestPath)
      : path.resolve(packageRoot, "manifest", "assets-manifest.json");
    const tracker = new StepTracker("Diagnostico", parsed.json);
    const report = await runDoctor(
      { targetRoot, manifestPath, cliVersion, registryUrl: resolveRegistryUrl(parsed.registryUrl), fix: parsed.fix },
      tracker
    ).finally(() => tracker.stop());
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

  await runInitOrHelp(parsed, packageRoot, cliVersion);

  const updateBanner = await checkForUpdateNotification(cliVersion);
  if (updateBanner) {
    process.stderr.write(`${renderTextPanel("Nova versao disponivel", updateBanner.trim())}\n`);
  }
}

run().catch((error: unknown) => {
  const message = error instanceof Error ? error.message : String(error);
  process.stderr.write(`Erro: ${message}\n`);
  process.exitCode = 1;
});
