---
name: frontend-security-review
description: Revisar código frontend quanto a XSS, CSP, auth tokens e vulnerabilidades de dependências.
category: security
appliesTo: [React, Angular, Flutter]
version: 1.0.0
---

# Objetivo

Identificar e prevenir vulnerabilidades de segurança em código frontend, cobrindo XSS, Content Security Policy, gerenciamento de tokens de autenticação, exposição de dados sensíveis e dependências vulneráveis.

# Quando usar

- Ao revisar PR com código frontend
- Ao auditar segurança de aplicação web
- Ao integrar com APIs de autenticação
- Ao adicionar dependências de terceiros

# Instruções

1. **XSS (Cross-Site Scripting)** — verificar vetores:
   - React: buscar `dangerouslySetInnerHTML` — deve ter sanitização (DOMPurify)
   - Angular: buscar `[innerHTML]`, `bypassSecurityTrustHtml` — deve ser justificado
   - Flutter (WebView): buscar `javascriptMode: JavascriptMode.unrestricted`
   - Nunca concatenar input de usuário em HTML sem sanitização

2. **Content Security Policy (CSP)** — verificar headers:
   - `script-src 'self'` (nunca `'unsafe-inline'` ou `'unsafe-eval'`)
   - `style-src 'self' 'unsafe-inline'` (inline styles são necessários para muitos frameworks)
   - `img-src 'self' data:` (ajustar conforme CDNs usadas)
   - CSP headers configurados no servidor/OpenShift, não no frontend

3. **Tokens de autenticação** — verificar armazenamento:
   - **Preferido**: httpOnly cookies (não acessíveis via JS)
   - **Aceitável**: sessionStorage (limpo ao fechar aba)
   - **Proibido**: localStorage para tokens de autenticação (persistente, acessível por XSS)
   - Nunca logar tokens em console ou enviar para analytics

4. **Dados sensíveis no cliente** — verificar:
   - Sem PII/PCI em console.log, localStorage, sessionStorage
   - Sem secrets em código-fonte (API keys, tokens)
   - Sem dados sensíveis em URLs (query params)
   - Campos de senha com `autocomplete="current-password"` (não `off`)

5. **Dependências** — verificar vulnerabilidades:
   - `npm audit` / `yarn audit` no CI (0 high/critical)
   - Lockfile (`package-lock.json` / `yarn.lock` / `pubspec.lock`) versionado
   - Sem dependências de fontes não confiáveis
   - Sem scripts de postinstall suspeitos

6. **Third-party scripts** — verificar:
   - Carregados via `integrity` attribute (SRI - Subresource Integrity)
   - Servidos de CDNs confiáveis
   - Sem scripts inline de analytics/tracking sem CSP nonce

7. **Forms** — verificar:
   - CSRF token quando aplicável (forms tradicionais)
   - `autocomplete` adequado em campos sensíveis
   - Validação server-side obrigatória (front-end validation é UX, não segurança)

# Checklist de verificação

- [ ] Sem `dangerouslySetInnerHTML` / `[innerHTML]` sem sanitização
- [ ] Sem `bypassSecurityTrust*` sem justificativa documentada
- [ ] CSP headers configurados (sem `unsafe-eval`)
- [ ] Tokens de auth em httpOnly cookies ou sessionStorage (nunca localStorage)
- [ ] Sem console.log com dados sensíveis
- [ ] Sem secrets em código-fonte
- [ ] Sem PII/PCI em URLs
- [ ] `npm audit` / `yarn audit`: 0 high/critical
- [ ] Lockfile versionado
- [ ] Third-party scripts com SRI quando aplicável
- [ ] Validação server-side para todos os inputs

# Exemplos

## Bom: sanitização de HTML dinâmico

```tsx
// React — com sanitização
import DOMPurify from 'dompurify';

function RichContent({ html }: { html: string }) {
  return <div dangerouslySetInnerHTML={{ __html: DOMPurify.sanitize(html) }} />;
}
```

## Ruim: HTML não sanitizado, token em localStorage

```tsx
// XSS vulnerability
function RichContent({ html }: { html: string }) {
  return <div dangerouslySetInnerHTML={{ __html: html }} />;
}

// Token storage insecure
localStorage.setItem('auth_token', response.token);

// Logging sensitive data
console.log('User data:', { cpf: user.cpf, cardNumber: user.card });
```

# Escalation

- Vulnerabilidade XSS confirmada: severidade crítica, corrigir em 24h
- Dependência com CVE critical: atualizar imediatamente ou remover
- Token em localStorage em produção: correção imediata, rotacionar tokens existentes
- `bypassSecurityTrust*` em Angular: requer aprovação de Security Lead

# Referências

- `.github/instructions/secure-coding.md` — OWASP Top 10, criptografia, SLAs
- `.github/instructions/guardrails.md` — GR-SEC (secrets, Fortify, dados sensíveis)
- `.github/instructions/fortify.instructions.md` — remediação SAST/SCA
