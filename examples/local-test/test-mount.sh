#!/bin/bash
set -e

echo "========================================="
echo "ZeroFS Docker Compose 테스트 스크립트"
echo "========================================="
echo ""

# 색상 정의
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# 1. 9P 모듈 확인
echo "[1/6] 9P 커널 모듈 확인 중..."
if ! lsmod | grep -q 9p; then
    echo -e "${YELLOW}9P 모듈이 로드되지 않았습니다. 로드를 시도합니다...${NC}"
    sudo modprobe 9p 2>/dev/null || {
        echo -e "${RED}Error: 9P 모듈을 로드할 수 없습니다.${NC}"
        echo "해결: sudo modprobe 9p 9pnet_tcp"
        exit 1
    }
    sudo modprobe 9pnet_tcp 2>/dev/null
fi
echo -e "${GREEN}✓ 9P 모듈이 로드되어 있습니다.${NC}"
lsmod | grep 9p
echo ""

# 2. Docker Compose 시작
echo "[2/6] Docker Compose 시작 중..."
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
docker compose -f "$SCRIPT_DIR/docker-compose.test.yaml" up -d
echo -e "${GREEN}✓ ZeroFS 컨테이너 시작됨${NC}"
echo ""

# 3. Unix socket 대기
echo "[3/6] Unix socket 생성 대기 중..."
SOCKET_PATH="./shared/zerofs.9p.sock"
MAX_WAIT=30
WAITED=0

while [ ! -S "$SOCKET_PATH" ] && [ $WAITED -lt $MAX_WAIT ]; do
    sleep 1
    WAITED=$((WAITED + 1))
    echo -n "."
done
echo ""

if [ ! -S "$SOCKET_PATH" ]; then
    echo -e "${RED}Error: Unix socket이 생성되지 않았습니다.${NC}"
    echo "로그 확인:"
    docker compose -f "$SCRIPT_DIR/docker-compose.test.yaml" logs
    exit 1
fi
echo -e "${GREEN}✓ Unix socket 생성됨: $SOCKET_PATH${NC}"
ls -lh "$SOCKET_PATH"
echo ""

# 4. 마운트 포인트 생성
echo "[4/6] 마운트 포인트 생성..."
MOUNT_POINT="/tmp/zerofs-test"
mkdir -p "$MOUNT_POINT"
echo -e "${GREEN}✓ 마운트 포인트: $MOUNT_POINT${NC}"
echo ""

# 5. 9P 마운트 (Unix socket)
echo "[5/6] 9P 파일시스템 마운트 중..."
if mountpoint -q "$MOUNT_POINT"; then
    echo -e "${YELLOW}이미 마운트되어 있습니다. 언마운트 후 재마운트합니다...${NC}"
    sudo umount "$MOUNT_POINT"
fi

SOCKET_ABS_PATH="$(cd "$(dirname "$SOCKET_PATH")" && pwd)/$(basename "$SOCKET_PATH")"
echo "Socket 절대 경로: $SOCKET_ABS_PATH"

sudo mount -t 9p -o trans=unix,version=9p2000.L "$SOCKET_ABS_PATH" "$MOUNT_POINT" || {
    echo -e "${RED}Error: 마운트 실패${NC}"
    echo ""
    echo "대안: TCP로 마운트 시도"
    echo "sudo mount -t 9p -o trans=tcp,port=5564,version=9p2000.L 127.0.0.1 $MOUNT_POINT"
    exit 1
}
echo -e "${GREEN}✓ 마운트 성공!${NC}"
echo ""

# 6. 테스트
echo "[6/6] 파일시스템 테스트..."
echo ""
echo "=== 마운트 정보 ==="
mount | grep 9p
echo ""

echo "=== 디렉토리 내용 ==="
ls -lah "$MOUNT_POINT" || echo "디렉토리가 비어있거나 접근 불가"
echo ""

echo "=== 쓰기 테스트 ==="
TEST_FILE="$MOUNT_POINT/test-$(date +%s).txt"
echo "Hello from ZeroFS!" | sudo tee "$TEST_FILE" > /dev/null
if [ -f "$TEST_FILE" ]; then
    echo -e "${GREEN}✓ 파일 생성 성공: $TEST_FILE${NC}"
    echo "내용:"
    sudo cat "$TEST_FILE"
else
    echo -e "${RED}✗ 파일 생성 실패${NC}"
fi
echo ""

echo "========================================="
echo -e "${GREEN}테스트 완료!${NC}"
echo "========================================="
echo ""
echo "마운트 포인트: $MOUNT_POINT"
echo ""
echo "유용한 명령어:"
echo "  # 로그 확인"
echo "  docker compose -f $SCRIPT_DIR/docker-compose.test.yaml logs -f"
echo ""
echo "  # 언마운트"
echo "  sudo umount $MOUNT_POINT"
echo ""
echo "  # 정리"
echo "  cd $SCRIPT_DIR && ./test-cleanup.sh"
echo ""
