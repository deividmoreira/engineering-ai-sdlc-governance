# ADR-0004: Checkpoint durável por task e cache multi-root

**Data**: 2026-09-18
**Status**: Aceito
**Contexto**: `onefiserv-flow-framework` (task-context-discovery, agentes fiserv-plan/fiserv-implementation/fiserv-dod)
**Decisores**: Time de plataforma AI SDLC
**Spike relacionado**: auditoria de harness engineering (sessão 2026-09-18)

---

## Contexto e problema

O cache de sessão descrito em `.github/skills/task-context-discovery/SKILL.md` (`/memories/session/task-context.md`) hoje registra apenas `branch`, `path`, `nivel` e `status`. Ele não identifica **repositório** nem **worktree**, e é **limpo ao final da conversa** (memória de sessão). Isso gera dois problemas em um workspace multi-root com branches homônimas:

1. **Colisão de cache**: duas branches `feature/LBCO-927` em repositórios distintos (ex.: `onefiserv-flow-ui` e `onefiserv-flow-core`) podem reutilizar indevidamente o mesmo registro de cache, pois nada no formato distingue a origem.
2. **Perda de progresso entre sessões**: ao encerrar a conversa, decisões, arquivos alterados, evidências de teste e pendências da task somem. Uma nova sessão precisa reler o histórico completo (transcript) ou o usuário precisa reexplicar o contexto — o oposto do "contexto mínimo e retomada isolada" (R5 do plano de harness engineering).

**Drivers de decisão**:
- Nenhum dado de identidade (repo/worktree/HEAD) hoje compõe a chave do cache de descoberta
- Memória de sessão (`/memories/session/`) é explicitamente efêmera — não serve como fonte de verdade entre sessões
- Não pode haver PII, segredo ou transcript de conversa em qualquer artefato persistido, inclusive se versionado em git
- Mudança de HEAD (novo commit) pode invalidar evidência anterior (teste que passava pode falhar após edição concorrente); o mecanismo não pode "confiar cegamente" em aprovação antiga

---

## Decisão

1. **Cache de sessão por repositório, worktree e branch.** Divergência em qualquer dimensão invalida o cache. Se apenas o HEAD mudar, confirme que o arquivo de contexto ainda existe e declara a branch atual. Refaça descobertas negativas, pois a nova revisão pode conter o arquivo.
2. **Um checkpoint versionado por task.** O formato guarda o ID do repositório, branch original, chave da task, plano aprovado, objetivo, critérios de aceite, progresso e próximo passo. Use `docs/contexts/task/<FEATURE-KEY>/<TASK-KEY>-checkpoint.md`; se a feature for desconhecida, a mesma chave ocupa os dois níveis. Preserve o caminho existente depois de validar sua identidade.
3. **O handoff referencia a versão aprovada do plano.** Plan escreve o checkpoint após aprovação explícita e publica o bloco de handoff. Implementation atualiza ao concluir cada fase e antes de encaminhar para o DoD. O DoD atualiza depois de aplicar os gates. Sem checkpoint, use a referência aprovada do plano ou instruções do usuário. O hook continua sugerindo caminhos.
4. **Resultados de verificação identificam seus insumos.** O helper da skill fornece identidade, HEAD completo e hash dos arquivos atuais e de seu estado no índice Git. Compare esses metadados antes de reutilizar uma evidência. Mudanças no worktree, incluindo edições antes do commit, tornam a evidência afetada histórica. O DoD executa os gates exigidos para a validação atual.
5. **A baseline Jira acompanha a aprovação.** Quando confirmada ao vivo, registre apenas o hash aprovado no checkpoint. Uma diferença confirmada após reconsulta volta para alinhamento de escopo.
6. **Artefatos de retomada são opcionais e concisos.** Ausência, conflito de identidade ou impossibilidade de validar uma evidência exige recorrer ao plano ou à fonte e refazer a verificação afetada. Nenhum desses casos remove um gate. A meta de tamanho do checkpoint é 8 KiB. Use somente fatos, referências e resultados sanitizados, sem dados sensíveis, caminhos absolutos, saídas brutas ou transcrições.

O contrato operacional está na [skill de descoberta](../../.github/skills/task-context-discovery/SKILL.md#checkpoint-durável-por-task). A versão anterior usava somente o HEAD para sinalizar evidências vencidas.

---

## Alternativas consideradas

| Opção | Prós | Contras |
|-------|------|---------|
| Manter apenas memória de sessão, sem checkpoint versionado | Menor esforço; nenhum novo arquivo no repo de produto | Não sobrevive ao fim da conversa; não resolve retomada entre sessões (requisito R5) |
| Checkpoint em `/memories/repo/` (memória de repositório do Copilot) | Não exige mudança no repositório de produto | Escopo local à máquina/workspace do desenvolvedor — não acompanha o repositório em outra máquina/clone, nem é revisável em PR |
| Cache global único por branch (sem repo/worktree na chave) | Formato mais simples | Colide entre repositórios/worktrees com branch homônima — o próprio problema relatado na auditoria |
| Reescrever histórico de evidência a cada commit automaticamente via hook | Sempre atualizado | Exigiria acesso de escrita irrestrito do hook a arquivos versionados a cada edição — risco de commit acidental de dado sensível sem revisão do agente |

---

## Consequências

**Positivas**:
- Troca de repositório, worktree ou branch não reaproveita evidência de outro contexto
- Nova sessão pode retomar uma task lendo um único arquivo pequeno, sem transcript
- Evidências vencidas por mudança de HEAD, worktree ou insumos passam por nova verificação
- Convenção reutiliza a mesma pasta (`docs/contexts/task/<FEATURE-KEY>/`) já usada pelo arquivo de contexto gerado pelo backend, sem novo diretório

**Negativas / Riscos**:
- Escrita do checkpoint depende de o agente seguir o protocolo. O cálculo do estado dos insumos é determinístico
- Checkpoint pode crescer ao longo de uma task longa — o template limita a itens objetivos e sugere resumo, não log completo
- Esta mudança distribui o protocolo e os assets pelo framework. A adoção em repositórios de produto requer atualizar seus presets

---

## Referências

- [ADR-0003 — Context Budget via Progressive Disclosure](0003-context-budget-progressive-disclosure.md)
- [.github/skills/task-context-discovery/SKILL.md](../../.github/skills/task-context-discovery/SKILL.md)
- [.github/templates/checkpoint/task-checkpoint.template.md](../../.github/templates/checkpoint/task-checkpoint.template.md)
- [.github/hooks/task-context/session-start.sh](../../.github/hooks/task-context/session-start.sh)
