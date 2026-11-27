# Plano: Instalação de templates e paths cross-platform

> O `1flow-sdlc init` não distribui `.github/templates/dod` e `.github/templates/checkpoint` porque o manifesto não declara templates e o pacote npm não os empacota; além disso, os agentes citam o template por caminho relativo sem regra de resolução, o que falha em Windows. A correção declara os templates no manifesto (com dependências amarradas aos agentes/skill consumidores), inclui `.github/templates` no pacote, adiciona uma regra explícita de resolução de path nos agentes/skill e cria testes de regressão.

**Branch**: `feature/LBCO-1398` | **Data**: 2026-11-11 | **Requisito/Spec**: análise da conversa com `fiserv-ask` (Jira `LBCO-1398` indisponível — circuito aberto, sem cache)
**Classificação de Risco**: 🟢 Baixo
**ADR necessário**: Não — reutiliza o mecanismo `dependencies` já decidido em ADR-0005 (`docs/adr/0005-dependencias-transitivas-presets.md`)
**Task Context**: Nenhum (sem arquivo local `LBCO-1398*`; consulta Jira falhou por indisponibilidade)
**Arquivo do plano**: `docs/plans/feature__LBCO-1398_instalacao-templates-e-paths-cross-platform-plan_v1.md` (repo onefiserv-flow-framework)

> Observação de pre-flight: hook `pre-commit` estava ausente em `.git/hooks/pre-commit`; reparado automaticamente via `1flow-sdlc update --target .` (`ok=true`).

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---------|-------------------|-----------------------|
| Linguagem e versão | TypeScript (CommonJS), Node >= 20 | `app/package.json` (`engines.node`, `type`) |
| Dependências principais | Sem dependência de runtime; dev: typescript ^5.8.3, vitest 4.1.5, @vitest/coverage-v8 4.1.5, rimraf ^6.0.1. Nenhuma nova dependência proposta | `app/package.json` |
| Persistência | N/A — CLI copia arquivos para `<target>/.github` | `app/src/copy/copyEngine.ts` |
| Testes e ferramentas | Vitest (`npm test`), build `tsc` (`npm run build`) | `app/package.json`, `app/vitest.config.ts`, `app/tests/` |
| Plataforma e tipo de projeto | CLI npm `1flow-sdlc` (pacote `onefiserv-ai-flow` 2.0.14) + assets de governança em `.github/` | `app/package.json`, `app/manifest/assets-manifest.json` |
| Metas de performance | N/A — alteração de dados de manifesto, empacotamento e texto de prompt | — |
| Restrições | Deve funcionar em Windows, Linux e macOS; não alterar comportamento de presets já existentes além de adicionar templates | relato do usuário |
| Escala e escopo | Manifesto, `package.json`, 3 agentes, 1 skill, testes, CHANGELOG, Install-doc | caminhos abaixo |

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|------------------------|---------------------------|-------------------------|-----------------|
| GR-SEC-01 (sem secrets) | Templates contêm apenas estrutura | Conforme | Nenhuma |
| GR-SEC-03 (sem PII/PCI em logs) | Sem logging novo | N/A — sem código de log | Nenhuma |
| GR-OPS-07 (logging estruturado) | Sem logging novo | N/A | Nenhuma |
| GR-OPS-01 (OpenAPI) | Sem endpoint | N/A | Nenhuma |
| GR-OPS-03 (resiliência) | Sem integração externa nova | N/A | Nenhuma |
| `agent-model-policy.instructions.md` (edição de `.agent.md`) | Campo `model:` não será alterado | Conforme | Não tocar frontmatter |
| Context budget (`AGENTS.md`) | Regra deve evitar instruction `applyTo: "**"` | Conforme — regra por arquivo (decisão do usuário) | Fase 3 |

## Arquitetura da Solução

**Mudança arquitetural**: Não — nenhum componente, fronteira ou fluxo novo; apenas dados do manifesto, lista de empacotamento e texto de prompts. O pipeline `resolveSelection → collectAssetFiles → copySelectedAssets` permanece inalterado.

