# Security Approval

## Objetivo

Definir quando e como obter aprovação de DevSecOps para assets de governança que impactam segurança, compliance ou dados regulados.

---

## Quando envolver DevSecOps

### Obrigatório (BLOCKING — não publicar sem aprovação)

- Skills que analisam ou transformam código sensível (auth, crypto, secrets)
- Skills que instruem sobre autenticação, autorização ou gerenciamento de secrets
- Skills que tratam dados regulados (PCI, PII, LGPD)
- Skills que instruem uso de infraestrutura ou pipelines críticos
- Agents com escopo de segurança (security agent, qualquer agent que toque auth/authz)
- Hooks que validam segurança (fortify-gate, validate-no-secrets)
- Qualquer mudança em `.github/instructions/secure-coding.md` ou `.github/instructions/guardrails.md` (GR-SEC-*)

### Recomendado (não-blocking, mas best practice)

- Skills que instruem configuração de infraestrutura (OpenShift, AWS, Docker)
- Instruções que mencionam variáveis de ambiente ou configuração de runtime
- Hooks que modificam pipeline de CI/CD

---

## Critérios mínimos de aprovação

| # | Critério | Verificação |
|---|----------|-------------|
| 1 | Não expor secrets em prompts, exemplos ou outputs | Grep por padrões: `password`, `secret`, `token`, `api_key` |
| 2 | Não registrar dados sensíveis em logs | Verificar outputs e exemplos |
| 3 | Não instruir bypass de controles de segurança | Buscar termos: `skip`, `disable`, `--no-verify`, `suppress` |
| 4 | Preservar rastreabilidade de decisões críticas | ADR ou registro de decisão presente |
| 5 | Não instruir uso de algoritmos deprecated | Verificar: MD5, SHA1, DES, RC4 |
| 6 | Referências a standards de segurança corretas | Links apontam para versão vigente |
| 7 | Exemplos não contêm dados reais | Verificar ausência de IPs, URLs, credenciais reais |

---

## Processo de aprovação

```
┌─────────────────┐     ┌──────────────────┐     ┌──────────────────┐
│ Autor submete   │────▶│ Review técnico   │────▶│ DevSecOps review │
│ MR com asset    │     │ (Eng Enablement) │     │ (se obrigatório) │
└─────────────────┘     └──────────────────┘     └──────────────────┘
                                                          │
                        ┌──────────────────┐     ┌────────▼─────────┐
                        │ Publicação       │◀────│ Aprovado?        │
                        │ (merge)          │ Sim │ (score ≥ 3.5)    │
                        └──────────────────┘     └──────────────────┘
                                                    │ Não
                                                    ▼
                                            Devolver com feedback
```

## Sign-off requirements

| Asset | Quem aprova | Evidência |
|-------|-------------|-----------|
| Skill de segurança | DevSecOps lead + 1 DevSecOps engineer | Approval no MR + comentário |
| Agent de segurança | DevSecOps lead + Architecture | Approval no MR + comentário |
| Guardrail (GR-SEC-*) | DevSecOps lead + Engineering Manager | Approval no MR |
| Hook de segurança | DevSecOps + Platform Engineering | Approval no MR |
| Standard de segurança | DevSecOps lead + Architecture lead | Approval no MR |

## Audit trail

Toda aprovação de segurança deve manter:

- **MR ID**: link para o merge request no GitLab
- **Aprovador**: nome/handle do aprovador DevSecOps
- **Data**: timestamp da aprovação
- **Escopo**: quais assets foram avaliados
- **Condições**: restrições ou observações (se houver)
- **Validade**: permanente (default) ou temporária (com data de expiração)

> O histórico de aprovações fica no GitLab MR history. Não duplicar em documento separado.

## Escalation

| Situação | Escalar para |
|----------|-------------|
| DevSecOps não responde em 3 dias úteis | Engineering Manager |
| Desacordo entre DevSecOps e autor | Architecture lead (decisão final) |
| Asset urgente (hotfix de segurança) | DevSecOps lead direto (SLA: 4h) |
| Exceção de guardrail de segurança | `governance/exception-process.md` |
