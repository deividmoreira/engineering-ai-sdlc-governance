import { execFile } from "node:child_process";
import { promisify } from "node:util";
import { CLI_BIN_NAME, NO_UPDATE_CHECK_ENV_VAR, PACKAGE_NAME, REGISTRY_FETCH_TIMEOUT_MS } from "./constants";
import { resolveNpmInvocation } from "./npmCommand";
import { isNewerVersion } from "./semver";
import { isCacheExpired, readVersionCache, writeVersionCache } from "./versionCache";
import { resolveLatestVersion } from "./versionResolver";

const execFileAsync = promisify(execFile);

// Restringe a versao usada como argumento de processo (mitiga command injection).
const VALID_VERSION_PATTERN = /^[0-9A-Za-z.\-+]+$/;

export type RunSelfUpdateSource = "cache" | "registry" | "unavailable" | "disabled";
export type RunSelfUpdateErrorCode = "EACCES" | "NPM_NOT_FOUND" | "UNSAFE_ARGS" | "NPM_FAILED";

export interface RunSelfUpdateInput {
  currentVersion: string;
  registryUrl: string;
  checkOnly: boolean;
  assumeYes: boolean;
  /**
   * So considerado quando checkOnly=true: reaproveita o cache compartilhado com o
   * notifier (~/.onefiserv-ai-flow/version-check.json) se dentro desta idade maxima,
   * evitando uma chamada de rede a cada agente iniciado.
   */
  maxAgeMs?: number;
}

export interface RunSelfUpdateResult {
  updateAvailable: boolean;
  message: string;
  currentVersion: string;
  latestVersion: string | null;
  source: RunSelfUpdateSource;
  checkedAt: number | null;
  /** Presente apenas quando assumeYes=true (tentativa de instalacao). */
  installed?: boolean;
  errorCode?: RunSelfUpdateErrorCode;
}

export interface RunSelfUpdateHooks {
  onCheckingRegistry?: () => void;
  onInstalling?: () => void;
}

interface ResolvedVersionInfo {
  latestVersion: string | null;
  source: RunSelfUpdateSource;
  checkedAt: number | null;
}

async function resolveLatestVersionWithCache(
  registryUrl: string,
  maxAgeMs: number | undefined,
  now: number
): Promise<ResolvedVersionInfo> {
  if (maxAgeMs !== undefined) {
    const cached = await readVersionCache();
    if (cached && !isCacheExpired(cached, maxAgeMs, now)) {
      return { latestVersion: cached.latestVersion, source: "cache", checkedAt: cached.lastCheckedAt };
    }
  }

  const latestVersion = await resolveLatestVersion(registryUrl, PACKAGE_NAME, REGISTRY_FETCH_TIMEOUT_MS);
  if (!latestVersion) {
    return { latestVersion: null, source: "unavailable", checkedAt: null };
  }

  await writeVersionCache({ lastCheckedAt: now, latestVersion });
  return { latestVersion, source: "registry", checkedAt: now };
}