**Arquitetura atual**:
- `app/manifest/assets-manifest.json`: `assetGroups` = `agents`, `instructions`, `skills`, `hooks`, `prompts`; preset `all` lista os mesmos 5; nenhum preset ou dependência referencia `templates/...`.
- `app/package.json` `files`: inclui `.github/agents|hooks|instructions|prompts|skills` — **`.github/templates` não é empacotado**, então o tarball publicado não contém os templates mesmo que o manifesto os referencie (`app/scripts/prepare-package-assets.js` copia `.github` inteiro, mas `files` filtra).
- Agentes/skill citam `.github/templates/...` como caminho relativo em prosa, sem instrução de como resolvê-lo; em Windows o agente não localiza o arquivo.

**Arquitetura proposta**: mesma arquitetura, com:
1. Grupo `templates` no manifesto + inclusão no preset `all`.
2. `dependencies` amarrando os templates aos assets consumidores (fechamento transitivo já existente em `app/src/presets/resolveSelection.ts`).
3. `.github/templates` em `files` do `package.json`.
4. Regra textual de resolução de path portável nos arquivos consumidores.

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---------------------|------------------|---------------------|---------------------------|
| `app/manifest/assets-manifest.json` | Catálogo de assets/presets/dependências | alterado | consumido por `loadManifest`/`resolveSelection` |
| `app/package.json` | Conteúdo do tarball npm | alterado (`files`) | `npm pack`/`npm publish` |
| `.github/agents/fiserv-dod.agent.md` | Orquestrador DoD | alterado (texto) | lê templates dod e checkpoint |
| `.github/agents/fiserv-plan.agent.md` | Planejamento | alterado (texto) | lê template checkpoint |
| `.github/agents/fiserv-implementation.agent.md` | Implementação | alterado (texto) | lê template checkpoint |
| `.github/skills/task-context-discovery/SKILL.md` | Protocolo de contexto/checkpoint | alterado (texto) | lê template checkpoint |
| `app/src/**` | Lógica do CLI | preservado | — |

**Fluxos e contratos**: `init --preset X` → `resolveSelection` adiciona dependências transitivas (templates) → `collectAssetFiles` coleta `.github/templates/...` → `copySelectedAssets` grava em `<target>/.github/templates/...`. Formato do manifesto inalterado (já suporta `dependencies`).
**Aspectos transversais**: N/A — sem auth, dados sensíveis, rede ou logs novos.
**Compatibilidade e transição**: aditivo. Repositórios já instalados recebem os templates ao re-executar `1flow-sdlc init` (decisão do usuário), documentado no CHANGELOG e Install-doc. `update` continua apenas reparando hooks.
**Decisões e alternativas**:
- Escolhido `dependencies` por asset consumidor (auto-sustentável para todos os presets seletivos) em vez de editar cada preset manualmente.
- Escolhida regra textual por arquivo em vez de instruction global `applyTo: "**"` (custo de tokens em 100% dos turnos).
- Rejeitado embutir caminho absoluto no texto (não portável entre máquinas).

### Diagrama de Arquitetura

N/A — sem mudança arquitetural (alteração de dados de manifesto, empacotamento e texto de prompts; componentes e fluxos preservados).

## Estrutura do Projeto

```text
onefiserv-flow-framework/
├── .github/
│   ├── agents/
│   │   ├── fiserv-dod.agent.md              # alterado — regra de resolução de path (L138, L212)
│   │   ├── fiserv-plan.agent.md             # alterado — regra de resolução de path (L105)
│   │   └── fiserv-implementation.agent.md   # alterado — regra de resolução de path (L137)
│   ├── skills/
│   │   └── task-context-discovery/SKILL.md  # alterado — regra de resolução de path (L192)
│   └── templates/
│       ├── dod/fiserv-dod-report.template.json          # existente — passa a ser distribuído
│       └── checkpoint/task-checkpoint.template.md       # existente — passa a ser distribuído
├── app/
│   ├── manifest/assets-manifest.json        # alterado — assetGroups.templates, preset all, dependencies
│   ├── package.json                         # alterado — files += ".github/templates"
│   ├── docs/Install-doc.md                  # alterado — templates distribuídos + re-executar init
│   └── tests/
│       ├── manifestIntegrity.test.ts        # alterado — testes de templates/dependências/referências
│       └── cliDistGate.test.ts              # alterado — files cobre todo assetGroup
└── CHANGELOG.md                             # alterado — seção Corrigido
```

