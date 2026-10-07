import { normalizeRelativeAssetPath } from "../utils/path";
import type { AssetsManifest } from "../manifest/types";

export interface ResolveSelectionInput {
  manifest: AssetsManifest;
  presets: string[];
  includes: string[];
  excludes: string[];
}

export interface ResolveSelectionResult {
  selectedAssets: string[];
  errors: string[];
}

function shouldExclude(asset: string, exclusions: Set<string>): boolean {
  for (const exclusion of exclusions) {
    if (asset === exclusion || asset.startsWith(`${exclusion}/`)) {
      return true;
    }
  }
  return false;
}

/**
 * Resolve o fechamento transitivo de dependencias declaradas em `manifest.dependencies`,
 * adicionando ao conjunto `selected` (in-place) toda dependencia obrigatoria de qualquer asset
 * ja selecionado. Um preset que lista apenas `hooks/dod-gate` (a pasta de scripts) passa a
 * arrastar automaticamente `hooks/dod-gate.json` (o registro raiz que o editor le para
 * descobrir os eventos do hook) sem que o mantenedor do preset precise lembrar disso.
 *
 * Detecta ciclos (A depende de B que depende de A) e reporta em `errors` sem lancar excecao —
 * o asset envolvido no ciclo e mantido na selecao (evita quebrar o restante da resolucao), mas
 * o problema fica visivel para quem mantem o manifesto.
 */
function resolveDependencyClosure(
  selected: Set<string>,
  dependencies: Record<string, string[]>,
  errors: string[]
): void {
  const visiting = new Set<string>();
  const resolved = new Set<string>();

  function visit(asset: string, chain: string[]): void {
    if (resolved.has(asset)) {
      return;
    }
    if (visiting.has(asset)) {
      errors.push(`Ciclo de dependencias detectado: ${[...chain, asset].join(" -> ")}`);
      return;
    }
    visiting.add(asset);
    for (const dependency of dependencies[asset] ?? []) {
      selected.add(dependency);
      visit(dependency, [...chain, asset]);
    }
    visiting.delete(asset);
    resolved.add(asset);
  }

  for (const asset of [...selected]) {
    visit(asset, []);
  }
}

/** Todas as dependencias transitivas de `asset` (nao inclui o proprio `asset`). */
function transitiveDependenciesOf(asset: string, dependencies: Record<string, string[]>): Set<string> {
  const result = new Set<string>();
  const stack = [...(dependencies[asset] ?? [])];
  while (stack.length > 0) {
    const next = stack.pop() as string;
    if (result.has(next)) {
      continue;
    }
    result.add(next);
    stack.push(...(dependencies[next] ?? []));
  }
  return result;
}

export function resolveSelection(input: ResolveSelectionInput): ResolveSelectionResult {
  const errors: string[] = [];
  const selected = new Set<string>();

  for (const preset of input.presets) {
    const mapped = input.manifest.presets[preset];
    if (!mapped) {
      errors.push(`Preset inexistente: ${preset}`);
      continue;
    }
    for (const asset of mapped) {
      selected.add(asset);
    }
  }

  for (const include of input.includes) {
    try {
      selected.add(normalizeRelativeAssetPath(include));
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      errors.push(`Include invalido '${include}': ${message}`);
    }
  }

  const dependencies = input.manifest.dependencies ?? {};
  resolveDependencyClosure(selected, dependencies, errors);

  const exclusions = new Set<string>();
  for (const exclude of input.excludes) {
    try {
      exclusions.add(normalizeRelativeAssetPath(exclude));
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      errors.push(`Exclude invalido '${exclude}': ${message}`);
    }
  }

  // Um exclude que remove um asset ainda exigido (como dependencia obrigatoria) por outro
  // asset que permanece selecionado nunca e aplicado silenciosamente: o asset e mantido e o
  // conflito e reportado, para que o exclude do(s) asset(s) dependente(s) seja explicito.
  const finalAssets = [...selected].filter((asset) => {
    if (!shouldExclude(asset, exclusions)) {
      return true;
    }
    const dependents = [...selected].filter(
      (candidate) => candidate !== asset
        && !shouldExclude(candidate, exclusions)
        && transitiveDependenciesOf(candidate, dependencies).has(asset)
    );
    if (dependents.length > 0) {
      errors.push(
        `Exclusao conflitante: '${asset}' e dependencia obrigatoria de ${dependents.map((dependent) => `'${dependent}'`).join(", ")} e nao foi removida. Exclua tambem o(s) asset(s) dependente(s) se a intencao e remove-lo.`
      );
      return true;
    }
    return false;
  });
  finalAssets.sort((a, b) => a.localeCompare(b));

  return {
    selectedAssets: finalAssets,
    errors
  };
}
