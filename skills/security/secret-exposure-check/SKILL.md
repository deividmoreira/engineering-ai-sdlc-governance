---
name: secret-exposure-check
description: Verificar risco de exposição de segredos no código, config ou pipeline.
---

# Objective
Verificar risco de exposição de segredos no código, config ou pipeline.

# Use when
Ao revisar código, manifests, variáveis e scripts.

# Instructions
1. Entenda o contexto da mudança e a intenção do usuário.
2. Aplique padrões corporativos relacionados ao tema da skill.
3. Produza um resultado claro, acionável e consistente com o SDLC.
4. Destaque riscos, trade-offs e pendências quando existirem.
5. Sugira próximos passos mínimos e seguros.

# Required checks
- Sem segredo hardcoded
- Uso adequado de secret store
- Logs limpos
