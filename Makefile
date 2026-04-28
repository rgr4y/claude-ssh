NAME = ghcr.io/rgr4y/claude-ssh
VERSION = latest

export BUILDX_NO_DEFAULT_ATTESTATIONS=1

.PHONY: build build-amd64 build-arm64 build-manifest build-split up down restart logs clean

build:
	docker buildx build --platform linux/amd64,linux/arm64 -t $(NAME):$(VERSION) --push .

build-amd64:
	docker buildx build --platform linux/amd64 -t $(NAME):$(VERSION)-amd64 --push .

build-arm64:
	docker buildx build --platform linux/arm64 -t $(NAME):$(VERSION)-arm64 --push .

build-split:
	$(MAKE) build-amd64 & $(MAKE) build-arm64 & wait
	$(MAKE) build-manifest

build-manifest:
	docker buildx imagetools create \
		-t "$(NAME):$(VERSION)" \
		"$(NAME):$(VERSION)-amd64" "$(NAME):$(VERSION)-arm64"

up:
	docker compose build
	docker compose up --remove-orphans --quiet-pull -d

down:
	docker compose down

restart:
	docker compose down
	$(MAKE) up

logs:
	docker compose logs -f

clean:
	@docker images --format "{{.Repository}}:{{.Tag}}" | grep "^$(NAME):" | xargs -r docker rmi -f 2>/dev/null || true
