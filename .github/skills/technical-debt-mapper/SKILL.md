---
name: technical-debt-mapper
description: Identifica, classifica e prioriza dívida técnica em uma codebase, gerando um mapa estruturado com esforço estimado, impacto e plano de remediação incremental
version: 1.0.0
appliesTo:
  - Multi-stack
  - Discovery
---

# Skill: Technical Debt Mapper

## Quando aplicar esta skill

Use esta skill durante discovery de sprint, refinamento de backlog, ou quando a equipe sente desaceleração por dívida técnica acumulada mas não tem visibilidade do que existe. Gera artefato auditável de dívida técnica.

---

## Instrução 1 — Tipos de dívida técnica a identificar

```
Para o serviço/módulo [nome], identifique dívida técnica nos seguintes eixos:

1. ARQUITETURA
   - Dependências circulares entre módulos
   - Acoplamento excessivo (classes/módulos com muitas responsabilidades)
   - Patterns obsoletos ou contrários a standards atuais
   - Ausência de separação de camadas (domain/infra/app)
   - God classes ou métodos com complexidade ciclomática > 10

2. QUALIDADE
   - Cobertura de testes < meta (< 90%)
   - Código duplicado (SonarQube > 3%)
   - Testes flaky ou sem asserções reais
   - Mocks de mocks (testa a infraestrutura de teste, não a lógica)
   - Testes funcionais sem testes unitários de base

3. SEGURANÇA
   - Versões de dependências com CVEs conhecidos
   - Práticas obsoletas de segurança (ex: MD5, SHA1 para hashes críticos)
   - Tratamento inseguro de inputs (ausência de validação)
   - Exposição de informações em logs

4. OPERABILIDADE
   - Ausência de métricas RED (Rate, Errors, Duration)
   - Logs não estruturados ou sem correlation ID
   - Ausência de health check ou SLO
   - Ausência de runbook para serviço em produção

5. TECNOLOGIA
   - Versões de frameworks/runtimes desatualizados (EOL ou < LTS)
   - Dependências sem uso detectadas
   - Configurações hardcoded que deveriam ser externalizadas
   - Scripts manuais que deveriam ser automatizados

6. DOCUMENTAÇÃO
   - README desatualizado ou ausente
   - ADRs faltando para decisões importantes já tomadas
   - Código complexo sem documentação mínima de intent
```

---

## Instrução 2 — Classificar e priorizar cada item

Para cada item de dívida identificado:

```markdown
| ID | Tipo | Componente | Descrição | Impacto | Esforço | Prioridade |
|----|------|-----------|-----------|---------|---------|------------|

Onde:
- Impacto: Alto (bloqueia novas features / causa incidentes) | Médio (desacelera) | Baixo (cosmético/código morto)
- Esforço: < 1 dia | 1-3 dias | 1 sprint | > 1 sprint
- Prioridade: Imediata | Alta | Normal | Baixa
```

**Regras de priorização**:

| Condição | Prioridade resultante |
|----------|----------------------|
| CVE crítico/alto + em produção | Imediata (fora da dívida regular — è bug de segurança) |
| Impacto Alto + Esforço < 1 sprint | Alta |
| Está impedindo uma feature planejada no próximo quarter | Alta |
| Impacto Alto + Esforço > 1 sprint | Normal (quebrar em tarefas menores) |
| Impacto Médio/Baixo | Normal ou Baixa |
| Código morto sem uso | Baixa (pode ir para um "dia de limpeza") |

---

## Instrução 3 — Template do mapa de dívida técnica

Criar em `docs/tech-debt.md`:

```markdown
# Mapa de Dívida Técnica — [Serviço/Módulo]

**Criado em**: [data]  
**Última atualização**: [data]  
**Squad responsável**: [squad]  
**Score de dívida atual** (SonarQube): [valor]

---

## Resumo executivo

| Categoria | Total | Prioridade Imediata | Alta | Normal |
|-----------|-------|---------------------|------|--------|
| Arquitetura | 0 | 0 | 0 | 0 |
| Qualidade | 0 | 0 | 0 | 0 |
| Segurança | 0 | 0 | 0 | 0 |
| Operabilidade | 0 | 0 | 0 | 0 |
| Tecnologia | 0 | 0 | 0 | 0 |
| Documentação | 0 | 0 | 0 | 0 |

---

## Itens de dívida

### 🔴 Prioridade Imediata

| ID | Tipo | Componente | Descrição | Impacto | Esforço | Story |
|----|------|-----------|-----------|---------|---------|-------|
| TD-001 | Segurança | `pom.xml` | CVE-2021-44228 Log4j em dependência transitiva | Alto | < 1 dia | [link] |

### 🟠 Alta Prioridade

| ID | Tipo | Componente | Descrição | Impacto | Esforço | Story |
|----|------|-----------|-----------|---------|---------|-------|
| TD-002 | Qualidade | `OrderService` | Cobertura de 45% — abaixo da meta 90% | Alto | 1 sprint | [link] |

### 🟡 Normal

| ID | Tipo | Componente | Descrição | Impacto | Esforço | Story |
|----|------|-----------|-----------|---------|---------|-------|
| TD-003 | Arquitetura | Controllers | Lógica de negócio em controllers | Médio | 2-3 dias | [link] |

### 🔵 Baixa

| ID | Tipo | Componente | Descrição| Impacto | Esforço | Story |
|----|------|-----------|---------|---------|---------|-------|
| TD-004 | Documentação | `docs/` | README desatualizado | Baixo | < 1 dia | [link] |

---

## Plano de remediação por sprint

### Capacidade recomendada por sprint para dívida técnica
- Regra geral: 20% da capacidade da sprint (quando SLO > 50% budget)
- Situação crítica (SLO budget < 25%): 50% para confiabilidade

### Sprint atual — itens selecionados
- [ ] TD-001 — [assignee]
- [ ] TD-003 — [assignee]

### Backlog estruturado de dívida
[Link para épico/milestone de dívida técnica no GitLab]

---

## Histórico de remediações

| ID | Data resolução | Responsável | Resultado |
|----|----------------|-------------|-----------|
| [ID] | [data] | [nome] | [o que foi feito] |
```

---

## Instrução 4 — Integrar ao processo de refinamento

Adicionar ao processo de sprint:

1. **Sprint Planning**: reservar 20% da capacidade para dívida de prioridade Alta/Imediata
2. **Backlog Refinement mensal**: revisar mapas de dívida e repriorizar
3. **Definição de Pronto**: todo PR que toca componente com dívida mapeada inclui redução do item ou link para issue de follow-up
4. **Revisão trimestral**: medir evolução do score de dívida (SonarQube + cobertura + CVEs)

---

## Métricas de evolução da dívida técnica

| Métrica | Fonte | Frequência |
|---------|-------|-----------|
| SonarQube debt ratio | SonarQube | Semanal |
| CVEs abertos (Critical/High) | Fortify SCA | Por build |
| Cobertura de testes | JaCoCo/Istanbul | Por build |
| Itens de dívida no mapa | `docs/tech-debt.md` | Mensal |
| Velocidade de remediação | GitLab milestones | Trimestral |

---

## Referências

- `.github/instructions/quality-gates.md` — metas numéricas de qualidade
- `.github/instructions/guardrails.md` — GR-QUA-01 a GR-QUA-05
- `governance/metrics-framework.md` — métricas de engenharia
- `governance/adoption-metrics.md` — métricas de impacto
- `.github/skills/dependency-risk-review/` — CVEs em dependências
