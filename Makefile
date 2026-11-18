# Makefile — onefiserv-ai-flow (1flow-sdlc)
#
# Atalhos de dia a dia para build/instalacao local do CLI, sem repetir os
# comandos manuais documentados em app/docs/Install-doc.md.

APP_DIR := app
BUILD_DIR := build
PACKAGE_NAME := onefiserv-ai-flow
NEXUS_REGISTRY := https://nexus-ci.onefiserv.net/repository/npm-br-gpd-acqu-prd-private-releases/

.PHONY: help build-local install-dev install-nexus clean-local patch

# Permite "make install-nexus 2.0.14" (versao especifica) ou apenas "make install-nexus"
# (usa "latest"). O argumento extra vira uma palavra solta em $(MAKECMDGOALS); para o
# make nao reclamar de "No rule to make target '2.0.14'" ela e declarada como um
# target fantasma no-op.
ifeq (install-nexus,$(firstword $(MAKECMDGOALS)))
  NEXUS_VERSION_ARGS := $(wordlist 2,$(words $(MAKECMDGOALS)),$(MAKECMDGOALS))
  $(eval $(NEXUS_VERSION_ARGS):;@:)
endif
NEXUS_VERSION := $(if $(NEXUS_VERSION_ARGS),$(firstword $(NEXUS_VERSION_ARGS)),latest)

help:
	@echo "Comandos disponiveis:"
	@echo "  make install-dev          - build local (npm pack, versao sempre com sufixo -dev) e instala globalmente, sem depender do Nexus"
	@echo "  make install-nexus [ver]  - instala do Nexus (registry de releases); sem argumento usa 'latest', ex.: make install-nexus 2.0.14"
	@echo "  make build-local          - apenas gera o tarball local (npm pack) em $(BUILD_DIR)/ (na raiz, ja no .gitignore), sem instalar"
	@echo "  make clean-local          - remove os tarballs gerados localmente em $(BUILD_DIR)/"
	@echo "  make patch                - bump de versao patch (npm version patch em app/) — cria commit+tag git"

# Gera o tarball local com a versao sempre marcada com sufixo "-dev" (ex.: 2.0.15-dev),
# para nunca colidir/confundir com a versao real publicada no Nexus. O tarball e
# escrito em build/ na raiz do projeto (ja listado no .gitignore), nunca dentro
# de app/. O package.json do repo nunca fica alterado: e feito backup antes e
# restaurado via trap (inclusive se o build falhar no meio do caminho).
build-local:
	@mkdir -p $(BUILD_DIR)
	@cd $(APP_DIR) && npm install
	@original_version=$$(node -p "require('./$(APP_DIR)/package.json').version"); \
	case "$$original_version" in \
		*-dev) dev_version="$$original_version" ;; \
		*) dev_version="$$original_version-dev" ;; \
	esac; \
	cp $(APP_DIR)/package.json $(APP_DIR)/package.json.bak; \
	trap 'mv -f $(APP_DIR)/package.json.bak $(APP_DIR)/package.json 2>/dev/null' EXIT; \
	node -e "const fs=require('fs'); const path='$(APP_DIR)/package.json'; const p=require('./'+path); p.version='$$dev_version'; fs.writeFileSync(path, JSON.stringify(p, null, 2) + '\n');"; \
	echo "Build local com versao dev: $$dev_version (base: $$original_version)"; \
	pack_dest="$$(cd $(BUILD_DIR) && pwd)"; \
	(cd $(APP_DIR) && npm pack --pack-destination "$$pack_dest")

# Instala o tarball local mais recente com sufixo -dev. Usa caminho ABSOLUTO no
# "npm install -g": um caminho relativo com uma unica barra (ex.: app/pacote.tgz)
# e interpretado pelo npm como atalho de GitHub (owner/repo) e ele tenta
# "git ls-remote ssh://git@github.com/..." antes de falhar — nada e enviado ao
# GitHub (a tentativa de conexao falha), mas o caminho absoluto evita esse
# comportamento inteiramente, garantindo uso 100% local.
install-dev: build-local
	@tarball=$$(ls -t $(BUILD_DIR)/$(PACKAGE_NAME)-*-dev.tgz 2>/dev/null | head -n1); \
	if [ -z "$$tarball" ]; then \
		echo "Nenhum tarball -dev encontrado em $(BUILD_DIR)/ apos o build."; \
		exit 1; \
	fi; \
	abs_tarball="$$(cd "$$(dirname "$$tarball")" && pwd)/$$(basename "$$tarball")"; \
	echo "Instalando build local (dev): $$abs_tarball"; \
	npm install -g "$$abs_tarball"

install-nexus:
	@echo "Instalando $(PACKAGE_NAME)@$(NEXUS_VERSION) a partir do Nexus"
	npm install -g $(PACKAGE_NAME)@$(NEXUS_VERSION) --registry=$(NEXUS_REGISTRY)

clean-local:
	rm -f $(BUILD_DIR)/$(PACKAGE_NAME)-*.tgz

# Sobe a versao patch de app/package.json (ex.: 2.0.15 -> 2.0.16). Por padrao o
# "npm version" cria um commit + tag git no repo (requer working tree limpo em
# app/); rode "git push --follow-tags" manualmente depois se quiser publicar.
patch:
	cd $(APP_DIR) && npm version patch
