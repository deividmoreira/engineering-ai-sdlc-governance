import { access, constants } from "node:fs/promises";
import path from "node:path";
import { renderKeyValuePanel, renderStatusPanel, type KeyValueEntry, type StatusRow } from "../cli/helpPanels";
import type { StepTracker } from "../cli/stepTracker";
import { fixEncodingIssues, scanEncodingIssues } from "../encoding/scanEncoding";
import { ensureGitattributesBlock, type GitattributesBlockStatus } from "../gitattributes/managedBlock";
import { checkGitHooks, ensureGitHooks, usageTelemetryInstallerExists } from "../hooks/gitHooks";
import { resolveBash } from "../hooks/resolveBash";
import { readInstallReceipt, type InstallReceipt } from "../receipt/installReceipt";
import { NO_UPDATE_CHECK_ENV_VAR, PACKAGE_NAME, REGISTRY_FETCH_TIMEOUT_MS } from "../update/constants";
import { isNewerVersion } from "../update/semver";
import { resolveLatestVersion } from "../update/versionResolver";
import { scanGithubAssets, type GithubAssetsScanReport } from "../validation/scanGithubAssets";

export interface PrerequisiteItem {
  name: string;
  ok: boolean;
  detail: string;
}

export interface RunDoctorOptions {
  targetRoot: string;
  manifestPath: string;
  cliVersion: string;
  registryUrl: string;
  /** Quando true, tenta instalar/reparar os hooks de Git em vez de apenas verifica-los (nunca altera hook de terceiro/core.hooksPath customizado). */
  fix?: boolean;
}

export interface DoctorReport {
  targetRoot: string;
  prerequisites: PrerequisiteItem[];
  receipt: InstallReceipt | null;
  assets: GithubAssetsScanReport;
  /** null quando o repositorio alvo nao distribui a cadeia de telemetria (install.sh ausente) — nada a verificar. */
  gitHooks: PrerequisiteItem | null;
  /** Bloco gerenciado no .gitattributes da raiz (encoding/EOL) — ver docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md. */
  gitattributes: PrerequisiteItem;
  /** BOM/CRLF em .1flow/metrics, docs/reports/dod e scripts de hook (.sh e .ps1). */
  encoding: PrerequisiteItem;
  /** null fora do Windows (N/A). No Windows: run-hook.ps1 presente e Git Bash resolvido (ver docs/adr/0012-suporte-windows-hooks.md). */
  agentHooksWindows: PrerequisiteItem | null;
  installedVersion: string;
  latestVersion: string | null;
  updateAvailable: boolean;
  ok: boolean;
}

const MIN_NODE_MAJOR = 18;

function checkNodeVersion(): PrerequisiteItem {
  const major = Number(process.versions.node.split(".")[0]);
  const ok = Number.isFinite(major) && major >= MIN_NODE_MAJOR;
  return {
    name: "Node.js >= 18",
    ok,
    detail: `Versao detectada: ${process.version}`
  };
}

async function findClosestExistingDir(dir: string): Promise<string> {
  let current = dir;
  while (true) {
    const exists = await access(current, constants.F_OK).then(() => true).catch(() => false);
    if (exists) {
      return current;
    }
    const parent = path.dirname(current);
    if (parent === current) {
      return current;
    }
    current = parent;
  }
}

async function checkTargetWritable(targetRoot: string): Promise<PrerequisiteItem> {
  const existingDir = await findClosestExistingDir(targetRoot);
  try {
    await access(existingDir, constants.W_OK);
    return { name: "Pasta alvo gravavel", ok: true, detail: `${targetRoot} (verificado via ${existingDir})` };
  } catch {
    return { name: "Pasta alvo gravavel", ok: false, detail: `Sem permissao de escrita em ${existingDir}` };
  }
}

async function checkManifestReadable(manifestPath: string): Promise<PrerequisiteItem> {
  try {
    await access(manifestPath, constants.R_OK);
    return { name: "Manifesto legivel", ok: true, detail: manifestPath };
  } catch {
    return { name: "Manifesto legivel", ok: false, detail: `Nao encontrado ou sem permissao: ${manifestPath}` };
  }
}

// Resolve a versao mais recente publicada no registry. Fail-open: nunca lanca, respeita o
// kill-switch de update (mesma env var usada pelo aviso automatico de nova versao).
async function resolveLatestVersionSafe(registryUrl: string): Promise<string | null> {
  if (process.env[NO_UPDATE_CHECK_ENV_VAR] === "1") {
    return null;
  }
  return resolveLatestVersion(registryUrl, PACKAGE_NAME, REGISTRY_FETCH_TIMEOUT_MS).catch(() => null);
}

