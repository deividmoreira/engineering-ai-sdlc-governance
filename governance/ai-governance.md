# Governança de Inteligência Artificial

Política corporativa para uso de IA no ciclo de desenvolvimento de software (SDLC). Define o que é permitido, o que é proibido, como auditar e como manter a responsabilidade humana.

---

## Princípios

1. **IA amplifica, não substitui** — código AI exige compreensão e revisão humana antes de aceite
2. **Segurança primeiro** — dados regulados, PCI, PII e secrets nunca entram em prompts
3. **Ferramentas aprovadas** — somente tools do catálogo corporativo; shadow AI é risco de supply chain
4. **Rastreabilidade** — uso de IA no código deve ser auditável e reversível
5. **Guardrails universais** — código gerado por IA está sujeito a todos os mesmos guardrails de código humano, sem exceções
6. **Anti-complacência** — o desenvolvedor é responsável pelo código que aceita, independente da origem

---

## Context budget (custo de tokens/AI Credits)

Customizações always-on (`AGENTS.md`, `.instructions.md` com `applyTo: "**"`) são injetadas em **100% dos turnos de chat**, independente da relevância para a tarefa atual, e pesam no consumo de tokens/AI Credits.

- Reservar `applyTo: "**"` só para regras verdadeiramente universais; protocolos usados por um subconjunto de agentes devem virar skill sob demanda (progressive disclosure)
- Manter `AGENTS.md` enxuto — detalhes, exemplos e troubleshooting vivem em documentos referenciados, não inline
- Ver decisão completa e baseline medido em [ADR-0003](../docs/adr/0003-context-budget-progressive-disclosure.md)

---

## Catálogo de ferramentas aprovadas

| Ferramenta | Categoria | Casos de uso permitidos | Restrições |
|------------|-----------|-------------------------|-----------|
| GitHub Copilot | Assistente de código | Autocompletar, refactor, testes, explicações | Não usar com arquivos PCI/PII abertos no editor |
| Copilot Chat | Chat de código | Revisão, debug, arquitetura, geração de boilerplate | Não colar dados de produção ou logs com PII |
| Copilot Agents | Agentes autônomos | Tasks de desenvolvimento com supervisão | Sempre validar diff completo antes de aceite |

> Ferramentas não listadas neste catálogo são **não aprovadas**. Uso de ferramentas não aprovadas viola GR-AI-03 e deve ser reportado ao Engineering Enablement.

---

## Casos de uso permitidos

| Caso de uso | Nível | Requisito adicional |
|-------------|-------|---------------------|
| Autocompletar código boilerplate | ✅ Livre | Revisar antes de aceitar |
| Gerar testes unitários | ✅ Livre | Validar cobertura e lógica |
| Explicar código desconhecido | ✅ Livre | — |
| Refactor de código não-crítico | ✅ Livre | Code review padrão |
| Gerar código de autenticação / autorização | ⚠️ Restrito | Review obrigatório por security agent + 2 aprovações |
| Gerar lógica de negócio core banking | ⚠️ Restrito | Review obrigatório por 2 developers seniores |
| Modificar pipelines CI/CD | ⚠️ Restrito | Review por Platform Engineering |
| Modificar configuração de infraestrutura | ⚠️ Restrito | Review por Platform Engineering + Architecture |
| Gerar queries SQL sobre dados de produção | 🚫 Proibido | — |
| Copiar logs de produção para o chat | 🚫 Proibido | — |
| Usar IA em dados PCI (PANs, CVVs, etc.) | 🚫 Proibido | — |
| Auto-merge de código AI sem revisão humana | 🚫 Proibido | — |

---

## Política de data residency e privacidade

### O que NUNCA deve entrar em prompts

- Dados de cartões de crédito (PANs, CVVs, datas de expiração)
- CPF, RG, passaporte, dados de identidade de clientes
- Tokens de autenticação, API keys, senhas, secrets
- Logs de produção com contexto de transações reais
- Dados financeiros de clientes (saldos, extratos, movimentações)
- Informações de empregados (salários, avaliações, dados de RH)
- Dados sob NDA ou classificados como confidenciais

### Boas práticas de contexto seguro

