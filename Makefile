CRIU_VERSION ?= 4.3.1
ALPINE_VERSION ?= 3.24
PLATFORM ?= linux/amd64
REGISTRY ?= ghcr.io/lorenzofelletti
IMAGE ?= $(REGISTRY)/talos-criu-extension:$(CRIU_VERSION)

BUILD_ARGS = --build-arg CRIU_VERSION=$(CRIU_VERSION) --build-arg ALPINE_VERSION=$(ALPINE_VERSION)

.PHONY: build push

# Build for one platform and load into the local Docker image store.
build:
	docker buildx build --platform $(PLATFORM) $(BUILD_ARGS) -t $(IMAGE) --load .

# Build and push (PLATFORM may be a list, e.g. linux/amd64,linux/arm64).
push:
	docker buildx build --platform $(PLATFORM) $(BUILD_ARGS) -t $(IMAGE) --push .
