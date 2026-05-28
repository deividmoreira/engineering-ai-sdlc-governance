# Accessibility Standards

Requisitos obrigatórios de acessibilidade baseados no **WCAG 2.1 nível AA**. Todo projeto frontend (React, Angular, Flutter) deve cumprir estes padrões para garantir acesso igualitário a todos os usuários.

---

## Princípios WCAG 2.1

### 1. Perceivable (Perceptível)

#### Contraste de cores

| Elemento | Contraste mínimo | Referência WCAG |
|----------|-----------------|-----------------|
| Texto normal (< 18px) | ≥ 4.5:1 | 1.4.3 AA |
| Texto grande (≥ 18px ou ≥ 14px bold) | ≥ 3:1 | 1.4.3 AA |
| Componentes de UI e bordas | ≥ 3:1 | 1.4.11 AA |
| Ícones informativos | ≥ 3:1 | 1.4.11 AA |
| Texto decorativo | Sem requisito | — |

- Validar contra a paleta FIDS (`.github/instructions/design-system-standards.md`)
- Usar ferramentas automatizadas: axe-core, Colour Contrast Analyser
- Nunca depender apenas de cor para transmitir informação (usar ícone + texto + cor)

#### Alternativas textuais

| Elemento | Requisito |
|----------|-----------|
| Imagens informativas | `alt` descritivo obrigatório |
| Imagens decorativas | `alt=""` ou `role="presentation"` |
| Ícones com ação | `aria-label` obrigatório |
| Ícones decorativos (ao lado de texto) | `aria-hidden="true"` |
| Gráficos/charts | Tabela de dados alternativa ou `aria-describedby` |
| Vídeos | Legendas (captions) obrigatórias |
| Áudio | Transcrição obrigatória |

#### Conteúdo adaptável

- Informação não deve depender da posição visual (ex: "o campo à direita")
- Tabelas de dados devem ter headers (`<th>`, `scope`)
- Formulários: labels explícitos (`<label for="...">` ou `aria-labelledby`)
- Ordem do DOM deve refletir a ordem visual de leitura

### 2. Operable (Operável)

#### Navegação por teclado

| Requisito | Detalhes |
|-----------|---------|
| Todos os interativos acessíveis via teclado | Tab, Shift+Tab, Enter, Space, Escape, Arrow keys |
| Indicador de foco visível | Anel de foco usando token `focusRing` do design system |
| Sem keyboard traps | Escape deve fechar modais/drawers/popovers |
| Skip-to-content link | Primeiro focusable da página, visível ao receber foco |
| Atalhos de teclado customizados | Documentados e desativáveis |

#### Padrões de interação por componente (WAI-ARIA APG)

| Componente | Teclas obrigatórias |
|------------|-------------------|
| Button | Enter, Space (ativar) |
| Checkbox | Space (toggle) |
| Radio group | Arrow Up/Down (navegar), Space (selecionar) |
| Tabs | Arrow Left/Right (navegar), Enter/Space (ativar) |
| Dialog/Modal | Tab/Shift+Tab (ciclar foco), Escape (fechar), foco inicial no primeiro interativo |
| Select/Dropdown | Arrow Up/Down (navegar), Enter (selecionar), Escape (fechar), type-ahead |
| Menu | Arrow Up/Down (navegar), Enter (ativar), Escape (fechar) |
| Accordion | Enter/Space (expandir/colapsar) |
| Table (sortable) | Enter (sort column) |

#### Foco

- Focus trap em modais, dialogs e drawers (foco não escapa para o background)
- Ao fechar modal: restaurar foco no elemento que abriu
- `tabindex="-1"` somente para foco programático (nunca positivo)
- `tabindex="0"` apenas em elementos custom que precisam ser focusáveis e não são nativamente
- Ordem de foco deve seguir a ordem visual de leitura

#### Movimento e animação

- Respeitar `prefers-reduced-motion`:
  ```css
  @media (prefers-reduced-motion: reduce) {
    *, *::before, *::after {
      animation-duration: 0.01ms !important;
      transition-duration: 0.01ms !important;
    }
  }
  ```
- Nenhuma animação que pisca mais de 3 vezes por segundo
- Carrosséis: auto-play somente com botão de pausa acessível

### 3. Understandable (Compreensível)

#### Formulários

| Requisito | Implementação |
|-----------|--------------|
| Label visível para cada campo | `<label>` associado ou `aria-labelledby` |
| Instrução/hint | `aria-describedby` apontando para texto de ajuda |
| Erro inline | Mensagem ao lado do campo com `aria-describedby` |
| Resumo de erros | Lista de erros no topo do formulário com links para campos |
| Estado de erro no campo | `aria-invalid="true"` + borda visual (não só cor) |
| Campos obrigatórios | `aria-required="true"` + indicador visual (`*`) |

#### Navegação consistente

- Navegação principal no mesmo lugar em todas as páginas
- Mesma terminologia para mesmas ações
- Mudanças de contexto não acontecem automaticamente ao focar ou preencher campo

#### Prevenção de erros

- Ações destrutivas (deletar, cancelar) requerem confirmação
- Formulários com dados sensíveis: permitir revisar antes de enviar
- Disponibilizar "desfazer" quando possível

### 4. Robust (Robusto)

#### HTML semântico