```
❌ PROIBIDO:
"Tenho um bug nessa função que processa PANs: [cola código com dados reais]"

✅ CORRETO:
"Tenho um bug nessa função de tokenização. Aqui está a lógica sem dados reais:"
[cola código com dados mockados/ofuscados]
```

- Usar dados sintéticos / mockados em exemplos
- Ofuscar nomes de variáveis que revelem arquitetura crítica quando necessário
- Fechar arquivos com PII/PCI no editor antes de usar Copilot inline

---

## Requisitos de revisão por criticidade

| Nível | Definição | Processo de review |
|-------|-----------|-------------------|
| **L1 — Padrão** | Código não-crítico (boilerplate, testes, utilitários) | Code review normal (GR-QUA-04) |
| **L2 — Sensível** | Auth, infraestrutura, pipelines, lógica financeira | 2 aprovações humanas + skill `ai-assisted-development` |
| **L3 — Crítico** | PCI DSS in-scope, dados de clientes, core banking | Proibido geração automática — somente assistência explicativa |

### Checklist de revisão de código AI (nível L1 e L2)

- [ ] Li e compreendo cada linha aceita — não apenas "looks good"
- [ ] Testei o código, não apenas confiei na geração
- [ ] Verifiquei que nenhum token/secret foi gerado hardcoded
- [ ] A lógica de negócio está correta, não apenas sintaticamente válida
- [ ] Não há dependências novas adicionadas silenciosamente
- [ ] O código segue os padrões do `.github/instructions/` aplicável à stack

---

## Anti-padrão: complacência com IA

> "Complacency with AI-generated code" — ThoughtWorks Technology Radar Vol.33 (Nov/2025)

Sinais de alerta:
- Aceitar autocompletar sem ler o código gerado
- Confiar em comentários AI auto-gerados como documentação ("deve estar certo")
- Não rodar testes após aceitar sugestões grandes
- Fazer merge de PR baseado em "AI gerou, deve estar OK"
- Usar AI para contornar entendimento de código legado

**O desenvolvedor é sempre responsável pelo código que aceita, independente da origem.**

---

## Auditabilidade e rastreabilidade

### GitLab — configurações recomendadas

- PRs com mudanças AI-assistidas devem incluir label `ai-assisted` (recomendado, não obrigatório)
- Commits de código AI devem seguir o padrão normal de mensagem — não há formato especial
- Hook `ai-tool-check.sh` verifica ferramentas não aprovadas no ambiente

### Coleta de métricas de uso

O script `ci-hooks/collect-metrics.sh` agrega métricas de uso de AI via GitLab API. Métricas coletadas:
- Taxa de aceitação de sugestões (se telemetria disponível)
- PR lead time (proxy de eficiência com AI)
- Hook bypass rate (indica complacência ou atrito)

Métricas detalhadas em `governance/metrics-framework.md`.

---

## Processo para tools não aprovadas

1. Developer identifica necessidade de tool não-listada
2. Abre issue no repositório de governança com justificativa
3. Engineering Enablement avalia em até 5 dias úteis:
   - Análise de segurança (data residency, vulnerabilidades, ToS)
   - Verificação de duplicidade com tools existentes
   - Processo de aprovação via `governance/security-approval.md`
4. Se aprovada: adicionada ao catálogo neste arquivo + comunicação para todos os squads
5. Se negada: feedback documentado na issue

---

## Governança e responsabilidades

| Responsável | Escopo |
|-------------|--------|
| Engineering Enablement | Curadoria do catálogo, métricas de uso, treinamento |
| DevSecOps | Avaliação de segurança de novas tools, auditorias |
| Developers | Revisão de código AI, compliance com política de prompts |
| Tech Leads | Enforcement em code review, escalar violações |

---

## Referências

- `.github/instructions/ai-usage-policy.md` — regras técnicas detalhadas por stack
- `.github/instructions/guardrails.md` — GR-AI-01 a GR-AI-04 (regras invioláveis)
- `governance/metrics-framework.md` — métricas de uso de AI
- `governance/exception-process.md` — processo para tools fora do catálogo
- `.github/skills/ai-assisted-development/` — guia de desenvolvimento com AI
- ThoughtWorks Radar Vol.33: "Complacency with AI-generated code"
- DORA AI Capabilities Model (2025): "Clear + communicated AI stance"
