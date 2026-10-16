import { checkGitHooks, ensureGitHooks, usageTelemetryInstallerExists, type GitHooksResult } from "../hooks/gitHooks";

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
}

// Reconciliacao local explicita (update --target <repo>), separada da atualizacao global do
// pacote npm (runSelfUpdate). Garante/repara os hooks de Git do repositorio alvo mesmo quando
// o CLI ja esta na ultima versao — nunca sobrescreve .github nem reinstala assets; apenas a
// cadeia de hooks (ver docs/adr/0009-instalacao-verificavel-de-hooks.md).
export async function runLocalUpdate(input: RunLocalUpdateInput): Promise<RunLocalUpdateResult> {
  const { targetRoot, checkOnly } = input;

  const applicable = await usageTelemetryInstallerExists(targetRoot);
  if (!applicable) {
    return {
      targetRoot,
      applicable: false,
      ok: true,
      message: `Repositorio alvo (${targetRoot}) nao distribui a cadeia de telemetria (hooks/usage-telemetry ausente) — nada a reconciliar.`,
      hooks: null
    };
  }

  const hooks = checkOnly ? await checkGitHooks(targetRoot) : await ensureGitHooks(targetRoot);
  const message = hooks.ok
    ? `Hooks de Git verificados/reparados com sucesso em ${targetRoot}.`
    : `Falha ao ${checkOnly ? "verificar" : "reparar"} os hooks de Git em ${targetRoot}. Detalhe: ${hooks.output || "motivo nao informado"}`;

  return {
    targetRoot,
    applicable: true,
    ok: hooks.ok,
    message,
    hooks
  };
}
