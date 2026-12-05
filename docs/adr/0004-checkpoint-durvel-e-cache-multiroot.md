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

1. **Cache de sessão passa a ser uma chave composta** por `repo` (nome do repositório), `worktree` (caminho absoluto do `git rev-parse --show-toplevel`), `branch` e `head_sha` (SHA validado no momento da descoberta), além dos campos já existentes (`path`, `nivel`, `status`). Qualquer leitura subsequente do cache **compara os quatro primeiros campos com o estado git atual**; divergência em qualquer um invalida o cache e reexecuta a descoberta (Nível 1→3).
2. **`head_sha` diferente do HEAD atual não invalida o cache de descoberta** (o arquivo de contexto da task não muda com commits de código), mas **marca qualquer checkpoint associado como "requer revalidação"** — evidências de teste/build vinculadas ao SHA antigo não podem ser reapresentadas como válidas sem nova execução.
3. **Checkpoint durável por task** é um arquivo de convenção `docs/contexts/task/<FEATURE-KEY>/<TASK-KEY>-checkpoint.md`, **versionado no repositório de produto** (não em `/memories/`), sibling do arquivo de contexto gerado pelo backend. Ele registra: identidade da task, repositório/branch/HEAD da última atualização, escopo, itens concluídos/pendentes, arquivos afetados, evidências (comandos e resultado, nunca payload sensível), decisões tomadas, bloqueios e próximo passo. Template em `.github/templates/checkpoint/task-checkpoint.template.md`.
4. **O cache de sessão aponta para o checkpoint, não o substitui.** `/memories/session/task-context.md` ganha um campo opcional `checkpoint: <path|nenhum>`. A fonte de verdade para retomada entre sessões é sempre o arquivo versionado, nunca a memória de sessão.
5. **Responsabilidade de escrita é dos agentes, não do hook.** `session-start.sh` permanece shell puro (sem acesso à tool de memória) e passa a **emitir** `repo`, `worktree` e `head_sha` na mensagem ao agente, além de sinalizar se existe um `*-checkpoint.md` sibling. O agente (`fiserv-plan` ao aprovar o plano, `fiserv-implementation` ao final de cada fase, `fiserv-dod` ao concluir a validação) grava/atualiza o checkpoint e o cache de sessão.
6. **Fail-open preservado.** Ausência de checkpoint, checkpoint malformado ou impossibilidade de escrita nunca bloqueiam plano, implementação ou DoD — apenas reduzem o contexto reaproveitável.
7. **Nenhum secret, PII ou transcript de conversa** é permitido no checkpoint, mesmo sendo versionado — apenas fatos objetivos (SHAs, caminhos de arquivo do repo, comandos executados, resultado resumido).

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
- Evidência vinculada a HEAD antigo é sinalizada para revalidação em vez de silenciosamente reaproveitada
- Convenção reutiliza a mesma pasta (`docs/contexts/task/<FEATURE-KEY>/`) já usada pelo arquivo de contexto gerado pelo backend, sem novo diretório

**Negativas / Riscos**:
- Escrita do checkpoint depende do agente seguir o protocolo — não há enforcement mecânico (mesma limitação já aceita em ADR-0003 para skills)
- Checkpoint pode crescer ao longo de uma task longa — o template limita a itens objetivos e sugere resumo, não log completo
- Este ADR define o padrão no framework; a adoção nos repositórios de produto (UI/backend) é entregue por tasks separadas (F03/B02) e não está implementada aqui

---

## Referências

- [ADR-0003 — Context Budget via Progressive Disclosure](0003-context-budget-progressive-disclosure.md)
- [.github/skills/task-context-discovery/SKILL.md](../../.github/skills/task-context-discovery/SKILL.md)
- [.github/templates/checkpoint/task-checkpoint.template.md](../../.github/templates/checkpoint/task-checkpoint.template.md)
- [.github/hooks/task-context/session-start.sh](../../.github/hooks/task-context/session-start.sh)
