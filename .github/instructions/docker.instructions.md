# Docker Instructions

Use estas instruções quando a mudança tocar Dockerfiles, imagens ou configuração de containers.

## Objetivo

Padronizar decisões e respostas do agente para construção e configuração de imagens Docker.

## Diretrizes

### Multi-stage build obrigatório
- Stage de build separado do stage de runtime
- Stage de build: inclui compilador, ferramentas, dependências de dev
- Stage de runtime: apenas runtime mínimo, binário/artefato e dependências de produção
- Resultado: imagens menores, mais seguras, sem ferramentas de build

### Exemplo de Dockerfile multi-stage (Java)
```dockerfile
# Build stage
FROM eclipse-temurin:21-jdk-alpine AS build
WORKDIR /app
COPY pom.xml .
COPY src ./src
RUN ./mvnw package -DskipTests

# Runtime stage
FROM eclipse-temurin:21-jre-alpine
WORKDIR /app
COPY --from=build /app/target/*.jar app.jar
USER 1001
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
```

### Segurança
- Executar como non-root: `USER 1001` (nunca rodar como root)
- Imagens base oficiais e versionadas — nunca `latest`
- Imagens Alpine ou distroless para reduzir superfície de ataque
- Sem ferramentas de debug em produção (curl, wget, shell quando possível)
- Scan de vulnerabilidades da imagem no CI (Trivy, Snyk Container, Fortify)

### Layer caching
- Copiar arquivos de dependência antes do código fonte (melhor cache)
- `COPY pom.xml .` + `RUN mvn dependency:resolve` antes de `COPY src`
- `COPY package.json package-lock.json ./` + `RUN npm ci` antes de `COPY src`
- Ordenar instruções da menos mutável para a mais mutável

### Configuração
- Variáveis de ambiente para configuração — não bake config na imagem
- Não copiar `.env`, secrets ou credenciais para a imagem
- `.dockerignore` configurado para excluir: `.git`, `node_modules`, `target/`, `.env`, `*.md`
- EXPOSE declarar porta(s) usadas pela aplicação

### Health check
- `HEALTHCHECK` no Dockerfile ou via probe do orquestrador (OpenShift/K8s)
- Não duplicar health check no Dockerfile e no deployment — preferir o do orquestrador

### Boas práticas
- Uma responsabilidade por container (não rodar múltiplos processos)
- Log para stdout/stderr — nunca para arquivo dentro do container
- Graceful shutdown: tratar SIGTERM no entrypoint
- Pinned versions em `apt-get install` ou `apk add`
- Limpar cache após install: `apt-get clean && rm -rf /var/lib/apt/lists/*`

### Tags de imagem
- Tag com versão semântica alinhada com a release: `servico:1.2.3`
- Tag `latest` apenas para conveniência em dev — nunca em produção
- Tag com hash do commit para rastreabilidade: `servico:1.2.3-abc1234`

## Standards aplicáveis
- `.github/instructions/secure-coding.md` — segurança de containers
- `.github/instructions/guardrails.md` — GR-SEC-01 (sem secrets hardcoded)
- `.github/instructions/openshift.instructions.md` — deploy em OpenShift