export async function runSelfUpdate(
  input: RunSelfUpdateInput,
  hooks: RunSelfUpdateHooks = {}
): Promise<RunSelfUpdateResult> {
  const now = Date.now();

  // Kill-switch: suprime somente a verificacao automatica (--check), nunca uma atualizacao
  // explicita (--yes) — mesma semantica do notifier passivo.
  if (input.checkOnly && process.env[NO_UPDATE_CHECK_ENV_VAR] === "1") {
    return {
      updateAvailable: false,
      message: "Verificacao de atualizacao desabilitada via variavel de ambiente.",
      currentVersion: input.currentVersion,
      latestVersion: null,
      source: "disabled",
      checkedAt: null
    };
  }

  hooks.onCheckingRegistry?.();
  const { latestVersion, source, checkedAt } = await resolveLatestVersionWithCache(
    input.registryUrl,
    input.checkOnly ? input.maxAgeMs : undefined,
    now
  );

  if (!latestVersion) {
    return {
      updateAvailable: false,
      message: `Nao foi possivel consultar o registry '${input.registryUrl}'. Verifique a URL e a conectividade.`,
      currentVersion: input.currentVersion,
      latestVersion: null,
      source,
      checkedAt
    };
  }

  if (!isNewerVersion(input.currentVersion, latestVersion)) {
    return {
      updateAvailable: false,
      message: `Voce ja esta na versao mais recente (${input.currentVersion}).`,
      currentVersion: input.currentVersion,
      latestVersion,
      source,
      checkedAt
    };
  }

  if (input.checkOnly) {
    return {
      updateAvailable: true,
      message:
        `Nova versao disponivel: ${latestVersion} (atual: ${input.currentVersion}). ` +
        `Execute '${CLI_BIN_NAME} update --yes' para atualizar.`,
      currentVersion: input.currentVersion,
      latestVersion,
      source,
      checkedAt
    };
  }

  if (!VALID_VERSION_PATTERN.test(latestVersion)) {
    return {
      updateAvailable: true,
      message: `Versao retornada pelo registry e invalida: '${latestVersion}'. Atualizacao abortada por seguranca.`,
      currentVersion: input.currentVersion,
      latestVersion,
      source,
      checkedAt,
      installed: false,
      errorCode: "NPM_FAILED"
    };
  }

  const installArgs = ["install", "-g", `${PACKAGE_NAME}@${latestVersion}`, `--registry=${input.registryUrl}`];

  if (!input.assumeYes) {
    return {
      updateAvailable: true,
      message: [
        `Nova versao disponivel: ${latestVersion} (atual: ${input.currentVersion}).`,
        "Para atualizar, execute:",
        `  npm ${installArgs.join(" ")}`,
        "Ou rode novamente com --yes para que o CLI execute a atualizacao por voce.",
        "Se um agente de IA estiver executando este comando, ele deve pedir aprovacao explicita do usuario antes de usar --yes."
      ].join("\n"),
      currentVersion: input.currentVersion,
      latestVersion,
      source,
      checkedAt
    };
  }

  const invocation = resolveNpmInvocation(installArgs);
  if ("error" in invocation) {
    return {
      updateAvailable: true,
      message:
        "Nao foi possivel montar um comando seguro para instalar via npm neste ambiente Windows " +
        `(argumentos contem caracteres nao permitidos). Execute manualmente: npm ${installArgs.join(" ")}`,
      currentVersion: input.currentVersion,
      latestVersion,
      source,
      checkedAt,
      installed: false,
      errorCode: "UNSAFE_ARGS"
    };
  }

  hooks.onInstalling?.();
  try {
    await execFileAsync(invocation.file, invocation.args, { shell: invocation.shell });
  } catch (error) {
    const execError = error as NodeJS.ErrnoException;

    if (execError.code === "ENOENT") {
      return {
        updateAvailable: true,
        message:
          "npm nao foi encontrado neste ambiente. Verifique se o Node.js/npm esta instalado e no PATH, " +
          `e execute manualmente: npm ${installArgs.join(" ")}`,
        currentVersion: input.currentVersion,
        latestVersion,
        source,
        checkedAt,
        installed: false,
        errorCode: "NPM_NOT_FOUND"
      };
    }

    if (execError.code === "EACCES" || execError.code === "EPERM") {
      return {
        updateAvailable: true,
        message: [
          `Sem permissao para instalar globalmente ${PACKAGE_NAME}.`,
          "Configure um diretorio de instalacao global no seu usuario (uma vez, sem sudo):",
          "  npm config set prefix ~/.npm-global && export PATH=~/.npm-global/bin:$PATH",
          `Depois, execute novamente: ${CLI_BIN_NAME} update --yes`
        ].join("\n"),
        currentVersion: input.currentVersion,
        latestVersion,
        source,
        checkedAt,
        installed: false,
        errorCode: "EACCES"
      };
    }

    return {
      updateAvailable: true,
      message: `Falha ao instalar via npm: ${execError.message ?? String(error)}`,
      currentVersion: input.currentVersion,
      latestVersion,
      source,
      checkedAt,
      installed: false,
      errorCode: "NPM_FAILED"
    };
  }

  return {
    updateAvailable: true,
    message: `Atualizado para a versao ${latestVersion} com sucesso.`,
    currentVersion: input.currentVersion,
    latestVersion,
    source,
    checkedAt,
    installed: true
  };
}
