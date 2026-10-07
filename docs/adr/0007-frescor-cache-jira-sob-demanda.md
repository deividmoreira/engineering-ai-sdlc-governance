# ADR-0007: Frescor de cache por TTL no contexto Jira sob demanda

**Data**: 2026-09-23
**Status**: Aceito
**Contexto**: `onefiserv-flow-framework` (`app/src/jira`), consumido por `fiserv-plan`/`fiserv-implementation`/`fiserv-dod`
**Decisores**: Time de plataforma AI SDLC
**Substitui parcialmente**: [ADR-0006](0006-contexto-jira-sob-demanda-no-cli.md) — item 4 da Decisão ("cache usado apenas como contingência, nunca como substituto silencioso de uma consulta fresca") passa a admitir um segundo modo de uso descrito abaixo.

---

## Contexto e problema

O ADR-0006 introduziu `1flow-sdlc jira issue <jira-id>` sempre tentando rede antes de qualquer outra coisa, para não mascarar mudança de requisitos (drift) durante o fluxo `fiserv-plan -> fiserv-implementation -> fiserv-dod`. Na prática isso gerou uma rajada de chamadas de rede: cada agente do fluxo, e cada turno dentro de uma mesma etapa, reconsulta a mesma issue.

Adicionalmente, um TTL (`JIRA_CACHE_TTL_MS`, 15 min) e uma função de checagem de expiração (`isCacheStale`) já existiam no código desde o ADR-0006, mas nunca foram conectados ao fluxo principal — código morto que não produzia nenhum efeito.

**Drivers de decisão**:
- Reduzir chamadas de rede redundantes dentro de uma mesma etapa do fluxo SDLC, sem comprometer a detecção de drift entre etapas
- Aproveitar o TTL já declarado em vez de manter código morto
- Dar controle explícito ao chamador (usuário ou agente) sobre quando forçar atualização
- Cache local não pode crescer sem limite nem servir dado arbitrariamente antigo como fallback

---

## Decisão

1. **Cache fresco pode suprimir a chamada de rede.** Antes de qualquer tentativa de rede, o cliente lê o cache local; se a entrada existir e estiver dentro do TTL efetivo (`JIRA_CACHE_TTL_MS`, 15 min por padrão), retorna imediatamente um envelope `source: "cache"` + `freshness: "fresh"`, sem contatar o `fiserv-core-jira`.
2. **O início de cada etapa do fluxo SDLC deve solicitar `--refresh`**, forçando a ida à rede independentemente do cache. Dentro da mesma etapa, chamadas subsequentes podem aceitar o cache fresco. Essa política é do agente, não do CLI — o CLI continua sem conhecer o conceito de "etapa" e sem acessar `/memories`.
3. Duas novas flags no comando `jira issue`:
   - `--refresh`: ignora qualquer cache fresco e força consulta de rede.
   - `--max-age <segundos>`: define, para esta chamada, uma idade máxima aceitável de cache diferente do TTL padrão (usado por exemplo quando o agente quer uma janela mais curta que 15 min).
4. **Teto de idade para o fallback de contingência** (`JIRA_CACHE_MAX_STALE_AGE_MS`, 24h): o comportamento de contingência do ADR-0006 (servir cache quando o circuito está aberto ou a rede falha) permanece, mas agora recusa cache além desse teto — retornando erro `unavailable` explícito em vez de dado potencialmente muito antigo.
5. **Limpeza best-effort do cache** (`JIRA_CACHE_MAX_ENTRIES`, 200 entradas): entradas além do teto de idade ou que excedam o número máximo de entradas retidas são removidas a cada invocação, priorizando manter as mais recentes.
6. O envelope de resposta ganha dois campos novos: `ageSeconds` (idade do dado retornado) e `revalidated` (indica se **esta execução** efetivamente tentou contato de rede, mesmo que a rede tenha falhado e o resultado final venha do cache). `revalidated: false` só ocorre quando o cache fresco suprimiu a chamada de rede.
7. Metadados da última consulta (chave, `fetchedAt`, `contentHash`, `source`, `repo`/`worktree`/`branch`) podem ser registrados por agentes em `/memories/session/` para decidir quando usar `--refresh` — nunca o conteúdo da issue. O CLI não escreve nessa memória.

**Alternativa rejeitada**: revalidação condicional via campo `updated` do Jira (enviar apenas uma consulta leve para comparar timestamp antes de decidir buscar o corpo completo) — ainda exige uma ida à rede a cada chamada, não elimina o round-trip que motivou esta ADR.

---

## Alternativas consideradas

| Opção | Prós | Contras |
|-------|------|---------|
| Manter o comportamento do ADR-0006 (sempre rede) | Máxima detecção de drift, zero risco de dado desatualizado | Rajada de chamadas redundantes dentro da mesma etapa; TTL já declarado permanece código morto |
| TTL global sem exigir revalidação em início de etapa | Menos chamadas de rede no total | Início de etapa pode rodar sobre dado de até 15 min atrás; risco de gate julgar contra requisito desatualizado |
| Revalidação condicional (comparar apenas `updated`) | Detecta mudança sem trazer o corpo completo | Ainda requer round-trip de rede a cada chamada — não resolve o problema de origem |
| Cache fresco suprime rede dentro da etapa; início de etapa sempre revalida (escolhida) | Reduz rajadas sem abrir mão de detecção de drift entre etapas | Depende de disciplina do agente em usar `--refresh` no início de cada etapa; documentado na skill e nos agentes |

---

## Consequências

**Positivas**:
- Elimina rajadas de chamadas de rede dentro de uma mesma etapa/turno
- TTL deixa de ser código morto
- Teto de idade do fallback evita servir dado arbitrariamente antigo como se fosse válido
- Limpeza best-effort evita crescimento ilimitado do cache local

**Negativas / Riscos**:
- Se um agente deixar de solicitar `--refresh` no início de uma etapa, pode operar sobre cache de até 15 min — mitigado por documentação explícita na skill e nos agentes, não por enforcement mecânico
- `revalidated: false` exige que consumidores (agentes/DoD) leiam esse campo para saber se houve contato real com o Jira nesta execução

---

## Conformidade

- Não introduz nova superfície de rede nem novo dado persistido além do já coberto pelo ADR-0006
- GR-SEC-03: metadados de sessão continuam sem conteúdo de issue, PII ou segredo
- Pendências de segurança do `fiserv-core-jira` (credencial hardcoded, ausência de authz própria) permanecem como condição de ativação, não resolvidas por esta ADR

---

## Referências

- [ADR-0006 — Contexto Jira sob demanda via `1flow-sdlc jira issue`](0006-contexto-jira-sob-demanda-no-cli.md)
- `app/src/jira/{config,cache,getIssueContext,format}.ts` (implementação)
- `.github/skills/task-context-discovery/SKILL.md` (política de uso pelos agentes)
