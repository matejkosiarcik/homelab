# Helper Makefile to group scripts for development

MAKEFLAGS += --warn-undefined-variables
SHELL := /bin/sh
.SHELLFLAGS := -ec
PROJECT_DIR := $(abspath $(dir $(MAKEFILE_LIST)))

# Find GNU binaries on the system
COMMAND_RM := $(shell command -v grm || command -v rm)

# Define portable datetime format
define_log_function = log_timestamp() { date_supports_milliseconds="$$(date '+%3N')"; case "$${date_supports_milliseconds}" in [0-9][0-9][0-9]) milliseconds_format='%3N' ;; *) milliseconds_format='000' ;; esac; date -u "+%Y-%m-%dT%H:%M:%S.$${milliseconds_format}Z"; }; log() { log_level="$$1"; shift; log_timestamp="$$(log_timestamp)"; printf '%s\n' "$${*}" | while IFS= read -r log_message || [ -n "$${log_message}" ]; do printf '%s [%s]: %s\n' "$${log_timestamp}" "$$log_level" "$${log_message}"; done >&2; }

# Cache each list on first use for the rest of this Make invocation
cached = $(eval $(1) := $(2))$(value $(1))

DOCKER_APPS = $(call cached,DOCKER_APPS,$(shell find 'sites' -type f -path 'sites/*/servers/*/docker-apps/*/config/config.yml' -not -path '*/.*' -not \( -path '*/app-data/*' -or -path '*/gitman-repositories/*' -or -path '*/node_modules/*' -or -path '*/venv/*' \) -exec dirname {} \; | sed 's~/config$$~~' | LC_ALL=C sort | base64 | tr -d '\n'))
DOCKER_IMAGES = $(call cached,DOCKER_IMAGES,$(shell find 'docker-images' -type f -name 'Dockerfile' -not \( -path 'docker-images/.components/*' -or -path 'docker-images/.shared/*' -or -path '*/app-data/*' -or -path '*/gitman-repositories/*' -or -path '*/node_modules/*' -or -path '*/venv/*' \) -exec dirname {} \; | LC_ALL=C sort | base64 | tr -d '\n'))
NPM_COMPONENTS_ALL = $(call cached,NPM_COMPONENTS_ALL,$(shell find '.' -type f -name 'package.json' -not \( -path '*/app-data/*' -or -path '*/gitman-repositories/*' -or -path '*/node_modules/*' -or -path '*/venv/*' \) -exec dirname {} \; | LC_ALL=C sort | base64 | tr -d '\n'))
NPM_COMPONENTS_BUILD = $(call cached,NPM_COMPONENTS_BUILD,$(shell find 'docker-images' -type f -name 'package.json' -not -path '*/app-data/*' -not -path '*/gitman-repositories/*' -not -path '*/node_modules/*' -not -path '*/venv/*' -exec dirname {} \; | LC_ALL=C sort | base64 | tr -d '\n'))
NPM_COMPONENTS_POSTINSTALL = $(call cached,NPM_COMPONENTS_POSTINSTALL,$(shell printf '%s\n' '/docs/diagrams/node_modules/puppeteer' '/docs/diagrams/node_modules/zopflipng-bin' '/icons/node_modules/zopflipng-bin' '/tests' | base64 | tr -d '\n'))
DOCKER_ARCHS = $(call cached,DOCKER_ARCHS,$(shell printf '%s\n' 'amd64' 'arm64/v8' | base64 | tr -d '\n'))
PYTHON_COMPONENTS = $(call cached,PYTHON_COMPONENTS,$(shell find '.' -type f -name 'requirements.txt' -not \( -path '*/app-data/*' -or -path '*/gitman-repositories/*' -or -path '*/node_modules/*' -or -path '*/venv/*' \) -exec dirname {} \; | LC_ALL=C sort | base64 | tr -d '\n'))

.POSIX:
.SILENT:

.DEFAULT: all
.PHONY: all
all: clean bootstrap build docker-build docker-build-multiarch
	$(define_log_function); log INFO 'All development tasks completed successfully'
	printf '\n'