// Verifica (ou repara, se fix=true) a cadeia de hooks de Git que materializa a telemetria de
// uso de IA. Retorna null quando o repositorio alvo nao a distribui (install.sh ausente) —
// nesse caso nao ha nada a reportar nem a reparar.
async function resolveGitHooksStatus(targetRoot: string, fix: boolean): Promise<PrerequisiteItem | null> {
  const applicable = await usageTelemetryInstallerExists(targetRoot);
  if (!applicable) {
    return null;
  }

  const result = fix ? await ensureGitHooks(targetRoot) : await checkGitHooks(targetRoot);
  const detail = result.output || (result.ok ? "cadeia instalada e verificada" : "problema encontrado");
  return {
    name: fix ? "Hooks de Git (telemetria) — reparo" : "Hooks de Git (telemetria)",
    ok: result.ok,
    detail
  };
}

function isGitattributesStatusOk(status: GitattributesBlockStatus): boolean {
  return status === "unchanged" || status === "created" || status === "updated";
}

// Verifica (ou repara, se fix=true) o bloco gerenciado no .gitattributes da raiz do
// repositorio alvo (encoding/EOL dos artefatos do framework) — ver
// docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md. Sempre executado (nao depende de
// instalacao previa da cadeia de telemetria): e preventivo para qualquer repositorio com
// .github gerenciado pelo 1flow-sdlc.
async function resolveGitattributesStatus(targetRoot: string, fix: boolean): Promise<PrerequisiteItem> {
  const result = await ensureGitattributesBlock(targetRoot, { checkOnly: !fix });
  const ok = isGitattributesStatusOk(result.status);
  const detail =
    result.detail ??
    (result.status === "missing"
      ? "bloco ausente — rode '1flow-sdlc doctor --fix' ou '1flow-sdlc update --target .'"
      : result.status === "outdated"
        ? "bloco desatualizado — rode '1flow-sdlc doctor --fix'"
        : `bloco: ${result.status}`);

  return {
    name: fix ? "Bloco .gitattributes (encoding/EOL) — reparo" : "Bloco .gitattributes (encoding/EOL)",
    ok,
    detail
  };
}

// Varre (e corrige, se fix=true) BOM/CRLF nos artefatos do framework: metricas de
// telemetria, relatorio do DoD e scripts de hook (.sh/.ps1) — ver
// docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md. BOM e o sinal mais forte (falha o item);
// CRLF sozinho (sem BOM) aparece apenas no detalhe, sem falhar o item.
async function resolveEncodingStatus(targetRoot: string, fix: boolean): Promise<PrerequisiteItem> {
  const issues = await scanEncodingIssues(targetRoot);
  const name = fix ? "Encoding de artefatos 1Flow — reparo" : "Encoding de artefatos 1Flow (BOM/CRLF)";

  if (issues.length === 0) {
    return { name, ok: true, detail: "nenhum problema encontrado" };
  }

  if (fix) {
    const fixedCount = await fixEncodingIssues(issues);
    const ok = fixedCount === issues.length;
    return {
      name,
      ok,
      detail: ok
        ? `${fixedCount} arquivo(s) corrigido(s) (BOM/CRLF removidos)`
        : `${fixedCount}/${issues.length} arquivo(s) corrigido(s) — alguns falharam (ver permissoes de escrita)`
    };
  }

  const bomCount = issues.filter((issue) => issue.hasBom).length;
  const crlfOnlyCount = issues.length - bomCount;
  return {
    name,
    ok: bomCount === 0,
    detail: `${issues.length} arquivo(s) com problema (${bomCount} com BOM, ${crlfOnlyCount} so CRLF) — rode '1flow-sdlc doctor --fix'`
  };
}

// Diagnostica os pre-requisitos dos agent hooks no Windows (ver
// docs/adr/0012-suporte-windows-hooks.md): o wrapper run-hook.ps1 precisa
// existir no repositorio alvo, e o CLI precisa conseguir resolver o Git Bash
// (nunca o bash do WSL). Retorna null fora do Windows (N/A) — este item so
// faz sentido quando o proprio `1flow-sdlc doctor` roda numa maquina Windows.
async function resolveAgentHooksWindowsStatus(targetRoot: string): Promise<PrerequisiteItem | null> {
  if (process.platform !== "win32") {
    return null;
  }

  const runHookPs1 = path.join(targetRoot, ".github", "hooks", "run-hook.ps1");
  const runHookExists = await access(runHookPs1, constants.F_OK).then(() => true).catch(() => false);
  const { bashPath } = await resolveBash();

  const problems: string[] = [];
  if (!runHookExists) {
    problems.push("run-hook.ps1 ausente no repositorio alvo (reinstale com '1flow-sdlc update --target .')");
  }
  if (!bashPath) {
    problems.push("Git Bash nao localizado (instale o Git for Windows ou defina a variavel HOOK_BASH)");
  }

  return {
    name: "Agent hooks (Windows)",
    ok: problems.length === 0,
    detail: problems.length === 0 ? "run-hook.ps1 presente e Git Bash resolvido" : problems.join("; ")
  };
}

