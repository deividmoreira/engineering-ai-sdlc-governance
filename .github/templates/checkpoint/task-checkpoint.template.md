# Template: Checkpoint durável de task

## O que é este template

Checkpoint mínimo e versionável do progresso de uma task, permitindo retomar o trabalho em uma **nova sessão de chat sem depender do transcript da conversa anterior**. Complementa (não substitui) o arquivo de contexto gerado pelo backend (`<TASK-KEY>-task.context.md`).

Decisão de design: [ADR-0004](../../../docs/adr/0004-checkpoint-durvel-e-cache-multiroot.md). Protocolo completo de leitura/escrita: [task-context-discovery/SKILL.md](../../skills/task-context-discovery/SKILL.md).

---

## Convenção de arquivo

- Caminho: `docs/contexts/task/<FEATURE-KEY>/<TASK-KEY>-checkpoint.md` (sibling do `<TASK-KEY>-task.context.md`)
- Versionado no repositório de produto (git), não em `/memories/`
- Atualizado por `fiserv-plan` (criação, ao aprovar o plano), `fiserv-implementation` (ao final de cada fase) e `fiserv-dod` (ao concluir a validação)

## Regras invioláveis

- **Nunca** incluir secret, token, credencial, PII/PCI ou trecho de transcript de conversa
- Registrar apenas fatos objetivos: SHAs, caminhos de arquivo do próprio repositório, comandos executados e resultado resumido
- Ausência ou leitura malformada deste arquivo é **fail-open** — nunca bloqueia plano, implementação ou DoD
- `head_sha` desatualizado em relação ao HEAD atual não invalida o arquivo, mas exige revalidar a seção Evidências antes de reutilizá-la como prova

---

## Arquivo: `task-checkpoint.md`

```markdown
# Checkpoint: [TASK-KEY] — [título curto]

**Repositório**: [nome do repositório]
**Branch**: [nome da branch]
**Última atualização**: [YYYY-MM-DD HH:MM] por [agente que atualizou]
**HEAD validado**: [SHA curto]
**Status geral**: [em andamento | bloqueado | concluído aguardando DoD | aprovado]

## Escopo
[1-3 linhas: o que esta task entrega, referência ao plano/contexto de origem]

## Concluído
- [item objetivo 1]
- [item objetivo 2]

## Pendente
- [item objetivo 1]
- [item objetivo 2]

## Arquivos afetados
- `caminho/arquivo1.ext` — [tipo de mudança em 3-5 palavras]
- `caminho/arquivo2.ext` — [tipo de mudança em 3-5 palavras]

## Evidências
- [comando executado] → [resultado resumido, ex.: "26 testes passaram"]
- [comando executado] → [resultado resumido]

## Decisões
- [decisão tomada e motivo, 1 linha]

## Bloqueios
- [bloqueio ativo, ou "nenhum"]

## Próximo passo
[uma frase objetiva do que fazer a seguir]
```

---

## Exemplo preenchido

```markdown
# Checkpoint: LBCO-927 — União de sessões de telemetria

**Repositório**: onefiserv-flow-ui
**Branch**: feature/harness-telemetry-session-merge
**Última atualização**: 2026-09-18 17:40 por fiserv-implementation
**HEAD validado**: 26793e4
**Status geral**: em andamento

## Escopo
Corrigir perda de turnos ao unir fragmentos de sessão de telemetria entre blocos (F01 do plano de harness engineering).

## Concluído
- mergeSessionFragments implementado em CodingTelemetryPanel.tsx
- Teste de regressão para sessão em dois blocos

## Pendente
- Ordenação explícita de blocos antes da união
- Cobertura de 3+ fragmentos e timestamps ausentes

## Arquivos afetados
- `src/components/coding/CodingTelemetryPanel.tsx` — novo helper de merge
- `src/components/coding/CodingTelemetryPanel.test.tsx` — teste de regressão

## Evidências
- `npm test -- CodingTelemetryPanel` → 26 testes passaram

## Decisões
- Manter turno mais recente em conflito de requestId duplicado

## Bloqueios
- nenhum

## Próximo passo
Adicionar teste de 3+ fragmentos e revisar critério de desempate de conflito antes de acionar @fiserv-dod
```
