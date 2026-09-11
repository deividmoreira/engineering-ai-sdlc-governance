# ADR-0005: Telemetria Habilitada por Padrão

## Status
Aceita

## Contexto

Desde a [ADR-0001](0001-1flow-ai-usage-telemetry.md), a telemetria de uso de IA do 1Flow Framework era **opt-in**: desabilitada por padrão, exigindo que o desenvolvedor criasse `~/.1flow/telemetry/enabled` (por máquina) ou `.1flow/telemetry.json` com `{"enabled": true}` (por repositório, versionado) para começar a coletar.

Uma revisão de portabilidade (task relacionada à ADR-0004) identificou dois problemas nesse desenho:

1. **`.1flow/telemetry.json` era um arquivo versionado que ligava a coleta para toda a equipe de uma vez** — um único commit habilitando esse arquivo passava a coletar dados de uso de IA de qualquer pessoa que desse `git pull`, sem que cada indivíduo tivesse dado consentimento explícito na própria máquina. Isso já havia sido registrado como achado de segurança/privacidade (MEDIO-01) em uma revisão de DoD anterior desta mesma feature.
2. **O caminho era lido relativo ao diretório de trabalho atual, não à raiz do repositório** (`.1flow/telemetry.json`, sem prefixo `$REPO_ROOT`) — funcionava apenas porque o único chamador (`aggregate.sh`) fazia `cd "$REPO_ROOT"` antes de checar; frágil se a biblioteca fosse `source`d de outro contexto.
3. Na prática, o opt-in por máquina tornava a adoção da telemetria fricção pura: cada desenvolvedor precisava lembrar de rodar um comando manual antes de qualquer dado começar a ser coletado, o que resultava em cobertura baixa e inconsistente entre a equipe.

## Decisão

Inverter a postura padrão de **opt-in para opt-out**: a partir desta ADR, a coleta roda automaticamente assim que o hook de pre-commit está instalado (`install.sh`), sem exigir nenhuma ação adicional do desenvolvedor.

- `tel_enabled()` (`lib/common.sh`) passa a retornar sucesso por padrão. A coleta só é desabilitada se:
  1. `SKIP_USAGE_TELEMETRY=true` estiver definida no ambiente do commit atual (kill-switch pontual, por comando), **ou**
  2. Existir o arquivo `~/.1flow/telemetry/disabled` (opt-out permanente, por máquina — nunca versionado, nunca afeta outros desenvolvedores).
- O antigo opt-in por repositório (`.1flow/telemetry.json`) é **removido** — não existe mais nenhum caminho para uma única pessoa habilitar a coleta de todo o time via commit. Isso fecha o achado MEDIO-01.
- O antigo arquivo de opt-in por máquina (`~/.1flow/telemetry/enabled`) deixa de ser necessário; sua presença passa a ser inócua (não quebra nada em máquinas que já o tinham criado sob a versão anterior).
- Continua sendo garantido, sem exceção, que o coletor **nunca** lê prompt, resposta, código ou caminho de arquivo de negócio — apenas tokens, tempo, modelo e o marcador semântico emitido pelos próprios agentes (ver `.github/instructions/ai-usage-telemetry.instructions.md` e a allowlist de `tel_extract_markers_all`). A mudança de postura de consentimento não altera o que é coletado, apenas quando a coleta começa a rodar.

## Alternativas consideradas

1. **Manter opt-in, mas corrigir apenas o bug de caminho relativo ao CWD** — Rejeitada: não resolve o problema de fricção de adoção nem o de consentimento em massa via arquivo versionado (que é justamente o modelo opt-in por repositório sendo removido).
2. **Opt-in por repositório, mas exigindo confirmação individual mesmo com o arquivo presente** (ex.: um segundo arquivo local por pessoa) — Rejeitada por complexidade: equivaleria, na prática, ao opt-in por máquina já existente, apenas com um passo a mais.
3. **Manter tudo como estava, apenas documentar melhor os riscos do opt-in por repositório** — Rejeitada: documentação não resolve o problema estrutural de um arquivo versionado poder ligar coleta para terceiros sem o conhecimento deles.

## Consequências

- (+) Elimina o achado de segurança/privacidade MEDIO-01 (opt-in por repositório versionado)
- (+) Elimina a fragilidade de leitura de caminho relativo ao CWD (o opt-in lido de `.1flow/telemetry.json` deixa de existir)
- (+) Cobertura de dados mais consistente entre a equipe — não depende de cada pessoa lembrar de um comando manual
- (+) Continua havendo dois mecanismos de opt-out simples e documentados: permanente (arquivo) e pontual (variável de ambiente)
- (-) Mudança de postura de consentimento: desenvolvedores que preferem não ter uso de IA medido precisam agora *desativar* ativamente, em vez de nunca ativar. Mitigado por: (a) o dado coletado nunca inclui conteúdo de prompt/resposta/código, apenas números e o marcador semântico; (b) o opt-out permanente é um único comando, documentado com destaque no topo do README; (c) o dado nunca sai da máquina/repositório do próprio desenvolvedor sem uma ação explícita de commit/push, que já é uma ação consciente
- (-) Desenvolvedores que já tinham `.1flow/telemetry.json` com `{"enabled": false}` (não observado em nenhum repositório até o momento desta ADR) precisariam migrar para `~/.1flow/telemetry/disabled` — nenhuma instância real conhecida no momento desta decisão

## Conformidade

- **GR-SEC-03** (nenhum PII/PCI em logs): inalterado — a mudança de postura de consentimento não afeta o que é coletado, apenas quando a coleta é executada
- Recomenda-se comunicação transparente ao time sobre a mudança de opt-in para opt-out antes do rollout, e validação de `@fiserv-security` (já solicitada nesta task, conforme classificação de risco 🟠 Alto)

## Referência

- Task: tornar a telemetria 1Flow portátil e self-contained (mesma task da ADR-0004)
- Achado MEDIO-01 do relatório DoD desta feature (`docs/reports/dod/feature__LBCO-984.json`) — motivador direto desta mudança
- [ADR-0001](0001-1flow-ai-usage-telemetry.md) — desenho original opt-in, agora superseded nesta dimensão
- `README.md` — seção "⚠️ Coleta habilitada por padrão"