// Diagnostica o ambiente e os assets .github ja instalados num repositorio alvo: valida
// pre-requisitos (Node, permissao de escrita, manifesto legivel — antigo comando 'check'),
// le o recibo de instalacao (se existir), valida a estrutura minima de agents/skills
// encontrados, verifica (ou repara) a cadeia de hooks de Git da telemetria e compara a versao
// instalada com a mais recente publicada no registry. scanGithubAssets e fail-open (retorna
// zeros quando .github nao existe), entao nunca lanca. 'tracker' e opcional: quando
// fornecido, reporta o progresso de cada etapa.
export async function runDoctor(options: RunDoctorOptions, tracker?: StepTracker): Promise<DoctorReport> {
  const { targetRoot, manifestPath, cliVersion, registryUrl, fix = false } = options;
  const githubRoot = path.join(targetRoot, ".github");

  tracker?.add("prereqs", "Verificar pre-requisitos de ambiente");
  tracker?.start("prereqs");
  const nodeItem = checkNodeVersion();
  const targetItem = await checkTargetWritable(targetRoot);
  const manifestItem = await checkManifestReadable(manifestPath);
  const prerequisites = [nodeItem, targetItem, manifestItem];
  const prereqsOk = prerequisites.every((item) => item.ok);
  tracker?.[prereqsOk ? "complete" : "error"]("prereqs", prereqsOk ? "OK" : "falhas encontradas");

  tracker?.add("receipt", "Ler recibo de instalacao");
  tracker?.start("receipt");
  const receipt = await readInstallReceipt(targetRoot);
  tracker?.complete("receipt", receipt ? `v${receipt.cliVersion}` : "ausente");

  tracker?.add("assets", "Escanear assets .github");
  tracker?.start("assets");
  const assets = await scanGithubAssets(githubRoot);

  const assetsOk =
    assets.agents.invalid.length === 0 &&
    assets.skills.invalid.length === 0 &&
    assets.skills.missingSkillMd.length === 0;

  tracker?.[assetsOk ? "complete" : "error"](
    "assets",
    `${assets.agents.total} agents, ${assets.skills.total} skills, ${assets.hooks.total} hooks, ${assets.instructions.total} instructions, ${assets.templates.total} templates`
  );

  tracker?.add("version", "Consultar versao mais recente");
  tracker?.start("version");
  const latestVersion = await resolveLatestVersionSafe(registryUrl);
  const updateAvailable = latestVersion !== null && isNewerVersion(cliVersion, latestVersion);
  tracker?.complete("version", latestVersion ? `atual v${cliVersion}, disponivel v${latestVersion}` : "nao verificado");

  tracker?.add("hooks", fix ? "Reparar hooks de Git (telemetria)" : "Verificar hooks de Git (telemetria)");
  tracker?.start("hooks");
  const gitHooks = await resolveGitHooksStatus(targetRoot, fix);
  tracker?.[gitHooks === null || gitHooks.ok ? "complete" : "error"](
    "hooks",
    gitHooks === null ? "nao aplicavel" : gitHooks.ok ? "OK" : "problema encontrado"
  );

  tracker?.add("gitattributes", fix ? "Reparar bloco .gitattributes (encoding/EOL)" : "Verificar bloco .gitattributes (encoding/EOL)");
  tracker?.start("gitattributes");
  const gitattributes = await resolveGitattributesStatus(targetRoot, fix);
  tracker?.[gitattributes.ok ? "complete" : "error"]("gitattributes", gitattributes.ok ? "OK" : "problema encontrado");

  tracker?.add("encoding", fix ? "Corrigir encoding de artefatos 1Flow (BOM/CRLF)" : "Verificar encoding de artefatos 1Flow (BOM/CRLF)");
  tracker?.start("encoding");
  const encoding = await resolveEncodingStatus(targetRoot, fix);
  tracker?.[encoding.ok ? "complete" : "error"]("encoding", encoding.ok ? "OK" : "problema encontrado");

  tracker?.add("agentHooksWindows", "Verificar agent hooks (Windows)");
  tracker?.start("agentHooksWindows");
  const agentHooksWindows = await resolveAgentHooksWindowsStatus(targetRoot);
  tracker?.[agentHooksWindows === null || agentHooksWindows.ok ? "complete" : "error"](
    "agentHooksWindows",
    agentHooksWindows === null ? "nao aplicavel (nao e Windows)" : agentHooksWindows.ok ? "OK" : "problema encontrado"
  );

  // Nota: "gitattributes" e deliberadamente preventivo/opcional (ver
  // docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md) — nao entra no calculo de
  // "ok" geral, para nao reprovar repositorios legitimos que ainda nao tem o
  // bloco aplicado (ex.: logo apos "init" sem --fix). Ja "encoding" sinaliza
  // um problema REAL quando ha BOM/CRLF em artefatos ja existentes, entao
  // continua afetando o "ok" geral. "agentHooksWindows" so afeta o "ok" geral
  // quando aplicavel (ou seja, quando o proprio doctor roda no Windows).
  const ok =
    prereqsOk &&
    assetsOk &&
    (gitHooks === null || gitHooks.ok) &&
    encoding.ok &&
    (agentHooksWindows === null || agentHooksWindows.ok);

  return {
    targetRoot,
    prerequisites,
    receipt,
    assets,
    gitHooks,
    gitattributes,
    encoding,
    agentHooksWindows,
    installedVersion: cliVersion,
    latestVersion,
    updateAvailable,
    ok
  };
}

