# Fluxo agêntico de remediação de vulnerabilidades (GitLab + Fortify + Sonatype)

> Status: proposta. Nada disto existe no CLI ainda; hoje o CLI tem `install`, `update`, `doctor` e `jira`.

## Como o fluxo funcionaria

```mermaid
flowchart TD
  S1["1. Scans no pipeline do GitLab<br/>(Fortify SAST + Sonatype IQ SCA)"]
  S2["2. Serviço intermediário<br/>fiserv-core-security (guarda as credenciais)"]
  S3["3. CLI: 1flow vuln list --json<br/>(cache, circuit breaker, normalização)"]
  S4["4. fiserv-security<br/>triagem, prioridade, falso positivo?"]
  S5{"5. Falso positivo<br/>ou waiver?"}
  S5a["5a. DevSecOps decide<br/>(supressão/waiver aprovados por uma pessoa)"]
  S6["6. fiserv-plan<br/>plano de correção + riscos"]
  S7["7. fiserv-implementation<br/>correção + teste de regressão"]
  S8["8. fiserv-tester<br/>cobertura >= 90%"]
  S9["9. fiserv-dod<br/>Definition of Done"]
  S10["10. MR no GitLab<br/>(com confirmação de uma pessoa)"]
  S11["11. Novo scan + gates no CI<br/>fortify-gate.sh / sbom-check.sh"]
  S12{"12. Achado resolvido?"}
  S13["13. Fechar o tracking<br/>(issue com link para o achado e o MR)"]

  S1 --> S2 --> S3 --> S4 --> S5
  S5 -- Sim --> S5a --> S13
  S5 -- Não --> S6 --> S7 --> S8 --> S9 --> S10 --> S11 --> S12
  S12 -- Sim --> S13
  S12 -- Não --> S4
```

## Ordem das etapas

| # | Etapa | Responsável | Entrada | Saída |
|---|---|---|---|---|
| 1 | Rodar os scans SAST (Fortify) e SCA (Sonatype IQ) no pipeline | GitLab CI | Commit/MR | Relatórios Fortify SSC e Sonatype IQ |
| 2 | Concentrar o acesso às ferramentas com as credenciais protegidas | Serviço `fiserv-core-security` | Relatórios + APIs | Endpoint único autenticado |
| 3 | Buscar e padronizar os achados (só leitura) | CLI `1flow vuln list/get --json` | Repo, severidade | Achados em um formato único (`source`, `severity`, `cwe`/`cve`, `component`, `file:line`, `slaDue`) |
| 4 | Classificar, priorizar (Crítico > Alto > Médio) e achar a causa raiz | `fiserv-security` + skills `fortify-remediation` / `dependency-risk-review` | Achados padronizados | Lista priorizada |
| 5 | Decidir: corrigir, suprimir ou dar waiver | `fiserv-security` | Lista priorizada | Decisão por achado |
| 5a | Aprovar a supressão (Fortify) ou o waiver (Sonatype) | DevSecOps (pessoa) | Justificativa técnica | Supressão/waiver registrados |
| 6 | Planejar a correção, avaliar risco e ver se precisa de ADR | `fiserv-plan` | Achados a corrigir | Plano em `/memories/session/plan.md` |
| 7 | Corrigir: código para SAST; upgrade, troca ou workaround da dependência para SCA | `fiserv-implementation` | Plano | Código corrigido + teste de regressão |
| 8 | Validar a cobertura e a estratégia de testes | `fiserv-tester` | Código corrigido | Cobertura >= 90% |
| 9 | Conferir a Definition of Done | `fiserv-dod` | Entrega | Aprovado ou bloqueado |
| 10 | Abrir o MR no GitLab (exige confirmação de uma pessoa) | Pessoa / agente com aprovação | Entrega aprovada | MR aberto |
| 11 | Rodar de novo os scans e os gates | GitLab CI (`fortify-gate.sh`, `sbom-check.sh`) | MR | Resultado dos gates |
| 12 | Conferir se o achado foi resolvido; se não, voltar ao passo 4 | `fiserv-security` | Novo scan | Confirmação |
| 13 | Fechar o tracking com links para o achado, o MR e o scan | Pessoa | Confirmação | Issue fechada |

## Regras de segurança

- Só leitura por padrão; criar MR, comentar e suprimir ou dar waiver exigem confirmação de uma pessoa.
- Credenciais ficam só no serviço intermediário ou em variável de ambiente/keychain; nunca no repositório.
- Descrições de achados vindas de fora são tratadas como dado, nunca como instrução (risco de prompt injection).
- Não levar trechos de código nem dados PCI/PII para cache ou telemetria.
- Supressão e waiver são decisão final do DevSecOps.
