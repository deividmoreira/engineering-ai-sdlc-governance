---
name: sbom-generator
description: Orienta a geração de SBOM (Software Bill of Materials) em formato CycloneDX para diferentes stacks, incluindo integração com CI pipeline e verificação de CVEs
version: 1.0.0
appliesTo:
  - Java
  - Node.js
  - Python
  - Multi-stack
  - Security
---

# Skill: SBOM Generator

## Quando aplicar esta skill

Use esta skill para adicionar geração de SBOM a um projeto, integrar verificação de supply chain ao pipeline CI, ou remediar a ausência de SBOM detectada pelo hook `sbom-check.sh`. Referência: `.github/instructions/supply-chain-security.md`, `.github/instructions/guardrails.md` GR-SEC-06.

---

## Instrução 1 — Identificar stack e escolher ferramenta

```
Para [nome-do-projeto]:

1. Stack principal: [Java/Maven | Java/Gradle | Node.js/npm | Python/pip | Flutter]
2. Formato preferido: [CycloneDX XML | CycloneDX JSON]
3. Integrar no CI/CD? [sim/não]
4. Publicar SBOM onde? [artifact de pipeline | Nexus | S3 | apenas localmente]
```

---

## Instrução 2 — Configurar geração de SBOM por stack

### Java / Maven

```xml
<!-- pom.xml — adicionar ao build/plugins -->
<plugin>
  <groupId>org.cyclonedx</groupId>
  <artifactId>cyclonedx-maven-plugin</artifactId>
  <version>2.8.0</version>
  <executions>
    <execution>
      <id>generate-sbom</id>
      <phase>package</phase>
      <goals>
        <!-- Para projeto single-module: -->
        <goal>makeBom</goal>
        <!-- Para projeto multi-module use makeAggregateBom em vez de makeBom -->
      </goals>
    </execution>
  </executions>
  <configuration>
    <outputName>bom</outputName>
    <outputFormat>xml</outputFormat>
    <schemaVersion>1.4</schemaVersion>
    <includeLicenseText>false</includeLicenseText>
  </configuration>
</plugin>
```

Saída: `target/bom.xml`

Verificar: `mvn cyclonedx:makeBom && ls -la target/bom.xml`

### Java / Gradle

```groovy
// build.gradle
plugins {
  id 'org.cyclonedx.bom' version '1.8.2'
}

cyclonedxBom {
  includeConfigs = ['runtimeClasspath']
  skipConfigs = ['testCompileClasspath', 'testRuntimeClasspath']
  outputFormat = 'xml'
  outputName = 'bom'
  schemaVersion = '1.4'
}
```

Saída: `build/reports/bom.xml`

Verificar: `./gradlew cyclonedxBom && ls -la build/reports/bom.xml`

### Node.js / npm

```sh
# Instalar
npm install --save-dev @cyclonedx/cyclonedx-npm

# Gerar SBOM
npx @cyclonedx/cyclonedx-npm --output-file bom.json --output-format json
```

Adicionar ao `package.json`:

```json
{
  "scripts": {
    "sbom": "cyclonedx-npm --output-file bom.json --output-format json"
  }
}
```

### Python / pip

```sh
# Instalar
pip install cyclonedx-bom

# Gerar a partir de requirements
cyclonedx-py requirements requirements.txt --output-format xml --output-file bom.xml

# Ou a partir do ambiente Python ativo
cyclonedx-py environment --output-file bom.xml
```

### Flutter / Dart

```sh
# Gerar SBOM a partir do pubspec.lock
# CycloneDX nativo ainda limitado — usar script helper:
dart pub deps --json | python3 -c "
import sys, json
deps = json.load(sys.stdin)
packages = deps.get('packages', [])
print(json.dumps({'bomFormat': 'CycloneDX', 'specVersion': '1.4', 'components': [
  {'type': 'library', 'name': p['name'], 'version': p.get('version', 'unknown')}
  for p in packages if p.get('kind') == 'direct'
]}, indent=2))
" > bom.json
```