export function formatDoctorReport(report: DoctorReport): string {
  const summaryEntries: KeyValueEntry[] = [
    { key: "Alvo", value: report.targetRoot },
    {
      key: "Versao instalada",
      value: report.updateAvailable
        ? `${report.installedVersion} (nova versao disponivel: ${report.latestVersion})`
        : report.installedVersion
    },
    {
      key: "Versao mais recente",
      value: report.latestVersion ?? "nao verificado (offline, indisponivel, ou ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1)"
    }
  ];

  if (report.receipt) {
    summaryEntries.push(
      {
        key: "Instalado por",
        value: `1flow-sdlc v${report.receipt.cliVersion} em ${report.receipt.installedAt}`
      },
      { key: "Presets", value: report.receipt.presets.join(", ") || "(nenhum)" }
    );
  } else {
    summaryEntries.push({
      key: "Recibo",
      value: "Nenhum recibo de instalacao encontrado (.github/.onefiserv-ai-flow-install.json ausente)."
    });
  }

  const prerequisiteRows: StatusRow[] = report.prerequisites.map((item) => ({
    label: item.name,
    detail: item.detail,
    status: item.ok ? "ok" : "fail"
  }));

  if (report.gitHooks) {
    prerequisiteRows.push({
      label: report.gitHooks.name,
      detail: report.gitHooks.detail,
      status: report.gitHooks.ok ? "ok" : "fail"
    });
  }

  prerequisiteRows.push(
    {
      label: report.gitattributes.name,
      detail: report.gitattributes.detail,
      status: report.gitattributes.ok ? "ok" : "fail"
    },
    {
      label: report.encoding.name,
      detail: report.encoding.detail,
      status: report.encoding.ok ? "ok" : "fail"
    }
  );

  if (report.agentHooksWindows) {
    prerequisiteRows.push({
      label: report.agentHooksWindows.name,
      detail: report.agentHooksWindows.detail,
      status: report.agentHooksWindows.ok ? "ok" : "fail"
    });
  }

  const assetRows: StatusRow[] = [
    {
      label: "Agents",
      detail: `${report.assets.agents.total} encontrados`,
      status: report.assets.agents.invalid.length === 0 ? "ok" : "fail"
    }
  ];
  for (const invalid of report.assets.agents.invalid) {
    assetRows.push({
      label: invalid.file,
      detail: `campos ausentes: ${invalid.missingFields.join(", ")}`,
      status: "fail"
    });
  }

  assetRows.push({
    label: "Skills",
    detail: `${report.assets.skills.total} encontradas`,
    status:
      report.assets.skills.invalid.length === 0 && report.assets.skills.missingSkillMd.length === 0
        ? "ok"
        : "fail"
  });
  for (const missing of report.assets.skills.missingSkillMd) {
    assetRows.push({ label: missing, detail: "sem SKILL.md", status: "fail" });
  }
  for (const invalid of report.assets.skills.invalid) {
    assetRows.push({
      label: invalid.file,
      detail: `campos ausentes: ${invalid.missingFields.join(", ")}`,
      status: "fail"
    });
  }

  assetRows.push(
    { label: "Hooks", detail: `${report.assets.hooks.total} encontrados`, status: "ok" },
    { label: "Instructions", detail: `${report.assets.instructions.total} encontradas`, status: "ok" },
    { label: "Templates", detail: `${report.assets.templates.total} encontrados`, status: "ok" }
  );

  return [
    renderKeyValuePanel("Diagnostico", summaryEntries),
    "",
    renderStatusPanel("Pre-requisitos", prerequisiteRows),
    "",
    renderStatusPanel("Assets", assetRows),
    "",
    report.ok ? "Status: OK" : "Status: PROBLEMAS ENCONTRADOS"
  ].join("\n");
}


