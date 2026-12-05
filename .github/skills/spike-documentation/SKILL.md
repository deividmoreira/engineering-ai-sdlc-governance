---
name: spike-documentation
description: Estrutura e documenta um spike técnico de forma rastreável, com objetivo claro, hipótese, critérios de sucesso e decisão documentada ao final
version: 1.0.0
appliesTo:
  - Multi-stack
  - Discovery
---

# Skill: Spike Documentation

## Quando aplicar esta skill

Use esta skill quando a equipe precisa investigar uma incerteza técnica antes de comprometer com uma implementação. Spikes mal documentados geram retrabalho e perda de conhecimento. Referência: `.github/instructions/documentation-standards.md`.

---

## Instrução 1 — Identificar se a incerteza justifica um spike

**Um spike é necessário quando**:
- A estimativa de uma story tem variância alta (> 3x)
- Existe dúvida sobre viabilidade técnica de uma abordagem
- Há múltiplas opções de solução e o time não tem evidência para escolher
- Uma nova tecnologia, biblioteca ou integração está sendo avaliada

**Um spike NÃO é necessário quando**:
- A incerteza é pequena (pode ser resolvida em < 2h de pesquisa individual)
- A solução já foi implementada em outro serviço da organização (consultar antes)
- A questão é sobre preferência de estilo, não de viabilidade

```
Perguntas para validar necessidade do spike:

1. Qual é a pergunta específica que o spike deve responder?
2. Sem o spike, qual é a variância da estimativa da story?
3. O conhecimento existe em outro lugar do time/organização?
4. Qual é o timebox máximo (horas/dias) que justifica o spike?
```

---

## Instrução 2 — Template de spike document

Criar em `docs/spikes/[YYYYMMDD]-[descricao-slug].md`:

```markdown
# Spike — [Título da incerteza técnica]

**ID**: SPIKE-[YYYY-MM]-[N]  
**Data início**: [YYYY-MM-DD]  
**Timebox**: [N horas | N dias]  
**Responsável(is)**: [nomes]  
**Sprint**: [número]  
**Story relacionada**: [link ou ID]

---

## Contexto

[Contexto de 2-3 parágrafos explicando por que este spike existe.
O que estamos tentando construir? Qual incerteza está bloqueando a estimativa?]

---

## Pergunta principal

> [Formular como uma pergunta de sim/não ou com resposta específica esperada]

**Exemplo**: "É possível integrar com o sistema X via API REST sem custom client,
usando apenas Spring WebClient com os headers OAuth2 requeridos?"

---

## Hipóteses

1. **Hipótese 1** (mais provável): [descrição]
2. **Hipótese 2**: [descrição]
3. **Hipótese 3** (menos provável): [descrição]

---

## Critérios de sucesso

O spike é bem-sucedido se:

- [ ] [Critério mensurável 1]
  - **Exemplo**: "Conseguir autenticar e fazer uma requisição de leitura sem erros"
- [ ] [Critério mensurável 2]
- [ ] Decision dokumentada com evidência

---

## Abordagens a investigar

| Abordagem | Hipótese | Pontos positivos | Riscos/contras |
|-----------|---------|-----------------|---------------|
| A — [nome] | [hipótese] | [prós] | [contras] |
| B — [nome] | [hipótese] | [prós] | [contras] |
| C — [nome] | [hipótese] | [prós] | [contras] |

---

## Como conduzir o spike

### Escopo O QUE SIM investigar
- [Item específico de investigação 1]
- [Item específico de investigação 2]

### Escopo O QUE NÃO investigar (para manter o timebox)
- [Não investigar X — é fora do escopo]
- [Performance em escala — não é a pergunta deste spike]

---

## Resultado (preenchido ao final do spike)

**Data de encerramento**: [YYYY-MM-DD]  
**Tempo real utilizado**: [X horas — dentro/fora do timebox]

### Resposta à pergunta principal

[Resposta clara, direta. Sim ou não. Com evidência.]

### O que foi descoberto

[Descobertas, surpresas, aprendizados — positivos e negativos]

### Artefatos produzidos

- [ ] Código de prova de conceito em `branch/spike/[nome]`
- [ ] Diagrama/arquitetura em `docs/diagrams/`
- [ ] Outros: [lista]

### Decisão

**Abordagem escolhida**: [A | B | C | outra | nenhuma — inviável]

**Justificativa**:
[Por que esta abordagem foi escolhida. Links para evidências.]

**Impacto na story original**:
- Estimativa revisada: [___ pontos | ___ dias]
- Mudanças de escopo necessárias: [lista]
- Novos riscos identificados: [lista]
- Dívida técnica antecipada: [lista]

**Próximos passos**:
- [ ] [Ação 1 — responsável — prazo]
- [ ] [Ação 2 — responsável — prazo]

---

## Referências consultadas

- [Link para docs/APIs/repos relevantes]
- [Link para spike anterior similar se existir]
```

---

## Instrução 3 — Boas práticas de condução de spike

### Timebox obrigatório

```
Nunca iniciar um spike sem timebox definido.
Se ao atingir o timebox a pergunta não foi respondida:
  → Documentar o que foi descoberto (mesmo que inconclusivo)
  → Decidir: estender com novo timebox OU decidir com informação parcial
  → Nunca deixar spike "em aberto indefinidamente"
```

### Spike técnico vs. spike de design

| Tipo | Quando usar | Artefato resultante |
|------|------------|---------------------|
| Técnico | Viabilidade de implementação | Código PoC + decisão documentada |
| Design/UX | Usabilidade de uma solução | Protótipo + feedback estruturado |
| Integração | Compatibilidade com sistema externo | Teste de integração + mapeamento |
| Dados | Modelagem de esquema | ERD + validação com volume de dados |

### Cuidados ao descartar código de spike

```sh
# Código de spike NÃO vai para main/develop
# Guardar em branch de spike para referência ou descartar após documentação
git checkout -b spike/[nome-do-spike]

# Ao encerrar: se o código foi útil, documentar onde está
# Se não vai ser reaproveitado: branch pode ser deletada após 30 dias
```

---

## Anti-padrões de spike

| Anti-padrão | Consequência |
|-------------|-------------|
| Spike sem pergunta clara | Equipe não sabe quando parar |
| Timebox não respeitado | Spike vira mini-projeto não planejado |
| Spike que constrói código de produção | Confunde exploração com delivery |
| Resultado não documentado | Próximo dev refaz o spike |
| Não consultar equipes que já resolveram o problema | Reinvenção desnecessária |
| Spike para aprendizado pessoal | Não é spike — é treinamento |

---

## Referências

- `.github/instructions/documentation-standards.md` — padrões de documentação
- `.github/skills/adr-generator/` — quando o spike resultar em decisão arquitetural, criar ADR
- `.github/skills/prd-refinement/` — refinamento de stories após spike
- `governance/skill-lifecycle.md` — spike pode resultar em nova skill se gerar conhecimento reutilizável