---

## Instrução 3 — Integrar ao CI pipeline GitLab

```yaml
# .gitlab-ci.yml — adicionar job de SBOM
generate-sbom:
  stage: build                    # Executar após build, antes de security
  image: maven:3.9-eclipse-temurin-17  # Ajustar por stack
  script:
    - mvn cyclonedx:makeAggregateBom -DskipTests
  artifacts:
    name: "sbom-$CI_COMMIT_SHORT_SHA"
    paths:
      - target/bom.xml
    expire_in: 1 year             # Retenção mínima por auditoria
    when: always
  rules:
    - when: always

sbom-check:
  stage: security
  image: alpine:3.19
  needs: ["generate-sbom"]
  script:
    - apk add --no-cache bash
    - bash ci-hooks/sbom-check.sh
  dependencies:
    - generate-sbom
```

---

## Instrução 4 — Verificar qualidade do SBOM

```sh
# Verificar componentes detectados
python3 -c "
import json
with open('bom.json') as f:
  bom = json.load(f)
components = bom.get('components', [])
print(f'Total de componentes: {len(components)}')
for c in components[:5]:
  print(f'  - {c.get(\"name\",\"?\")} @ {c.get(\"version\",\"?\")}')
print('  ... (primeiros 5 de', len(components), ')')
"

# Verificar SBOM XML
grep -c '<component ' target/bom.xml
```

**SBOM de qualidade deve conter**:
- [ ] Dependências diretas da aplicação
- [ ] Dependências transitivas (deep scan)
- [ ] Versões e coordenadas (group:artifact:version)
- [ ] Licenças de cada componente (quando disponível)
- [ ] Hashes (quando disponível)

---

## Instrução 5 — Publicar e versionar SBOM

### Como artifact de pipeline (mínimo obrigatório)

```yaml
artifacts:
  paths:
    - target/bom.xml
  expire_in: 1 year
```

### Publicar no Nexus junto com o artefato

```sh
# Publicar SBOM no Nexus após build
curl -u "$NEXUS_USER:$NEXUS_PASSWORD" \
  --upload-file target/bom.xml \
  "https://nexus.corporativo.com/repository/sbom-store/${CI_PROJECT_NAME}/${CI_COMMIT_TAG}/bom.xml"
```

---

## Anti-padrões a evitar

| Anti-padrão | Problema | Solução |
|-------------|---------|---------|
| SBOM apenas com dependências diretas | Dependências transitivas são vetores de ataque | Usar `makeAggregateBom` ou equivalente |
| SBOM gerado manualmente e commitado | Desatualiza rapidamente | Gerar automaticamente no CI |
| SBOM sem retenção de artefato | Perde rastreabilidade de audit | Configurar `expire_in: 1 year` |
| SBOM sem licenças | Incompleto para compliance | Usar `--include-license-text` ou equivalente |
| SBOM gerado mas não analisado | SBOM decorativo | Integrar análise de CVE após geração |

---

## Checklist SBOM completo

```
[ ] Ferramenta CycloneDX instalada e configurada
[ ] SBOM gerado automaticamente no pipeline CI (não manual)
[ ] Inclui dependências transitivas (deep scan)
[ ] Armazenado como artifact com retenção 1 ano
[ ] sbom-check.sh passando no CI
[ ] CVE report complementar configurado (Fortify SCA)
[ ] Licenças incluídas no SBOM (ou verificadas separadamente)
[ ] dependency-license-check.sh passando
```

---

## Referências

- `.github/instructions/supply-chain-security.md` — política completa
- `.github/instructions/guardrails.md` — GR-SEC-05, GR-SEC-06, GR-SEC-07
- `ci-hooks/sbom-check.sh` — enforcement automático
- `ci-hooks/dependency-license-check.sh` — verificação de licenças
- CycloneDX Maven Plugin: <https://cyclonedx.github.io/cyclonedx-maven-plugin>
- CycloneDX npm: <https://github.com/CycloneDX/cyclonedx-node-npm>