**Decisão de estrutura**: templates permanecem em `.github/templates/` (local já referenciado por todos os consumidores e já coberto por `normalizeRelativeAssetPath`); nenhum diretório novo.
**Artefatos do plano**: `/memories/session/plan.md` e `docs/plans/feature__LBCO-1398_instalacao-templates-e-paths-cross-platform-plan_v1.md`.

## Controle de Complexidade

N/A — sem complexidade adicional; reutiliza mecanismos existentes.

## Fases de Implementação

### Fase 1 — Declarar templates no manifesto

**Objetivo e critérios de aceite atendidos**: CA-01, CA-02
**Pré-requisitos**: nenhum

1. Em `app/manifest/assets-manifest.json`, adicionar em `assetGroups` o grupo `templates` apontando para `templates`.
2. Adicionar `templates` à lista do preset `all` (*depende do passo 1*). Necessário porque `all` seleciona diretórios inteiros (`agents`), o que não dispara `dependencies` chaveadas por arquivo.
3. Adicionar em `dependencies` (*paralelo com 1-2*):
   - `agents/fiserv-dod.agent.md` → `templates/dod/fiserv-dod-report.template.json`, `templates/checkpoint/task-checkpoint.template.md`
   - `agents/fiserv-plan.agent.md` → `templates/checkpoint/task-checkpoint.template.md`
   - `agents/fiserv-implementation.agent.md` → `templates/checkpoint/task-checkpoint.template.md`
   - `skills/task-context-discovery` → `templates/checkpoint/task-checkpoint.template.md`
4. Não editar presets individuais — `cucumber`, `qa`, `backend-java`, `frontend-react` e `bankworks` herdam via fechamento transitivo.

**Arquivos a modificar**
- `app/manifest/assets-manifest.json` — `assetGroups`, `presets.all`, `dependencies`

**Verificação**
- `cd app && npm test` — testes existentes de `manifestIntegrity.test.ts` (existência de entradas de `dependencies` sob `.github`) passam.
- `node dist/cli/index.js init --preset backend-java --target <dir-temp> --dry-run` lista `templates/dod/...` e `templates/checkpoint/...`.

---

### Fase 2 — Empacotar `.github/templates` no npm

**Objetivo e critérios de aceite atendidos**: CA-03
**Pré-requisitos**: nenhum (*paralelo com Fase 1*)

1. Em `app/package.json`, incluir `.github/templates` no array `files`.

**Arquivos a modificar**
- `app/package.json` — `files`

**Verificação**
- `cd app && npm pack --dry-run` lista `.github/templates/dod/fiserv-dod-report.template.json` e `.github/templates/checkpoint/task-checkpoint.template.md`.

---

### Fase 3 — Regra de resolução de path portável nos consumidores

**Objetivo e critérios de aceite atendidos**: CA-04
**Pré-requisitos**: nenhum (*paralelo com Fases 1-2*)

1. Em cada ponto que cita um template, manter o caminho relativo com `/` e acrescentar a regra (mesmo texto em todos os arquivos):
   - O caminho é relativo à **raiz do repositório/workspace atual**; antes de ler, resolva para caminho absoluto usando a raiz do workspace e o separador nativo do SO (ex.: Windows `C:\...\.github\templates\dod\fiserv-dod-report.template.json`; Linux/macOS `/.../.github/templates/dod/fiserv-dod-report.template.json`).
   - Leia com a ferramenta de leitura de arquivo do editor — não use comandos de shell (`cat`, `type`, `Get-Content`) com o caminho relativo.
   - Se não encontrar, localize por busca de arquivo pelo nome (`**/fiserv-dod-report.template.json` / `**/task-checkpoint.template.md`) antes de concluir que o template está ausente.
   - Se continuar ausente, informar que o template não foi instalado e orientar re-executar `1flow-sdlc init`.
2. Em `fiserv-dod.agent.md`, na seção "Contrato JSON obrigatório do DoD" (L212), explicitar que o template deve ser **lido** antes de gerar o JSON.
3. Não alterar frontmatter (`model:`, `handoffs`) dos agentes.

