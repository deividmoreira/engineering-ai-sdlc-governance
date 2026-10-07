# ADR-0011: Consolidação do contrato em schema 1.0 (reinício sem migração)

## Status

Aceita — 2026-09-03.

Supera, para fins de compatibilidade, [ADR-0003](0003-schema-metricas-1flow-v2.md) (schema
2.0), [ADR-0007](0007-metricas-granulares-por-commit.md) (schema 3.0) e
[ADR-0010](0010-blocos-incrementais-por-commit.md) (schema 4.0) no que diz respeito a
migração automática entre versões de schema. As decisões estruturais dessas três ADRs sobre
`blocks[]`, ledger de posse e turnos incompletos permanecem válidas — apenas o número de
versão e a obrigação de aceitar/migrar formatos anteriores mudam.

## Contexto

Antes desta decisão, o coletor já havia evoluído silenciosamente para uma árvore de execução
(`executions[]`/`executionSummary`, um nó por turno + um nó por subagente observado) sem que
nenhuma ADR documentasse a mudança, e `aggregate.jq` emitia `schemaVersion: "5.0"` mesmo sem
consumidor externo algum depender de qualquer schema anterior a este. O arquivo carregava
~50 linhas de lógica de migração (`commits[]`/`pending` → `blocks[]`, `sessions[]` no topo →
bloco único) cujo único propósito era converter artefatos de desenvolvedor que, na prática,
nunca chegaram a existir em produção — não há nenhum consumidor (backend, dashboard, relatório)
que dependa de ler um schema 2.x/3.x/4.0/5.0 histórico.

Adicionalmente, o backend (`ai-sdlc-workflow-backend`) precisa vincular cada bloco ao commit
GitLab real que o introduziu (SHA completo, `committedAt`/`pushedAt` autoritativos) — algo que
o coletor nunca pôde fazer sozinho, pois roda no `pre-commit`, antes do SHA do próprio commit
existir.

## Decisão

1. **O contrato público é `schemaVersion: "1.0"`, um reinício deliberado — não uma
   continuação numérica do 5.0.** Não há relação de compatibilidade com nenhum schema anterior.
2. **Não há migrador.** Um artefato já commitado com `schemaVersion` ausente ou diferente de
   `"1.0"` faz `aggregate.jq` abortar via `error(...)` antes de tocar o ledger ou o arquivo —
   `aggregate.sh` já trata qualquer falha de `jq` como fail-open (loga em `collector.log`,
   preserva o arquivo existente, nunca bloqueia o commit). O operador deve apagar/regenerar o
   artefato para adotar o schema atual.
3. **O coletor nunca afirma `commitSha`/`committedAt`/`pushedAt` de um bloco.** Isso seria
   autorreferente (o SHA do commit que está sendo criado não existe ainda no `pre-commit`).
   Essa vinculação passa a ser responsabilidade exclusiva do backend, que a resolve ao ler o
   arquivo de um commit real do GitLab (webhook/API), preservando os vínculos já persistidos
   para blocos anteriores e associando apenas o bloco novo de maior `sequence` ao commit que o
   entregou.
4. **A árvore de execução (`executions[]`/`executionSummary`) faz parte do schema 1.0**, não de
   um schema 5.0 separado — não há necessidade de uma ADR própria para essa parte, já que o
   contrato inteiro está sendo reiniciado nesta mesma decisão.
5. **Não há mais estado `staged`/`committed` (`commitState`) no bloco.** O bloco só carrega
   `blockId`/`sequence`/`blockOrigin` (sempre `"collector"`) e as métricas — a distinção
   staged/committed pertencia ao modelo de carimbo por `post-commit` já abandonado pela emenda
   da ADR-0010 e nunca chegou a ser reintroduzida no schema 1.0.
6. **O fluxo de `post-commit` (stamp.jq/post-commit-step.sh/post-commit-dispatcher.sh/
   post-commit.d/10-usage-telemetry-stamp.sh) é removido dos dois repositórios.** Já estava
   confirmadamente não instalado por `install.sh` (que inclusive remove ativamente um symlink
   legado de post-commit) — mantê-lo como código morto só criava confusão sobre qual caminho é
   real.

## Consequências

- Testes que verificavam migração de schema 1.1/2.0/3.x → 4.0/5.0 são substituídos por testes
  de contrato: schema ausente/antigo/desconhecido é rejeitado, o arquivo anterior permanece
  byte a byte.
- `blocks[].blockOrigin` deixa de ter qualquer valor além de `"collector"` — o campo
  permanece no schema por estabilidade estrutural, mas `quality.limitationCodes[]` não inclui
  mais `"migrated-legacy-block"`.
- O backend passa a ser a única fonte de verdade para "qual commit GitLab introduziu este
  bloco" — o dropdown/API só oferece blocos com vínculo de commit completo (ver
  `CodingTelemetryPersistenceService`/`CodingTelemetryValidator` no backend).
- Consumidores externos ao 1Flow (não há nenhum conhecido nesta data) precisariam apagar
  `.1flow/metrics/*.json` locais gerados por uma versão anterior do coletor antes de adotar
  esta versão.
