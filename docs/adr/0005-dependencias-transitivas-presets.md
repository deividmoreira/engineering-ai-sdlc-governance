# ADR-0005: Dependências transitivas entre assets do manifesto de instalação

**Data**: 2026-09-18
**Status**: Aceito
**Contexto**: `onefiserv-flow-framework` (app/src/presets/resolveSelection.ts, app/manifest/assets-manifest.json)
**Decisores**: Time de plataforma AI SDLC
**Spike relacionado**: auditoria de harness engineering (sessão 2026-09-18)

---

## Contexto e problema

Presets seletivos do CLI (`backend-java`, `frontend-react`, `cucumber`, `bankworks`) listam agentes, skills, instructions e hooks individualmente. Hooks têm um requisito estrutural não documentado no schema: cada pasta `hooks/<nome>/` depende de um arquivo de registro raiz `hooks/<nome>.json` para ser reconhecida pelo dispatcher (`pre-commit-dispatcher.sh`). Auditoria confirmou que presets seletivos omitiam esse registro (ex.: `hooks/dod-gate` sem `hooks/dod-gate.json`), produzindo uma instalação que passava no `doctor` mas não funcionava em tempo de execução — falso positivo de instalação completa.

**Drivers de decisão**:
- Nenhum campo do schema `AssetsManifest` expressava relação de dependência entre entradas
- Autores de novo preset não tinham como saber, sem inspecionar `resolveSelection.ts`/`collectFiles.ts`, que um hook exige seu registro JSON
- Excluir um asset explicitamente (`--exclude`) enquanto outro preset ainda depende dele deveria ser um erro explícito, não uma remoção silenciosa

---

## Decisão

1. **Campo opcional `dependencies: Record<string, string[]>`** adicionado a `AssetsManifest` (`app/src/manifest/types.ts`), mapeando um asset para a lista de assets que ele exige. Ausência do campo preserva compatibilidade retroativa total — nenhum preset existente sem dependências é afetado.
2. **Fechamento transitivo (DFS)** em `resolveSelection.ts`: após resolver presets + includes, cada asset selecionado tem suas dependências resolvidas recursivamente (`resolveDependencyClosure`), com detecção de ciclo via conjuntos `visiting`/`resolved` — um ciclo produz um erro explicativo, nunca um loop infinito ou uma seleção parcial silenciosa.
3. **Exclusão conflitante é erro, não remoção silenciosa.** Se `--exclude` remove um asset do qual outro asset selecionado ainda depende transitivamente (via `transitiveDependenciesOf`, versão iterativa usada só para checagem de conflito), a resolução retorna um erro explicativo em vez de quebrar a garantia de dependência ou ignorar a exclusão pedida pelo usuário.
4. **`loadManifest.ts` valida a forma do campo** antes de qualquer resolução: `dependencies` deve ser um objeto cujas chaves mapeiam para arrays de string; formato inválido falha o carregamento do manifesto com mensagem explícita, nunca silenciosamente ignorado.

---

## Alternativas consideradas

| Opção | Prós | Contras |
|-------|------|---------|
| Exigir que cada preset liste manualmente todos os arquivos de registro (`hooks/*.json`) que usa | Zero mudança de schema | Já era o estado anterior — é exatamente a causa raiz do bug (fácil de esquecer, sem validação automática) |
| Empacotar sempre a pasta `hooks/` inteira quando qualquer hook for selecionado | Elimina a necessidade de fechamento de dependência | Contradiz o propósito de presets seletivos (instalar só o necessário); infla instalações mínimas |
| Fechamento transitivo genérico via campo `dependencies` (escolhido) | Resolve a causa raiz uma vez, extensível a qualquer tipo de asset (não só hooks); testável isoladamente | Novo conceito no schema que autores de preset precisam entender; exige manter o grafo de dependências atualizado manualmente no manifesto |

---

## Consequências

**Positivas**:
- Bug de instalação incompleta (hook sem registro JSON) eliminado por construção — testado via `manifestIntegrity.test.ts` (todo preset seletivo resolve com o registro `hooks/*.json` correspondente).
- Mecanismo genérico: qualquer novo asset com relação de dependência (não apenas hooks) pode declarar `dependencies` sem mudança de código.
- Exclusão conflitante vira erro explícito em vez de instalação quebrada silenciosa.

**Negativas / Riscos**:
- `dependencies` é mantido manualmente no manifesto — nenhuma verificação automática detecta uma dependência real do código que não foi declarada (só valida o que **está** declarado).
- Cobertura de teste atual do fechamento cobre profundidade 1 e ciclo direto; cadeias transitivas de profundidade ≥ 2 (A→B→C) e dependências compartilhadas (diamante) ainda não têm teste dedicado — registrado como débito de teste, não de design.
- Duas mudanças estruturais (esta e o checkpoint durável de [ADR-0004](0004-checkpoint-durvel-e-cache-multiroot.md)) foram implementadas na mesma branch por conveniência operacional — dificulta isolar rollback de uma sem a outra; recomendado separar em branches distintas em entregas futuras.

---

## Referências

- [ADR-0004 — Checkpoint durável e cache multi-root](0004-checkpoint-durvel-e-cache-multiroot.md)
- [app/src/presets/resolveSelection.ts](../../app/src/presets/resolveSelection.ts)
- [app/src/manifest/loadManifest.ts](../../app/src/manifest/loadManifest.ts)
- [app/tests/resolveSelection.test.ts](../../app/tests/resolveSelection.test.ts)
- [app/tests/manifestIntegrity.test.ts](../../app/tests/manifestIntegrity.test.ts)