**Arquivos a modificar**
- `.github/agents/fiserv-dod.agent.md` — L138 (checkpoint) e L212 (template JSON)
- `.github/agents/fiserv-plan.agent.md` — L105 (checkpoint)
- `.github/agents/fiserv-implementation.agent.md` — L137 (checkpoint)
- `.github/skills/task-context-discovery/SKILL.md` — L192 (checkpoint)

**Verificação**
- Busca por `.github/templates/` em `.github/agents` e `.github/skills` — toda ocorrência acompanha a regra de resolução.
- Teste manual em Windows: invocar `@fiserv-dod` em repo instalado via `init` e confirmar leitura do template JSON sem informar caminho absoluto manualmente.
- Repetir em macOS/Linux para confirmar ausência de regressão.

---

### Fase 4 — Testes de regressão

**Objetivo e critérios de aceite atendidos**: CA-01, CA-02, CA-03, CA-05
**Pré-requisitos**: Fases 1 e 2

1. `app/tests/manifestIntegrity.test.ts`:
   - Resolver o preset `all` e cada preset que contenha `agents/fiserv-dod.agent.md` e afirmar a presença dos dois templates em `selectedAssets` (positivo).
   - Para cada arquivo em `.github/agents/*.agent.md` e `.github/skills/**/SKILL.md`, extrair referências `.github/templates/<...>` e afirmar: (a) o arquivo existe; (b) está declarado em `dependencies` do asset que o referencia (agente: `agents/<arquivo>`; skill: `skills/<nome>`). Previne nova referência sem distribuição.
   - Preset sem consumidores (`zephyr-qtest-migration`) não deve arrastar templates (negativo/regressão).
2. `app/tests/cliDistGate.test.ts`: afirmar que todo grupo de `assetGroups` tem `.github/<grupo>` em `files` do `package.json` (previne grupo no manifesto sem empacotamento).
3. Opcional, mesmo arquivo: `collectAssetFiles` em fixture com `templates/dod/x.json` retorna `relativeAssetPath` com `/` (já coberto por `normalizeRelativeAssetPath`; verificar se `copyEngine.int.test.ts` já cobre antes de duplicar).

**Arquivos a modificar**
- `app/tests/manifestIntegrity.test.ts` — novos casos
- `app/tests/cliDistGate.test.ts` — novo caso

**Verificação**
- `cd app && npm test` — todos verdes; ao reverter temporariamente a Fase 1 ou 2, os novos testes falham (prova de que detectam a regressão).

---

### Fase 5 — Documentação de release

**Objetivo e critérios de aceite atendidos**: CA-06
**Pré-requisitos**: Fases 1-4

1. `CHANGELOG.md` → `Unreleased` → `### Corrigido`: templates DoD/checkpoint não instalados (manifesto + `files`) e regra de resolução de path cross-platform; instrução para repos existentes re-executarem `1flow-sdlc init`.
2. `app/docs/Install-doc.md`: mencionar o grupo `templates` (`.github/templates`) e as dependências automáticas dos agentes `fiserv-dod`/`fiserv-plan`/`fiserv-implementation` e da skill `task-context-discovery`; seção de migração "re-executar `init`".

**Arquivos a modificar**
- `CHANGELOG.md`
- `app/docs/Install-doc.md`

**Verificação**
- Revisão textual; links relativos válidos.

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas todas as fases acima, invocar **obrigatoriamente**:
   ```
   @fiserv-dod Valide o DoD desta tarefa: Instalação de templates e paths cross-platform (LBCO-1398)
   ```
   Ou usar o botão **✅ Validate DoD** no agente `fiserv-plan`.
2. Aguardar decisão **APROVADO ✅** — sem aprovação, a tarefa não está concluída
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e re-invocar `@fiserv-dod`

---

## Rastreabilidade e Estratégia de Testes

