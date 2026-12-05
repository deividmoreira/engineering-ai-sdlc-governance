---
name: docker-best-practices
description: Aplicar boas práticas de construção e segurança de imagens Docker.
category: build
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Garantir que imagens Docker sigam práticas de segurança, eficiência e operabilidade corporativas.

# Quando usar

- Ao criar ou revisar Dockerfiles
- Ao configurar build de imagens no pipeline
- Ao avaliar segurança de imagens
- Ao otimizar tamanho ou tempo de build

# Instruções

1. Verifique multi-stage build (stage de build separado do runtime)
2. Confirme imagem base oficial e versionada (nunca `latest`)
3. Valide execução como non-root (`USER 1001`)
4. Verifique `.dockerignore` com exclusões adequadas
5. Confirme layer caching otimizado (dependências antes do código fonte)
6. Valide que não há secrets na imagem (env vars, arquivos, build args)
7. Verifique log para stdout/stderr
8. Confirme EXPOSE com porta da aplicação
9. Valide scan de vulnerabilidades da imagem no CI
10. Verifique tag com versão semântica

# Checklist de verificação

- [ ] Multi-stage build implementado
- [ ] Imagem base com tag específica (não `latest`)
- [ ] Execução como non-root (`USER 1001`)
- [ ] `.dockerignore` configurado (.git, node_modules, target/, .env)
- [ ] Layer caching otimizado
- [ ] Sem secrets na imagem
- [ ] Log para stdout/stderr
- [ ] EXPOSE declarado
- [ ] Cleanup de cache após install
- [ ] Tag semântica na imagem (1.2.3)

# Exemplos

## Bom: multi-stage com non-root
```dockerfile
FROM node:20-alpine AS build
WORKDIR /app
COPY package*.json ./
RUN npm ci --only=production
COPY src ./src
RUN npm run build

FROM node:20-alpine
WORKDIR /app
COPY --from=build /app/dist ./dist
COPY --from=build /app/node_modules ./node_modules
USER 1001
EXPOSE 8080
CMD ["node", "dist/main.js"]
```

## Ruim: single-stage com root
```dockerfile
FROM node:20
WORKDIR /app
COPY . .
RUN npm install
# Rodando como root, com devDependencies, sem .dockerignore
CMD ["npm", "start"]
```

# Escalation

- Rodando como root: [BLOCKING]
- Imagem com `latest`: [BLOCKING]
- Secret na imagem: [BLOCKING] — violar GR-SEC-01
- Sem multi-stage: [SUGGESTION]

# Referências

- `.github/instructions/docker.instructions.md`
- `.github/instructions/guardrails.md` — GR-SEC-01
- `.github/instructions/openshift.instructions.md`
