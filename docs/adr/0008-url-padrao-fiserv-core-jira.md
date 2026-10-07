# ADR-0008: URL padrão para o serviço `fiserv-core-jira` em `jira issue`

**Data**: 2026-09-23
**Status**: Aceito
**Contexto**: `onefiserv-flow-framework` (`app/src/jira/config.ts`), consumido por `fiserv-plan`/`fiserv-implementation`/`fiserv-dod`
**Decisores**: Time de plataforma AI SDLC (decisão do usuário responsável pela task)
**Emenda a**: [ADR-0006](0006-contexto-jira-sob-demanda-no-cli.md) — o item 2 da Decisão declarava `ONEFISERV_AI_FLOW_JIRA_BASE_URL` como **obrigatória**; esta ADR formaliza a mudança para **opcional com valor padrão**, sem invalidar o restante do ADR-0006.

---

## Contexto e problema

Testes manuais de `1flow-sdlc jira issue` contra um ambiente real (`fiserv-core-jira` publicado em `appdeveng-cat-app.apps.hbosxpftsm0001.fiserv.one`) mostraram que exigir `ONEFISERV_AI_FLOW_JIRA_BASE_URL` em toda execução cria fricção desnecessária para o caso comum: a maior parte dos usuários do CLI, na maior parte do tempo, aponta para esse mesmo ambiente compartilhado. O comando falhava com `[config]` mesmo quando o objetivo do usuário era apenas experimentar/usar a funcionalidade sem nenhuma configuração prévia de ambiente.

**Drivers de decisão**:
- Reduzir fricção de primeiro uso sem abrir mão da possibilidade de apontar para outro ambiente (produção, outro CAT, localhost de desenvolvimento do próprio `fiserv-core-jira`)
- Não silenciar a decisão: o usuário precisa saber, a cada execução, quando o valor não veio de configuração explícita seguinte
- A pendência de segurança já registrada no ADR-0006 (credencial hardcoded e ausência de autenticação própria no `fiserv-core-jira`) permanece inalterada por esta ADR — não é resolvida nem agravada estruturalmente, apenas se torna o caminho padrão em vez de opt-in

---

## Decisão

1. `ONEFISERV_AI_FLOW_JIRA_BASE_URL` passa a ser **opcional**. Quando ausente ou em branco, `resolveJiraServiceConfig` usa `JIRA_DEFAULT_BASE_URL = "https://appdeveng-cat-app.apps.hbosxpftsm0001.fiserv.one/fiserv-core-jira"` (`app/src/jira/config.ts`). A variável de ambiente, quando definida e não vazia, **sempre** tem precedência sobre o default.
2. **Sem distinção de ambiente**: o mesmo default vale para qualquer uso do CLI (dev, CAT, ou uso próximo de produção) — não há detecção de `NODE_ENV`/flag de ambiente que troque o default automaticamente. Quem precisar de outro `fiserv-core-jira` (produção, outro CAT, localhost) define a variável explicitamente; essa é a única forma de trocar o alvo.
3. **Transparência obrigatória**: toda vez que o default é usado (variável ausente/vazia), o envelope de resposta (`JiraIssueEnvelope.warnings`) inclui um aviso explícito nomeando a variável de ambiente e a URL efetivamente usada. O aviso aparece tanto na saída texto quanto no `--json`, para uso humano e por agente. Isso preserva a mesma regra de "nunca sucesso silencioso sem contexto" já usada para cache stale/circuito aberto (ADR-0006/0007).
4. O default continua sujeito à mesma validação de esquema do ADR-0006 (HTTPS obrigatório, exceto loopback) — ele já é HTTPS, então nenhuma exceção de validação foi introduzida para o valor padrão.
5. A pendência de segurança do `fiserv-core-jira` (credencial hardcoded, ausência de authN/authZ própria) permanece como condição de ativação documentada — esta ADR não reduz nem amplia essa pendência, apenas torna esse endpoint específico o caminho padrão de uso do comando.

---

## Alternativas consideradas

| Opção | Prós | Contras |
|-------|------|---------|
| Manter variável obrigatória (ADR-0006 original) | Nenhuma configuração implícita; falha explícita e imediata se não configurado | Fricção de primeiro uso; usuário precisa descobrir e copiar a URL antes de qualquer teste |
| Default apenas para ambientes de desenvolvimento/CAT, exigindo variável explícita fora deles | Reduz risco de uso inadvertido do CAT em produção | Exige alguma forma de detecção de ambiente (ex.: `NODE_ENV`) que o CLI não possui hoje; adiciona complexidade e uma nova categoria de configuração implícita |
| Default silencioso, sem aviso | Saída mais limpa | Contraria a regra já estabelecida de nunca mascarar a origem do dado (mesmo princípio do `freshness`/`revalidated` do ADR-0007); usuário pode não perceber que está usando um ambiente não configurado por ele |
| Default com aviso explícito, válido para qualquer ambiente (escolhida) | Reduz fricção mantendo rastreabilidade; consistente com o padrão já usado para cache/circuito | Usuário que não lê `warnings`/stderr pode continuar sem perceber o default — mitigado por ser reportado em toda execução, não só na primeira |

---

## Consequências

**Positivas**:
- `1flow-sdlc jira issue <chave>` funciona sem nenhuma configuração prévia para o caso comum
- Nenhuma execução usa o default silenciosamente — o aviso é reportado sempre, em texto e JSON, permitindo que agentes e scripts detectem programaticamente (`warnings`) quando o ambinete não foi configurado explicitamente
- `ONEFISERV_AI_FLOW_JIRA_BASE_URL` continua sendo a única forma suportada de apontar para outro ambiente — nenhuma nova flag ou mecanismo de configuração foi introduzido

**Negativas / Riscos**:
- Um usuário que ignore `warnings`/stderr pode continuar operando contra o ambiente CAT compartilhado sem perceber, inclusive em um fluxo que se aproxime de produção — mitigado por reportar o aviso em toda execução (não é um alerta único, silenciável)
- Concentra uso não configurado explicitamente em um único endpoint compartilhado, que já tem pendência de segurança conhecida (sem authN própria); esta ADR não piora essa pendência, mas a tona mais alcançável por omissão de configuração — reforça a urgência da remediação já registrada como condição de ativação no ADR-0006

---

## Conformidade

- GR-SEC-01: nenhum secret é embutido — apenas a URL base, sem credencial (token continua opcional e só vem de `ONEFISERV_AI_FLOW_JIRA_TOKEN`)
- Mesma política de HTTPS do ADR-0006 aplicada também ao valor padrão
- Nenhuma nova superfície de rede: o default aponta para o mesmo serviço já coberto pelo ADR-0006

---

## Referências

- [ADR-0006 — Contexto Jira sob demanda via `1flow-sdlc jira issue`](0006-contexto-jira-sob-demanda-no-cli.md)
- [ADR-0007 — Frescor de cache por TTL no contexto Jira sob demanda](0007-frescor-cache-jira-sob-demanda.md)
- `app/src/jira/config.ts` (`JIRA_DEFAULT_BASE_URL`, `resolveJiraServiceConfig`)
- `app/src/jira/getIssueContext.ts` (emissão do aviso em `warnings`)