| Em vez de | Usar |
|-----------|------|
| `<div onclick>` | `<button>` |
| `<div class="nav">` | `<nav>` |
| `<div class="header">` | `<header>` |
| `<div class="main">` | `<main>` |
| `<div class="footer">` | `<footer>` |
| `<span class="link">` | `<a href>` |
| `<div class="list">` + `<div class="item">` | `<ul>` + `<li>` (ou `<ol>`) |
| `<div class="table">` | `<table>` com `<thead>`, `<tbody>`, `<th>` |

#### ARIA — regras de uso

1. **Não usar ARIA se HTML semântico resolve** (primeira regra do ARIA)
2. **Não mudar semântica nativa**: `<h2 role="tab">` é inválido
3. **ARIA roles, states e properties devem estar corretos**: verificar contra WAI-ARIA spec
4. **Elementos interativos devem ter nomes acessíveis**: `aria-label` ou conteúdo de texto
5. **Live regions para conteúdo dinâmico**: `aria-live="polite"` para updates, `"assertive"` para erros

#### Landmarks

Toda página deve ter:
- `<main>` — conteúdo principal (exatamente 1)
- `<nav>` — navegação principal (com `aria-label` se > 1)
- `<header>` — cabeçalho
- `<footer>` — rodapé (quando aplicável)
- `role="search"` — barra de busca (quando presente)

#### Teste com leitores de tela

| Plataforma | Leitor de tela | Browser |
|------------|---------------|---------|
| macOS / iOS | VoiceOver | Safari |
| Windows | NVDA | Firefox ou Chrome |
| Android | TalkBack | Chrome mobile |

- Ao menos 1 teste manual com leitor de tela por release major
- Foco em fluxos críticos (login, formulários, navegação principal)

---

## Requisitos de teste automatizado

### Ferramentas obrigatórias

| Ferramenta | Propósito | Enforcement |
|------------|-----------|-------------|
| **axe-core** | Scan automatizado de violações WCAG | CI — bloqueante (0 violations A + AA) |
| **pa11y** | Scan de página completa + CI integration | CI — complementar |
| **ESLint jsx-a11y** (React) | Lint de acessibilidade em JSX | CI — bloqueante |
| **Angular ESLint a11y rules** | Lint de acessibilidade em templates | CI — bloqueante |
| **Storybook a11y addon** | Verificação em stories | Desenvolvimento |

### Testes manuais obrigatórios (por release)

- [ ] Navegação completa por teclado (Tab, Shift+Tab, Enter, Escape)
- [ ] Verificação de foco visível em todos os interativos
- [ ] Verificação de focus trap em modais e drawers
- [ ] Tab order segue a ordem visual de leitura
- [ ] Teste com leitor de tela (VoiceOver ou NVDA) nos fluxos principais
- [ ] Verificação de contraste em toda a paleta (tool: Colour Contrast Analyser)
- [ ] Teste de zoom a 200% — layout não quebra, texto legível
- [ ] Teste com `prefers-reduced-motion: reduce` — animações desativadas

---

## Checklist por componente

Ao criar ou revisar um componente do design system, verificar:

- [ ] Elemento HTML semanticamente correto (button, a, nav, etc.)
- [ ] Nome acessível presente (`aria-label`, texto visível, `alt`)
- [ ] Estados comunicados via ARIA (`aria-expanded`, `aria-selected`, `aria-checked`, `aria-disabled`)
- [ ] Keyboard interaction implementada conforme WAI-ARIA APG
- [ ] Focus management correto (trap em modais, restore ao fechar)
- [ ] Contraste de cores ≥ 4.5:1 (texto) ou ≥ 3:1 (UI)
- [ ] Não depende apenas de cor para comunicar informação
- [ ] `prefers-reduced-motion` respeitado
- [ ] Testado com axe-core (0 violations)
- [ ] Documentado no Storybook com story de acessibilidade

---

## Classificação de violações

| Severidade | Exemplos | SLA de correção |
|------------|----------|-----------------|
| **Crítica** | Sem keyboard access, sem alt em imagem informativa, focus trap sem escape | 24 horas |
| **Alta** | Contraste insuficiente em texto principal, sem aria-label em botão | 72 horas |
| **Média** | Ordem de foco inconsistente, heading hierarchy quebrada | 1 sprint |
| **Baixa** | Decorative image com alt text, redundant ARIA | Próximo sprint |

---

## Flutter-específico

- Usar `Semantics` widget para fornecer informações de acessibilidade
- `ExcludeSemantics` para elementos decorativos
- `MergeSemantics` para agrupar elementos relacionados
- Testar com Accessibility Scanner (Android) e Accessibility Inspector (iOS/macOS)
- Touch targets: mínimo 48×48dp (Material Design recommendation)
- Suporte a fontes grandes (Dynamic Type no iOS, font scale no Android)

---

## Referências

- [WCAG 2.1 (W3C)](https://www.w3.org/TR/WCAG21/)
- [WAI-ARIA Authoring Practices (APG)](https://www.w3.org/WAI/ARIA/apg/)
- `.github/instructions/design-system-standards.md` — tokens de foco, contraste, cores
- `.github/instructions/frontend-standards.md` — quality gates
- `.github/instructions/accessibility.instructions.md` — guia de implementação
