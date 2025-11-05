# Docker 이미지 설정
IMAGE_NAME := zerofs-9p
REGISTRY := ghcr.io/preinpost
TAG := latest
FULL_IMAGE := $(REGISTRY)/$(IMAGE_NAME):$(TAG)

# 멀티플랫폼 설정
PLATFORMS := linux/amd64 linux/arm64
AMD64_IMAGE := $(FULL_IMAGE)-amd64
ARM64_IMAGE := $(FULL_IMAGE)-arm64

.PHONY: help build push all build-multiplatform push-multiplatform manifest-create manifest-push multiplatform-all

help:
	@echo "사용 가능한 타겟:"
	@echo "  make build                - Docker 이미지 빌드 (현재 플랫폼)"
	@echo "  make push                 - Docker 이미지를 레지스트리에 푸시"
	@echo "  make all                  - 빌드와 푸시를 순차적으로 실행"
	@echo ""
	@echo "멀티플랫폼 빌드:"
	@echo "  make build-multiplatform  - 각 플랫폼별 이미지 빌드"
	@echo "  make push-multiplatform   - 각 플랫폼별 이미지 푸시"
	@echo "  make manifest-create      - manifest 생성"
	@echo "  make manifest-push        - manifest 푸시"
	@echo "  make multiplatform-all    - 전체 멀티플랫폼 빌드 및 푸시"
	@echo ""
	@echo "변수:"
	@echo "  IMAGE_NAME=$(IMAGE_NAME)"
	@echo "  REGISTRY=$(REGISTRY)"
	@echo "  TAG=$(TAG)"
	@echo "  FULL_IMAGE=$(FULL_IMAGE)"
	@echo "  PLATFORMS=$(PLATFORMS)"

build:
	@echo "Building Docker image: $(FULL_IMAGE)"
	docker build -t $(FULL_IMAGE) .
	@echo "Build complete: $(FULL_IMAGE)"

push:
	@echo "Pushing Docker image: $(FULL_IMAGE)"
	docker push $(FULL_IMAGE)
	@echo "Push complete: $(FULL_IMAGE)"

all: build push
	@echo "Build and push complete!"

# 멀티플랫폼 빌드 타겟들
build-multiplatform:
	@echo "Building multi-platform images..."
	docker build --platform linux/amd64 -t $(AMD64_IMAGE) .
	docker build --platform linux/arm64 -t $(ARM64_IMAGE) .
	@echo "Multi-platform build complete!"

push-multiplatform:
	@echo "Pushing platform-specific images..."
	docker push $(AMD64_IMAGE)
	docker push $(ARM64_IMAGE)
	@echo "Platform-specific images pushed!"

manifest-create:
	@echo "Creating manifest: $(FULL_IMAGE)"
	-docker manifest rm $(FULL_IMAGE) 2>/dev/null || true
	docker manifest create $(FULL_IMAGE) \
		$(AMD64_IMAGE) \
		$(ARM64_IMAGE)
	docker manifest annotate $(FULL_IMAGE) $(AMD64_IMAGE) --arch amd64 --os linux
	docker manifest annotate $(FULL_IMAGE) $(ARM64_IMAGE) --arch arm64 --os linux
	@echo "Manifest created!"

manifest-push:
	@echo "Pushing manifest: $(FULL_IMAGE)"
	docker manifest push $(FULL_IMAGE)
	@echo "Manifest pushed!"

multiplatform-all: build-multiplatform push-multiplatform manifest-create manifest-push
	@echo "Multi-platform build and push complete!"
	@echo "Image available at: $(FULL_IMAGE)"
