# PCI Data Handling Instructions

Use estas instruções quando a mudança tocar dados de cartão, dados PCI ou escopo de compliance PCI-DSS.

## Objetivo

Padronizar decisões e respostas do agente para tratamento de dados regulados PCI-DSS v4.0.

## Diretrizes

### Minimização de escopo
- Reduzir ao máximo o perímetro de sistemas que tocam dados de cartão (PAN, CVV, data de validade)
- Tokenizar dados de cartão na entrada — trabalhar com tokens internamente
- Nunca armazenar CVV após autorização (proibido pelo PCI-DSS)
- Usar serviço de tokenização corporativo — não implementar tokenização própria

### Mascaramento
- PAN (número do cartão): exibir apenas últimos 4 dígitos (`**** **** **** 1234`)
- CVV: nunca exibir, logar ou armazenar após uso
- Data de validade: exibir apenas mês/ano quando necessário
- Nome do titular: tratar como PII — mascarar em logs

### Logging e monitoramento
- **Nunca logar**: PAN completo, CVV, PIN, dados de trilha magnética
- **Permitido logar**: PAN truncado (últimos 4 dígitos), token, ID da transação
- Logs de acesso a dados de cartão: retenção mínima de 12 meses
- Auditoria: logar quem acessou, quando, o quê e de onde
- Stack traces em produção nunca devem conter dados de cartão

### Criptografia
- Dados de cartão em trânsito: TLS 1.2+ obrigatório
- Dados de cartão em repouso: AES-256 com gerenciamento de chaves (KMS)
- Chaves de criptografia rotacionadas conforme política (mínimo anual)
- Nunca armazenar chave de criptografia junto com dados criptografados

### Controle de acesso
- Acesso a dados de cartão restrito ao mínimo de sistemas e pessoas
- Role-based access control (RBAC) com roles específicos para PCI
- Autenticação multi-fator para acesso a sistemas PCI
- Revisão de acessos trimestral

### API e integração
- Endpoints que recebem dados de cartão: autenticados, criptografados, auditados
- Validação de formato antes de processamento (Luhn check para PAN)
- Response nunca deve retornar PAN completo
- Header `X-Request-Id` obrigatório para rastreabilidade

### Segmentação de rede
- Sistemas PCI em segmento de rede isolado
- Firewall rules restritivas entre segmentos PCI e não-PCI
- Testes de segmentação periódicos (mínimo semestral)

### Testes
- Testes com dados sintéticos — nunca com PANs reais, mesmo truncados
- Usar geradores de PAN válido (Luhn) para testes
- Validar mascaramento em testes automatizados
- Testar que logs não contêm dados sensíveis

### Avaliação de segurança
- Toda mudança em código PCI requer aprovação de DevSecOps
- Scan Fortify obrigatório com 0 findings C/H/M
- Pen test anual para sistemas em escopo PCI
- Referência: `governance/security-approval.md`

## Standards aplicáveis
- `.github/instructions/secure-coding.md` — criptografia e segurança
- `.github/instructions/guardrails.md` — GR-SEC-01, GR-SEC-02, GR-SEC-03
- `.github/instructions/observability.md` — logging seguro
- `.github/instructions/quality-gates.md` — Fortify gates
- `.github/skills/pci-controls-review/SKILL.md` — review de controles PCI
