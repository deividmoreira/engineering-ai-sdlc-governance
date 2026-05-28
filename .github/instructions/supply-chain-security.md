# Supply Chain Security

Controles obrigatórios para segurança da cadeia de suprimentos de software (SSCS — Software Supply Chain Security).

---

## Objetivo

Garantir que o software entregue em produção seja construído apenas de fontes verificáveis, com dependências rastreadas, integridade validada e proveniência documentada.

---

## Contexto e riscos

Ataques à supply chain de software (SolarWinds, Log4Shell, XZ Utils, polyfill.io) demonstraram que a segurança de um serviço depende de toda sua cadeia de dependências. Mitigações requerem controles em build, artefatos, dependências e pipelines.

| Vetor de ataque | Mitigação |
|----------------|-----------|
| Dependência comprometida | SBOM + CVE scanning (Fortify SCA) |
| Typosquatting (npm/PyPI) | Registro privado obrigatório (Nexus mirror) |
| Código gerado por IA com backdoor sutil | Code review + GR-AI-01 (revisão humana obrigatória) |
| Pipeline comprometido | CI/CD hardening + secrets management |
| Imagem base maliciosa | Registry corporativo + assinatura de imagens |
| Repositório comprometido (push forçado) | Branch protection + signing de commits |

---

## SBOM — Software Bill of Materials

### Obrigatoriedade

Todo serviço em produção deve ter um SBOM atualizado documentando todas as dependências diretas e transitivas.

### Formato

- **Java / Maven**: usar plugin `cyclonedx-maven-plugin` → gera `target/bom.xml` (CycloneDX 1.4+)
- **Node.js / npm**: usar `@cyclonedx/cyclonedx-npm` → gera `bom.json`
- **Python**: usar `cyclonedx-python` → gera `bom.xml`
- **Flutter**: usar `cyclonedx-flutter` quando disponível; alternativamente gerar de `pubspec.lock`

```xml
<!-- Maven: pom.xml — adicionar plugin -->
<plugin>
  <groupId>org.cyclonedx</groupId>
  <artifactId>cyclonedx-maven-plugin</artifactId>
  <version>2.8.0</version>
  <executions>
    <execution>
      <phase>package</phase>
      <goals><goal>makeAggregateBom</goal></goals>
    </execution>
  </executions>
</plugin>
```

```json
// package.json — script de geração SBOM
{
  "scripts": {
    "sbom": "cyclonedx-npm --output-file bom.json"
  }
}
```

### Armazenamento e acesso

- SBOM gerado pelo CI pipeline a cada build
- Publicado como artifact de pipeline (retenção mínima: 1 ano)
- Armazenado em Nexus junto com o artefato para rastreabilidade

---

## CVE Scanning — obrigatoriedade

### Pipeline obrigatório

```yaml
# GitLab CI — job de CVE scanning obrigatório
dependency-scan:
  stage: security
  script:
    - mvn org.cyclonedx:cyclonedx-maven-plugin:makeAggregateBom
    # Fortify SCA via Fiserv CI pipeline
  artifacts:
    paths:
      - target/bom.xml
```

### Política de severidade

| Severidade | Ação bloqueante | Prazo de remediação |
|------------|-----------------|---------------------|
| Critical | Sim — bloqueia deploy | 24h (hotfix imediato) |
| High | Sim — bloqueia deploy | 7 dias úteis |
| Medium | Alerta — não bloqueia | 30 dias |
| Low | Informativo | Avaliar na sprint |

Referência: `.github/instructions/guardrails.md` GR-SEC-05

---

## Gestão de dependências

### Regras de adoção de dependências

1. **Avaliar antes de adicionar**: verificar mantenabilidade, licença, popularidade, histórico de CVEs
2. **Preferir mirrors corporativos**: usar Nexus como proxy para Maven Central, npm, PyPI
3. **Fixar versões**: evitar ranges (`^1.2.3`, `~1.2`) em produção — usar versões exatas ou locks
4. **Atualizar regularmente**: dependências não atualizadas por 6+ meses devem ter plano de atualização

