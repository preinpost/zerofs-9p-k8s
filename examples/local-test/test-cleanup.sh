#!/bin/bash
set -e

echo "ZeroFS 테스트 환경 정리 중..."

# 마운트 해제
MOUNT_POINT="/tmp/zerofs-test"
if mountpoint -q "$MOUNT_POINT" 2>/dev/null; then
    echo "언마운트 중: $MOUNT_POINT"
    sudo umount "$MOUNT_POINT"
fi

# Docker Compose 중지 및 삭제
echo "Docker Compose 정리 중..."
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
docker compose -f "$SCRIPT_DIR/docker-compose.test.yaml" down -v

# shared 디렉토리 정리
if [ -d "./shared" ]; then
    echo "shared 디렉토리 정리 중..."
    rm -rf ./shared
fi

echo "정리 완료!"
