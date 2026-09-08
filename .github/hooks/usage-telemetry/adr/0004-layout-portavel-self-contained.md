# ADR-0004: Layout Portável Self-Contained

## Status
Aceita

## Contexto

A telemetria de uso de IA do 1Flow Framework nasceu no repositório `ai-sdlc-workflow-ui` ([ADR-0001](0001-1flow-ai-usage-telemetry.md), [ADR-0002](0002-telemetria-sem-agent-hooks.md), [ADR-0003](0003-schema-metricas-1flow-v2.md)), com o código executável já concentrado em `.github/hooks/usage-telemetry/`, mas com documentação, ADRs e schema espalhados por outras partes do repositório:

| Fora de `.github/hooks/usage-telemetry/` | Natureza |
|---|---|
| `docs/1flow-usage-telemetry/README.md` | Documentação de uso completa |
| `docs/adr/0001..0003-*.md` | ADRs da feature |
| `.github/templates/metrics/*.json` | Schema e template do artefato |
| `.1flow/README.md` | Documentação curta do diretório de dados |
| `.1flow/telemetry.json` (lido, nunca versionado neste repo) | Configuração de opt-in por repositório |

Um plano em andamento de portar esta implementação para o repositório `governance` — a fonte oficial do 1Flow Framework, de onde outros repositórios devem poder adotar a feature — expôs que essa dispersão é um obstáculo real: copiar apenas `.github/hooks/usage-telemetry/` deixaria doc, ADRs e schema para trás; copiar o repositório inteiro traria acoplamento desnecessário.

Uma investigação de portabilidade confirmou que **não há** nenhum caminho absoluto, nome de repositório específico, ou dependência de Node/npm dentro dos scripts — a dispersão de arquivos era o único obstáculo real, não o código em si.

## Decisão

Consolidar **todo** o código, documentação e ADRs da feature em um único diretório autocontido, `.github/hooks/usage-telemetry/`:

```
.github/hooks/usage-telemetry/
├── README.md               (doc completa, movida de docs/1flow-usage-telemetry/)
├── VERSION                 (fonte única do collectorVersion)
├── install.sh
├── pre-commit-step.sh       (lógica de pre-commit, chamada por um shim fino)
├── aggregate.{sh,jq}, claims.jq, extract-usage.{sh,jq}, resolve-model-limits.sh
├── test-aggregate.sh
├── lib/common.sh
├── schema/                  (movido de .github/templates/metrics/)
│   ├── 1flow-usage-metrics.schema.json
│   └── 1flow-usage-metrics.template.json
└── adr/                     (movido de docs/adr/, numeração preservada)
    ├── 0001-1flow-ai-usage-telemetry.md
    ├── 0002-telemetria-sem-agent-hooks.md
    ├── 0003-schema-metricas-1flow-v2.md
    ├── 0004-layout-portavel-self-contained.md  (esta ADR)
    └── 0005-telemetria-habilitada-por-padrao.md
```

O **único** artefato que permanece fora deste diretório é o dado versionado gerado a cada commit: `.1flow/metrics/<branch-slug>.json`. Isso é intencional — é o dado de saída da feature, não parte de sua implementação, e precisa viver em um caminho estável e previsível dentro de qualquer repositório que a adote (`tel_metrics_dir()`/`tel_metrics_file()` em `lib/common.sh`, fonte única do caminho).

Dois pequenos arquivos de wiring continuam fora deste diretório, por serem compartilhados com outras automações de pre-commit do repositório hospedeiro (ex.: o DoD Gate): `.github/hooks/pre-commit-dispatcher.sh` (dispatcher genérico) e `.github/hooks/pre-commit.d/10-usage-telemetry.sh` (shim fino que delega para `pre-commit-step.sh`). Ambos são documentados na seção "Portar para outro repositório" do README.

## Alternativas consideradas

1. **Manter a doc/ADRs em `docs/` e apenas documentar quais arquivos copiar** — Rejeitada: qualquer atualização futura da doc exigiria lembrar de sincronizar dois lugares (o repositório de origem e o `governance`); a doc ficaria desatualizada na primeira mudança feita em um lugar só.
2. **Mover apenas o schema/template, manter doc e ADRs em `docs/`** — Rejeitada: doc e ADRs são exatamente o que um adotante de outro repositório mais precisa ler primeiro; deixá-los fora do pacote portável é o oposto do objetivo.
3. **Tornar `.1flow/metrics` configurável por variável de ambiente** — Considerada e descartada nesta ADR (decisão consciente do usuário): manter uma convenção fixa, com fonte única de caminho (`tel_metrics_dir()`), é suficiente para portabilidade e evita superfície de configuração desnecessária.

## Consequências

- (+) Copiar a feature para outro repositório passa a ser uma operação de um único `cp -R` do diretório + 2 arquivos pequenos de wiring, sem nada esquecido
- (+) Doc, ADRs, schema e código nunca mais divergem por estarem em lugares diferentes do mesmo repositório
- (+) `docs/index.md` do repositório hospedeiro passa a apenas *apontar* para a doc portável, em vez de hospedá-la
- (-) Referências cruzadas pré-existentes em `docs/index.md`, `.github/skills/ai-usage-analysis/SKILL.md` e `.github/instructions/ai-usage-telemetry.instructions.md` precisaram ser atualizadas para os novos caminhos relativos
- (-) Histórico de commits dos arquivos movidos não é preservado por `git mv` nesta mudança específica, pois os arquivos ainda não haviam sido commitados no repositório no momento da reorganização (movidos com `mv` comum, sem perda real de histórico)

## Conformidade

- **GR-SEC-01**: nenhum secret é lido, logado ou persistido pela reorganização
- **GR-OPS-07**: nenhuma mudança de comportamento de logging — `collector.log` continua no mesmo padrão

## Referência

- Task: tornar a telemetria 1Flow portátil e self-contained, como pré-requisito para copiá-la ao repositório `governance`
- [ADR-0001](0001-1flow-ai-usage-telemetry.md), [ADR-0002](0002-telemetria-sem-agent-hooks.md), [ADR-0003](0003-schema-metricas-1flow-v2.md) — histórico da feature antes desta reorganização
- `README.md` — seção "Portar para outro repositório"
