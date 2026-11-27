import { ensureGitattributesBlock, type EnsureGitattributesBlockResult } from "../gitattributes/managedBlock";
import { checkGitHooks, ensureGitHooks, usageTelemetryInstallerExists, type GitHooksResult } from "../hooks/gitHooks";
import { readInstallReceipt } from "../receipt/installReceipt";

export interface RunLocalUpdateInput {
  targetRoot: string;
  /** true (--check): somente verifica, nunca escreve. */
  checkOnly: boolean;
}

export interface RunLocalUpdateResult {
  targetRoot: string;
  /** false quando o repositorio alvo nao distribui a cadeia de telemetria (nada a reconciliar). */
  applicable: boolean;
  ok: boolean;
  message: string;
  hooks: GitHooksResult | null;
  /** null quando o repositorio alvo nao foi instalado por este CLI (sem recibo) — nada a verificar. */
  gitattributes: EnsureGitattributesBlockResult | null;
}

// Reconciliacao local explicita (update --target <repo>), separada da atualizacao global do
// pacote npm (runSelfUpdate). Garante/repara os hooks de Git do repositorio alvo mesmo quando
// o CLI ja esta na ultima versao — nunca sobrescreve .github nem reinstala assets; apenas a
// cadeia de hooks (ver docs/adr/0009-instalacao-verificavel-de-hooks.md) e o bloco gerenciado
// no .gitattributes da raiz (ver docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md).
export async function runLocalUpdate(input: RunLocalUpdateInput): Promise<RunLocalUpdateResult> {
  const { targetRoot, checkOnly } = input;

  // Bloco de encoding/EOL: so faz sentido quando o repositorio alvo ja foi
  // instalado por este CLI (ha recibo de instalacao) — independe de o preset
  // escolhido incluir a cadeia de telemetria ou nao.
  const receipt = await readInstallReceipt(targetRoot);
  const gitattributes = receipt
    ? await ensureGitattributesBlock(targetRoot, { checkOnly }).catch(
        (error): EnsureGitattributesBlockResult => ({
          status: "error",
          path: targetRoot,
          detail: error instanceof Error ? error.message : String(error)
        })
      )
    : null;

  const applicable = await usageTelemetryInstallerExists(targetRoot);
  if (!applicable) {
    return {
      targetRoot,
      applicable: false,
      ok: gitattributes === null || gitattributes.status !== "error",
      message: `Repositorio alvo (${targetRoot}) nao distribui a cadeia de telemetria (hooks/usage-telemetry ausente) — nada a reconciliar.`,
      hooks: null,
      gitattributes
    };
  }

  const hooks = checkOnly ? await checkGitHooks(targetRoot) : await ensureGitHooks(targetRoot);
  const message = hooks.ok
    ? `Hooks de Git verificados/reparados com sucesso em ${targetRoot}.`
    : `Falha ao ${checkOnly ? "verificar" : "reparar"} os hooks de Git em ${targetRoot}. Detalhe: ${hooks.output || "motivo nao informado"}`;

  return {
    targetRoot,
    applicable: true,
    ok: hooks.ok && (gitattributes === null || gitattributes.status !== "error"),
    message,
    hooks,
    gitattributes
  };
}