| Requisito / critério de aceite | Fase / arquivos | Nível e cenário de teste | Comando / evidência esperada |
|-------------------------------|----------------|-------------------------|-----------------------------|
| CA-01 `init --preset all` instala `.github/templates/dod` e `/checkpoint` | F1, F4 — manifesto, `manifestIntegrity.test.ts` | Unitário: resolução de `all` contém `templates` | `npm test` verde |
| CA-02 presets seletivos com `fiserv-dod`/`fiserv-plan`/`fiserv-implementation`/`task-context-discovery` instalam os templates necessários | F1, F4 | Unitário: fechamento transitivo por preset; negativo em `zephyr-qtest-migration` | `npm test`; `init --dry-run` lista templates |
| CA-03 pacote npm contém `.github/templates` | F2, F4 — `package.json`, `cliDistGate.test.ts` | Unitário: `files` cobre todo assetGroup | `npm pack --dry-run` lista os 2 arquivos |
| CA-04 agentes localizam o template em Windows, Linux e macOS | F3 | Manual cross-OS com `@fiserv-dod` | Template lido sem caminho absoluto manual |
| CA-05 toda referência `.github/templates/...` em agentes/skills é distribuída | F4 | Unitário: varredura de referências × `dependencies` | `npm test` verde |
| CA-06 presets/instalações existentes sem regressão e migração documentada | F1, F5 | Regressão: suíte existente | `npm test` verde; CHANGELOG/Install-doc atualizados |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|----------|------------|----------------|
| 1 | Cobertura ≥ 90% | ✅ | `cd app && npx vitest run --coverage` — sem regressão; nenhum código em `app/src` alterado |
| 2 | Segurança | ✅ sempre | `@fiserv-security` — GR-SEC-01..07 (sem secrets nos templates) |
| 3 | Resiliência | N/A | Sem integração externa |
| 4 | OpenAPI | N/A | Sem endpoint REST |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer` — zero [BLOCKING] |
| 6 | TechDocs | ✅ sempre | `@fiserv-techdocs` — `app/docs/Install-doc.md` e CHANGELOG atualizados |

> ⚠️ **Gate obrigatório**: ao concluir todas as fases, execute a **Fase Final — Validação DoD** acima ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `installer-templates`
**O que documentar**:
- Grupo `templates` no manifesto e dependências automáticas por agente/skill
- Regra de resolução de path portável para templates
- Migração: re-executar `1flow-sdlc init` em repos já instalados

**Arquivo principal**: `app/docs/Install-doc.md` (documentação existente do instalador)
**Atualizar também**: `CHANGELOG.md`

> Após a implementação: **📄 Generate TechDocs** (botão acima)

---

## Riscos e Guardrails

| Item | Detalhe |
|------|---------|
| Guardrails aplicáveis | GR-SEC-01 (templates sem segredos) |
| ADR necessário | Não — reutiliza ADR-0005 |
| Escalação | Nenhuma |
| SLO impact | Baixo — mudança aditiva no instalador |
| Risco: conflito em repos que já têm `.github/templates` customizado | Mitigado pela política de conflito existente (`ask`/`skip`/`overwrite`/`abort`) do `copyEngine` |
| Risco: regra textual não seguida pelo modelo em Windows | Mitigado pelo fallback de busca por nome; validação manual cross-OS na Fase 3 |

---

## Fluxo SDLC desta Tarefa

```
fiserv-plan (este plano)
  ↓ ▶ Start Implementation
fiserv-implementation (implementação SDLC)
  ↓ ✅ Validate DoD
fiserv-dod  →  fiserv-tester → fiserv-security → fiserv-reviewer → fiserv-techdocs
  ↓ 🚀 Release Check
fiserv-release
```

---

## Decisões e Escopo

- **Incluído**: grupo `templates` no manifesto, preset `all`, `dependencies` dos consumidores, `files` do pacote, regra de path portável em 3 agentes + 1 skill, testes de regressão, CHANGELOG e Install-doc.
- **Excluído deliberadamente**: `templates/dod/README.md` da raiz (referenciado pelo `fiserv-dod` L173, fora de `.github`, não distribuído) — fora do escopo por decisão do usuário; `1flow-sdlc update` copiar templates ausentes (repos existentes re-executam `init`); contagem de templates do `doctor` (conta `templates/` da raiz por design documentado).
- **Suposições**: o modelo do Copilot consegue resolver caminhos quando instruído explicitamente e tem ferramenta de busca por nome disponível; critérios de aceite CA-01..06 derivados da análise (Jira indisponível no momento do planejamento).
