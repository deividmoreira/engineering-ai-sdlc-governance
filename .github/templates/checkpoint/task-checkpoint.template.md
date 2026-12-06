# Template de checkpoint durável

Use o [protocolo de retomada](../../skills/task-context-discovery/SKILL.md#checkpoint-durável-por-task). Grave um checkpoint conciso, com meta de até **8 KiB em UTF-8**. Mantenha as evidências detalhadas e o plano em seus próprios artefatos. Registre somente caminhos relativos ao repo, referências e fatos objetivos. Exclua dados pessoais ou de pagamento, segredos, URLs com credenciais, transcrições, comandos com argumentos sensíveis e saídas brutas.

```markdown
# Checkpoint: <TASK-KEY> — <título curto>

- **Repo ID:** `<repositoryId>`
- **Branch:** `<branch original>`
- **Task:** `<TASK-KEY>`
- **Plano aprovado:** `docs/plans/<arquivo-da-versão-aprovada>.md`
- **Jira baseline:** `<contentHash aprovado ou indisponível>`
- **Etapa:** planejada | implementação em andamento | aguardando DoD | bloqueada | DoD aprovado
- **Última atualização:** <ISO 8601> por <agente>

## Objetivo e critérios de aceite

- <objetivo em uma frase e referência à fonte>
- CA-01 · <critério> — <pendente | implementado | verificado> · <evidência ou referência>

## Decisões e progresso

- <decisão, fase concluída ou arquivo relevante, com referência>

## Evidências

- CA-01 · <comando sanitizado e resultado resumido> · <referência ao relatório, se houver>
  - HEAD: `<head>`
  - Worktree: `<worktreeId>`
  - Insumos: `<repo-relative-file>`, `<outro-arquivo>`
  - Hash dos insumos: `<inputsHash, ou indisponível>`

## Pendências e bloqueios

- <item, ou nenhum>

## Próximo passo

<próxima ação e agente responsável>
```

Use os IDs de aceite do plano ou atribua IDs locais estáveis. Ao atualizar, resuma o estado atual e mantenha os mesmos IDs. Anote o HEAD, worktree e hash **por evidência**, somente após coletá-la. Se nenhum insumo verificável estiver disponível, mantenha a evidência como histórico. Alterar a etapa ou o plano nunca promove uma evidência anterior a verificada.