.PHONY: bootstrap
bootstrap:
	# Check if there is an active virtualenv and abort
	$(define_log_function); \
	if [ -n "$${VIRTUAL_ENV+x}" ]; then \
		log ERROR 'There is an active python virtualenv. Run "deactivate" and try again.'; \
		exit 1; \
	fi

	$(define_log_function); log INFO 'Installing dependencies'

	#
	## NodeJS ##
	#

	printf '%s' "$(NPM_COMPONENTS_ALL)" | base64 -d | while IFS= read -r component; do \
		npm ci --prefix "$(PROJECT_DIR)/$${component}" --no-audit --no-fund --no-progress --no-save --loglevel=error --prefer-offline <'/dev/null' && \
	true; done

	printf '%s' "$(NPM_COMPONENTS_POSTINSTALL)" | base64 -d | while IFS= read -r component; do \
		npm run postinstall --prefix "$(PROJECT_DIR)/$${component}" --loglevel=error <'/dev/null' && \
	true; done

	#
	## Python ##
	#

	printf '%s' "$(PYTHON_COMPONENTS)" | base64 -d | while IFS= read -r component; do \
		cd "$(PROJECT_DIR)/$${component}" && \
		if [ -e './venv' ]; then true; else python3 -m venv './venv'; fi && \
		PATH="$(PROJECT_DIR)/$${component}/venv/bin:$${PATH}" \
		PIP_DISABLE_PIP_VERSION_CHECK='1' \
		PYTHONDONTWRITEBYTECODE='1' \
			python -m pip install --quiet --no-compile --require-hashes --requirement './requirements.txt' <'/dev/null' && \
	true; done

	PATH="$(PROJECT_DIR)/icons/venv/bin:$${PATH}" \
	PIP_DISABLE_PIP_VERSION_CHECK='1' \
	PYTHONDONTWRITEBYTECODE='1' \
		gitman install --root './icons' <'/dev/null'
	# --quiet --force

	$(define_log_function); log INFO 'Dependencies installed successfully'
	printf '\n'

.PHONY: build
build:
	$(define_log_function); log INFO 'Building repository components'

	$(define_log_function); \
	printf '%s' "$(NPM_COMPONENTS_BUILD)" | base64 -d | while IFS= read -r component; do \
		log INFO "Building $${component}" && \
		npm run build --prefix "$(PROJECT_DIR)/$${component}" <'/dev/null' && \
		printf '\n\n' && \
	true; done

	$(define_log_function); log INFO 'Build was successful'
	printf '\n'

.PHONY: docker-build
docker-build:
	$(define_log_function); log INFO 'Building Docker images'

	$(define_log_function); \
	printf '%s' "$(DOCKER_IMAGES)" | base64 -d | while IFS= read -r component; do \
		log INFO "Building $${component}" && \
		sh "$(PROJECT_DIR)/utils/others/build-image.sh" "$${component}" "$$(printf '%s\n' "$${component}" | tr '/' '-' | tr -d '.'):homelab" <'/dev/null' && \
		printf '\n\n' && \
	true; done

	# Disabled - It's complicated
	# printf '%s' "$(DOCKER_APPS)" | base64 -d | while IFS= read -r app; do \
	# 	printf 'Building %s\n' "$${app}" && \
	# 	docker buildx bake --file "$(PROJECT_DIR)/$${app}/compose.yml" <'/dev/null' && \
	# 	printf '\n\n' && \
	# true; done

	$(define_log_function); log INFO 'Docker images built successfully'
	printf '\n'

.PHONY: docker-build-multiarch
docker-build-multiarch:
	$(define_log_function); log INFO 'Building multi-architecture Docker images'

	$(define_log_function); \
	printf '%s' "$(DOCKER_ARCHS)" | base64 -d | while IFS= read -r arch; do \
		printf '%s' "$(DOCKER_IMAGES)" | base64 -d | while IFS= read -r component; do \
			log INFO "Building $${component} for linux/$${arch}" && \
			sh "$(PROJECT_DIR)/utils/others/build-image.sh" "$${component}" "$$(printf '%s\n' "$${component}" | tr '/' '-' | tr -d '.'):homelab-$$(printf '%s\n' "$${arch}" | tr '/' '-')" "linux/$${arch}" <'/dev/null' && \
			printf '\n\n' && \
		true; done && \
	true; done

	$(define_log_function); log INFO 'Multi-architecture Docker images built successfully'
	printf '\n'

.PHONY: dryrun
dryrun:
	$(define_log_function); log INFO 'Running Docker Compose dry runs'

	$(define_log_function); \
	printf '%s' "$(DOCKER_APPS)" | base64 -d | while IFS= read -r app; do \
		log INFO "Running Docker Compose dry run for $${app}" && \
		docker compose --project-directory "$(PROJECT_DIR)/$${app}" --dry-run up --force-recreate --always-recreate-deps --remove-orphans --build <'/dev/null' && \
		printf '\n\n' && \
	true; done

	$(define_log_function); log INFO 'Docker Compose dry runs completed successfully'
	printf '\n'

.PHONY: clean
clean:
	# Check if there is an active virtualenv and abort
	$(define_log_function); \
	if [ -n "$${VIRTUAL_ENV+x}" ]; then \
		log ERROR 'There is an active python virtualenv. Run "deactivate" and try again.'; \
		exit 1; \
	fi

	$(define_log_function); log INFO 'Cleaning repository'

	find "$(PROJECT_DIR)" -type d \( \
		-name '.bundle' -or \
		-name '.mypy_cache' -or \
		-name 'build' -or \
		-name 'dist' -or \
		-name 'gitman-repositories' -or \
		-name 'node_modules' -or \
		-name 'python-vendor' -or \
		-name 'target' -or \
		-name 'test-report' -or \
		-name 'vendor' -or \
		-name 'venv' \
	\) -prune -exec "$(COMMAND_RM)" --recursive --force {} \;

	$(define_log_function); log INFO 'Repository cleaned'
	printf '\n'
