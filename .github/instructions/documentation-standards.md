# Documentation Standards

## Objetivo

Padronizar a documentação de serviços, APIs e decisões arquiteturais para garantir consistência, operabilidade e onboarding eficiente.

## README — seções obrigatórias

Todo repositório deve ter um README.md com as seguintes seções:

```markdown
# Nome do Serviço

## Propósito
[O que o serviço faz, qual problema resolve, qual domínio de negócio atende]

## Stack
[Linguagem, framework, versão — ex: Java 21, Spring Boot 3.2, PostgreSQL 16]

## Pré-requisitos
[Ferramentas necessárias para desenvolvimento local]

## Setup local
[Passos para rodar o serviço localmente — docker-compose, env vars, etc.]

## Endpoints principais
[Tabela com os endpoints mais importantes — ou link para spec OpenAPI]

## Variáveis de ambiente
| Variável | Descrição | Obrigatória | Default |
|----------|-----------|-------------|---------|

## Observabilidade
- Métricas: [endpoint de métricas, principais métricas de negócio]
- Logs: [formato, destino, nível padrão]
- Health checks: [/health/live, /health/ready]
- SLOs: [disponibilidade, latência p99]

## Dependências
[Serviços externos, bancos de dados, filas, caches]

## Runbook
[Link para docs/runbooks/ ou seção inline para serviços simples]

## Decisões arquiteturais
[Link para docs/adr/ ou lista de ADRs relevantes]

## Contato
[Squad owner, canal de comunicação]
```

## ADR — Architecture Decision Records

### Quando é obrigatório

- Escolha de framework, biblioteca ou padrão não trivial
- Mudança de arquitetura (ex: sync → async, monolito → microsserviço)
- Adoção de serviço gerenciado (ex: RDS → DynamoDB)
- Trade-off com implicações de longo prazo
- Desvio de padrão corporativo (com exceção aprovada)

### Template ADR

Armazenar em `docs/adr/NNNN-titulo-da-decisao.md`:

```markdown
# ADR-NNNN: Título da decisão

## Status
[Proposta | Aceita | Depreciada | Substituída por ADR-XXXX]

## Contexto
[Qual problema ou necessidade motivou esta decisão?]

## Decisão
[O que foi decidido e por quê]

## Alternativas consideradas
| Alternativa | Prós | Contras |
|-------------|------|---------|

## Consequências
### Positivas
### Negativas
### Riscos

## Referências
[Links para documentação, RFCs, issues, discussões]
```

- Numeração sequencial: `0001`, `0002`, etc.
- ADRs nunca são deletadas — quando obsoletas, marcar como "Depreciada" ou "Substituída"

## Runbook — obrigatório para serviços em produção

### Quando é obrigatório

- Todo serviço que roda em produção
- Exceção: serviços em fase piloto (máximo 60 dias sem runbook)
- Referência: `.github/instructions/guardrails.md` (GR-OPS-03)

### Template runbook

Armazenar em `docs/runbooks/`:

```markdown
# Runbook: Nome do Serviço

## Visão geral
[O que o serviço faz e sua criticidade]

## Contatos
| Papel | Nome/Squad | Canal |
|-------|-----------|-------|

## Alertas comuns

### Alerta: [nome do alerta]
- **Severidade**: Critical / Warning
- **Significado**: [O que este alerta indica]
- **Impacto**: [O que acontece se não for tratado]
- **Passos de investigação**:
  1. [Passo 1]
  2. [Passo 2]
- **Resolução**:
  1. [Passo 1]
  2. [Passo 2]
- **Escalação**: [Quando e para quem escalar]

## Procedimentos operacionais

### Restart do serviço
### Rollback de versão
### Limpeza de cache
### Reprocessamento de mensagens
### Acesso a logs

## Dependências e impactos
[Diagrama ou lista de dependências upstream/downstream]

## Histórico de incidentes
[Links para postmortems relevantes]
```

## Changelog — Keep a Changelog

- Formato: [Keep a Changelog](https://keepachangelog.com/pt-BR/1.0.0/)
- Seções: Added, Changed, Deprecated, Removed, Fixed, Security
- Atualizado a cada release (não a cada commit)
- Versionamento semântico (SemVer)

```markdown
# Changelog

## [1.2.0] - 2026-04-02

### Added
- Endpoint de consulta de saldo PIX

### Fixed
- Timeout em consultas com mais de 1000 registros

### Security
- Atualização do Spring Boot para 3.2.5 (CVE-2026-XXXXX)
```

## OpenAPI como documentação viva

- Spec OpenAPI é a documentação oficial de APIs REST
- Gerada automaticamente a partir do código (code-first) ou mantida manualmente (contract-first)
- Acessível em `/swagger-ui.html` ou `/api-docs` em ambiente de desenvolvimento
- Versionada junto com o código fonte
- Validada no pipeline via hook `openapi-validate.sh`
- Padrão detalhado em `.github/instructions/api-standards.md`

## Maturidade de documentação por fase

| Fase | Documentação obrigatória |
|------|-------------------------|
| Discovery | PRD, user stories, critérios de aceitação |
| Design | ADR para decisões-chave, spec OpenAPI (draft) |
| Build | README completo, spec OpenAPI final, testes documentados |
| Release | Changelog, runbook, rollback plan |
| Operate | Runbook atualizado, postmortem (quando aplicável) |

## Referências

- `.github/instructions/guardrails.md` — GR-OPS-03 (runbook), GR-OPS-05 (README)
- `.github/instructions/api-standards.md` — padrão OpenAPI detalhado
- `.github/skills/adr-generator/SKILL.md` — geração de ADRs
- `.github/skills/postmortem-generator/SKILL.md` — geração de postmortems
