# ADR-0011: Normalização UTF-8 sem BOM e LF para JSON do DoD e da telemetria

**Data**: 2026-11-12
**Status**: Aceito
**Contexto**: `onefiserv-flow-framework` (`.github/hooks/usage-telemetry/`, `.github/hooks/json-normalize/`, `.github/agents/fiserv-dod.agent.md`, `app/src/gitattributes/`, `app/src/encoding/`)
**Decisores**: Time de plataforma AI SDLC (decisão do usuário responsável pela task LBCO-1432)
**Relacionado**: [ADR-0009](0009-instalacao-verificavel-de-hooks.md) (instalação verificável dos hooks), [ADR-0012 — Suporte Windows nos hooks](0012-suporte-windows-hooks.md), [ADR-0012 da telemetria](../../.github/hooks/usage-telemetry/adr/0012-suporte-windows-e-lib-compartilhada.md)

---

## Contexto e problema

Em máquinas Windows, dois artefatos JSON gerados pelo framework foram observados com **BOM (Byte Order Mark, `EF BB BF`)** e, em alguns casos, com **CRLF**:

- `docs/reports/dod/<branch_slug>.json`, gravado pelo agente `fiserv-dod` ao final da validação de Definition of Done;
- `.1flow/metrics/<branch_slug>.json`, gravado pelo hook de pre-commit de telemetria de uso de IA (`aggregate.sh`/`lib/common.sh`).

Um backend consumidor desses arquivos já aplicou uma correção defensiva (remoção de BOM antes do parse), mas isso não resolve a causa raiz no framework: outros consumidores dos mesmos artefatos (`jq`, `json.loads` em Python, parsers downstream) não têm essa defesa e falham com erro de parse ao encontrar o BOM.

Causas identificadas (ver análise completa em [docs/plans/feature__LBCO-1432_padronizacao-utf8-sem-bom-e-lf-plan_v2.md](../plans/feature__LBCO-1432_padronizacao-utf8-sem-bom-e-lf-plan_v2.md)):
- O agente `fiserv-dod` pode gravar o JSON via mecanismos do SO que adicionam BOM (ex.: `Out-File`/`Set-Content -Encoding UTF8` no PowerShell 5.1) ou herdar CRLF do editor (`files.eol=auto`).
- `tel_atomic_write` (telemetria) grava o conteúdo recebido sem sanitização — se a origem já tiver BOM/CR (ex.: saída de `jq.exe` no Windows, que emite CRLF), isso é propagado ao arquivo final.
- **Agravante com perda de dados**: se o arquivo de métricas existente tiver BOM, `jq empty "$METRICS_FILE"` falha, e o `aggregate.sh` **recria o arquivo do zero**, descartando o histórico incremental de `blocks[]` já commitado.
- O `.gitattributes` **não remove BOM** — ele normaliza apenas o final de linha (EOL) no index/checkout. A remoção de BOM é responsabilidade exclusiva dos writers e de um normalizador dedicado.

---

## Decisão

Defesa em quatro camadas, todas fail-open (nunca bloqueiam o commit) exceto o gate de CI:

1. **Writers gravam sem BOM/CR por construção**: `tel_atomic_write` (telemetria) sanitiza o conteúdo (remove BOM inicial e todo `\r`) antes de gravar. O agente `fiserv-dod` passa a ser instruído a gravar o JSON em UTF-8 sem BOM e LF, usando a ferramenta de arquivo do editor — nunca `Out-File`/`Set-Content`/`>` do PowerShell.
2. **Normalizador automático no pre-commit** (`.github/hooks/json-normalize/`, passo `15-normalize-1flow-json.sh`, entre a telemetria e o DoD Gate): varre os arquivos staged de `.1flow/metrics/*.json` e `docs/reports/dod/*.json`, remove BOM/CR e faz `git add` do resultado — mas **só quando o arquivo não tem alterações unstaged** (evita re-stage de algo que o usuário ainda está editando). Corrige e segue; nunca bloqueia.
3. **Leitores tolerantes a BOM**: `tel_read_json_file` (nova função em `lib/common.sh`) sanitiza antes de validar com `jq`, eliminando a recriação indevida do arquivo de métricas. O Python embutido passa a abrir arquivos com `encoding='utf-8-sig'`.
4. **Detecção e política de Git**: um bloco gerenciado e idempotente no `.gitattributes` de cada repositório consumidor (criado/reparado por `1flow-sdlc init`/`update`/`doctor`) força `eol=lf` para os artefatos do framework. O `doctor` ganha um item de diagnóstico (BOM/CRLF) corrigível com `--fix`. O gate de CI (`ci-hooks/telemetry-evidence-check.sh`) **reprova** merge requests cujo diff introduza BOM nos JSON do framework; CRLF apenas gera aviso.

O `.gitattributes` **não é suficiente sozinho** — ele é a camada de política de linha, não de remoção de BOM. As camadas 1-3 são a correção efetiva.

---

## Alternativas consideradas

| Opção | Prós | Contras |
|-------|------|---------|
| Confiar apenas no `.gitattributes` | Simples, zero código novo | Não remove BOM; não resolve a causa raiz; o backend continuaria precisando da defesa própria |
| Bloquear o commit quando BOM/CRLF for detectado | Força correção imediata | Atrito desnecessário para um problema mecânico e corrigível automaticamente; contraria o padrão fail-open dos demais hooks consultivos do framework |
| Normalizar apenas na leitura (leitores tolerantes), sem normalizador de pre-commit | Menos código | O artefato commitado continua com BOM/CRLF, afetando qualquer consumidor downstream sem a mesma tolerância (ex.: o backend que já implementou a defesa própria, mas outros não) |
| Writers + normalizador de pre-commit + leitores tolerantes + gate de CI (escolhida) | Resolve a causa raiz em todas as camadas; nunca bloqueia commit local; CI é a rede de segurança final | Mais superfície de código e testes; normalizador precisa ser cuidadoso para não fazer re-stage de mudanças não intencionais |

---

## Consequências

**Positivas**:
- Elimina BOM/CRLF na origem (writers) e corrige automaticamente o que escapar (normalizador), sem exigir ação manual do usuário.
- Acaba com a perda de histórico de `blocks[]` causada pela recriação do arquivo de métricas quando há BOM.
- CI vira uma rede de segurança que reprova apenas o caso realmente problemático (BOM), sem travar por CRLF.

**Negativas / Riscos**:
- O bloco gerenciado no `.gitattributes` dos repositórios consumidores altera um arquivo fora de `.github/` — mitigado por marcadores delimitadores, idempotência e por nunca tocar conteúdo fora deles.
- O primeiro `git add --renormalize .` após a adoção pode gerar um diff de renormalização nos paths cobertos — documentado no `README`/`Install-doc.md`.
- Re-stage automático no normalizador, se mal calibrado, poderia incluir mudança não intencional — mitigado pela regra de só agir quando não há alteração unstaged no arquivo.

---

## Conformidade

- GR-SEC-01 / GR-SEC-03: o normalizador e os writers nunca logam conteúdo de arquivo, apenas o caminho.
- GR-OPS-07: mensagens de degradação seguem o padrão `tel_log_degraded` já existente.
- Preserva o contrato fail-open dos hooks de pre-commit (ADR-0002/ADR-0009): o normalizador nunca retorna código de saída diferente de zero.

---

## Referências

- [ADR-0009 — Instalação verificável dos Git hooks de telemetria](0009-instalacao-verificavel-de-hooks.md)
- [Plano de implementação (v2)](../plans/feature__LBCO-1432_padronizacao-utf8-sem-bom-e-lf-plan_v2.md)