### Revisão periódica de dependências

| Atividade | Frequência | Responsável |
|-----------|-----------|-----|
| CVE scan automatizado | Por build | CI pipeline |
| Revisão de dependências obsoletas | Mensal | Equipe de desenvolvimento |
| Atualização de patches de segurança | Semanal | DevSecOps + desenvolvedores |
| Revisão de licenças | Trimestral | DevSecOps |

### Hook de verificação

O hook `ci-hooks/sbom-check.sh` verifica:
- Existência do SBOM antes de release
- CVEs críticos/altos pendentes
- Dependências sem versão fixada (npm `^`,`~`)
- Licenças incompatíveis com uso corporativo

---

## Licenças permitidas e proibidas

| Licença | Status | Justificativa |
|---------|--------|---------------|
| Apache 2.0 | ✅ Permitida | Compatível com distribuição proprietária |
| MIT | ✅ Permitida | Permissiva |
| BSD 2/3-Clause | ✅ Permitida | Permissiva |
| ISC | ✅ Permitida | Equivalente a MIT |
| LGPL v2+/v3 | ⚠️ Revisa com DevSecOps | Requer análise de vinculação |
| GPL v2/v3 | 🚫 Proibida (exceto tools) | Copyleft — contamina código proprietário |
| AGPL | 🚫 Proibida | Copyleft forte — requer aprovação explícita |
| Proprietária / EULA | ⚠️ Aprovação jurídica | Avaliar caso a caso |
| Unlicensed / sem licença | 🚫 Proibida | Sem garantias de uso |

Hook de verificação: `ci-hooks/dependency-license-check.sh`

---

## Registros privados e mirrors

### Configuração obrigatória

Toda dependência deve vir de um registro controlado:

```xml
<!-- Maven settings.xml — mirror corporativo obrigatório -->
<mirrors>
  <mirror>
    <id>nexus-central</id>
    <mirrorOf>central</mirrorOf>
    <url>${env.NEXUS_MAVEN_CENTRAL}/repository/maven-central/</url>
  </mirror>
</mirrors>
```

```
# .npmrc — registry corporativo obrigatório
registry=https://nexus.corporativo.com/repository/npm-proxy/
```

```
# pip.conf — Python PyPI corporativo
[global]
index-url = https://nexus.corporativo.com/repository/pypi-proxy/simple/
```

### Proibições

- Instalar pacotes diretamente de GitHub sem review de código-fonte
- Usar pacotes de registros não homologados
- Usar versão `latest` sem pin em produção

---

## Integridade de artefatos

### Assinatura de commits

Habilitado como best practice recomendada:

```sh
# Configurar assinatura GPG
git config --global commit.gpgsign true
git config --global user.signingkey <GPG_KEY_ID>
```

### Verificação de checksums

Verificar checksums SHA256 de artefatos baixados em scripts de CI:

```sh
# Exemplo em CI script
EXPECTED_SHA="abc123..."
ACTUAL_SHA=$(sha256sum artifact.jar | awk '{print $1}')
if [ "$ACTUAL_SHA" != "$EXPECTED_SHA" ]; then
  echo "ERRO: checksum de artefato inválido"
  exit 1
fi
```

---

## Guardrails relacionados

- **GR-SEC-05**: Dependências verificadas contra CVEs (enforcement: Fortify SCA)
- **GR-SEC-06** _(v0.5.0)_: SBOM obrigatório antes de release (enforcement: `sbom-check.sh`)
- **GR-SEC-07** _(v0.5.0)_: Licenças verificadas (enforcement: `dependency-license-check.sh`)

---

## Referências

- NIST SSDF (Secure Software Development Framework) — NIST SP 800-218
- CISA Software Supply Chain Security Guidance
- SLSA (Supply-chain Levels for Software Artifacts): <https://slsa.dev>
- CycloneDX Specification: <https://cyclonedx.org/specification>
- `.github/instructions/guardrails.md` — GR-SEC-05, GR-SEC-06, GR-SEC-07
- `governance/exception-process.md` — processo de exceção para licenças
