---
name: incident-triage
description: Auxiliar na triagem inicial de incidentes com foco em impacto e contenção.
category: release-ops
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Auxiliar na triagem inicial de incidentes com foco em classificação de severidade, avaliação de impacto e ações de contenção imediata, garantindo resposta rápida e proporcional ao risco.

# Quando usar

- Ao receber alerta de degradação ou indisponibilidade de serviço
- Ao identificar comportamento anômalo em produção (erros, latência, perda de dados)
- Ao ser acionado por equipe de operações ou monitoração
- Ao avaliar se um problema relatado é incidente ou melhoria
- Após deploy que gerou comportamento inesperado

# Instruções

1. Classifique a **severidade** usando a matriz:
   - **SEV1 (Crítico)**: Serviço indisponível ou perda de dados em produção. SLA resposta: 15 min.
   - **SEV2 (Alto)**: Funcionalidade crítica degradada, impacto em receita ou usuários. SLA resposta: 30 min.
   - **SEV3 (Médio)**: Funcionalidade secundária impactada, workaround disponível. SLA resposta: 2h.
   - **SEV4 (Baixo)**: Problema cosmero, sem impacto funcional. SLA resposta: 24h.
2. Responda as perguntas de **avaliação inicial**:
   - **Quem** está sendo impactado? (todos, segmento, interno)
   - **O quê** está falhando? (endpoint, serviço, banco, infraestrutura)
   - **Quando** começou? (hora exata, correlação com deploy)
   - **Onde** está o problema? (região, cluster, pod)
   - **Qual o impacto** em receita, usuários, dados?
3. Execute ações de **contenção imediata**:
   - Rollback de deploy recente (se correlacionado)
   - Escalar pods/recursos se problema de capacidade
   - Ativar fallback ou feature flag para desabilitar funcionalidade
   - Drenar tráfego de instância problemática
4. Comunique os stakeholders usando template padronizado
5. Documente timeline de eventos desde a detecção
6. Identifique **hipóteses** para causa raiz (máximo 3)
7. Atribua **dono do incidente** e responsável por cada hipótese
8. Programe **atualizações periódicas** (SEV1: a cada 15min, SEV2: a cada 30min)

# Checklist de verificação

- [ ] Severidade classificada (SEV1-SEV4)
- [ ] Impacto avaliado (usuários, receita, dados)
- [ ] Correlação com deploy recente verificada
- [ ] Ação de contenção executada ou descartada
- [ ] Stakeholders comunicados
- [ ] Timeline documentada
- [ ] Hipóteses de causa raiz listadas
- [ ] Dono do incidente atribuído
- [ ] Canal de comunicação definido
- [ ] Frequência de atualização estabelecida

# Exemplos

## Bom: triagem estruturada de SEV1
```markdown
## Incidente: API de Pagamentos retornando 503

**Severidade**: SEV1
**Início**: 2025-03-15 14:32 UTC
**Impacto**: 100% dos usuários, pagamentos não processados
**Correlação**: Deploy v2.4.1 às 14:20 UTC

**Contenção**: Rollback para v2.4.0 executado às 14:38 UTC
**Status**: Serviço restaurado às 14:40 UTC

**Hipóteses**:
1. Query N+1 introduzida em v2.4.1 sobrecarregou o banco
2. Novo endpoint sem timeout saturou pool de conexões
```

## Ruim: triagem sem estrutura
```
API parou de funcionar. Reiniciamos os pods.
```

# Escalation

- SEV1 → notificar imediatamente: tech lead, gerente de engenharia, gestão
- SEV2 → notificar: tech lead e time de platão
- Incidente com perda de dados → escalar para DPO e time de segurança
- Incidente em sistema PCI → seguir protocolo de resposta a incidente PCI

# Referências

- `.github/instructions/observability.md`
- `.github/instructions/guardrails.md`
