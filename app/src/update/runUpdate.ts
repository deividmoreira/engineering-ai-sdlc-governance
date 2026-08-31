import { execFile } from "node:child_process";
import { promisify } from "node:util";
import { PACKAGE_NAME, REGISTRY_FETCH_TIMEOUT_MS } from "./constants";
import { isNewerVersion } from "./semver";
import { resolveLatestVersion } from "./versionResolver";

const execFileAsync = promisify(execFile);

// Restringe a versao usada como argumento de processo (mitiga command injection).
const VALID_VERSION_PATTERN = /^[0-9A-Za-z.\-+]+$/;

export interface RunSelfUpdateInput {
  currentVersion: string;
  registryUrl: string;
  checkOnly: boolean;
  assumeYes: boolean;
}

export interface RunSelfUpdateResult {
  updateAvailable: boolean;
  message: string;
}

export async function runSelfUpdate(input: RunSelfUpdateInput): Promise<RunSelfUpdateResult> {
  const latestVersion = await resolveLatestVersion(input.registryUrl, PACKAGE_NAME, REGISTRY_FETCH_TIMEOUT_MS);

  if (!latestVersion) {
    return {
      updateAvailable: false,
      message: `Nao foi possivel consultar o registry '${input.registryUrl}'. Verifique a URL e a conectividade.`
    };
  }

  if (!isNewerVersion(input.currentVersion, latestVersion)) {
    return {
      updateAvailable: false,
      message: `Voce ja esta na versao mais recente (${input.currentVersion}).`
    };
  }

  if (input.checkOnly) {
    return {
      updateAvailable: true,
      message:
        `Nova versao disponivel: ${latestVersion} (atual: ${input.currentVersion}). ` +
        "Execute 'onefiserv-ai-flow update --yes' para atualizar."
    };
  }

  if (!VALID_VERSION_PATTERN.test(latestVersion)) {
    return {
      updateAvailable: true,
      message: `Versao retornada pelo registry e invalida: '${latestVersion}'. Atualizacao abortada por seguranca.`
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
      ].join("\n")
    };
  }

  await execFileAsync("npm", installArgs, { shell: false });

  return {
    updateAvailable: true,
    message: `Atualizado para a versao ${latestVersion} com sucesso.`
  };
}
