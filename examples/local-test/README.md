# ZeroFS Docker Compose 테스트 예제

K8s 없이 로컬 Ubuntu VM에서 ZeroFS를 테스트하는 예제입니다.

## 구조

```
┌─────────────────────────────────┐
│      Ubuntu Host VM             │
│                                 │
│  ┌────────────────────────────┐ │
│  │   Docker Container         │ │
│  │   ┌──────────────────┐     │ │
│  │   │    ZeroFS        │     │ │
│  │   │                  │     │ │
│  │   └────────┬─────────┘     │ │
│  │            │                │ │
│  │   /shared/zerofs.9p.sock   │ │
│  └────────────┼────────────────┘ │
│               │ (volume mount)   │
│  ./shared/zerofs.9p.sock        │
│               │                  │
│          (9P mount)              │
│               ↓                  │
│    /tmp/zerofs-test (mount)     │
└─────────────────────────────────┘
```

## 사전 준비

### 1. 9P 커널 모듈 설치

```bash
# 9P 모듈 로드
sudo modprobe 9p
sudo modprobe 9pnet_tcp

# 확인
lsmod | grep 9p
```

### 2. Docker 및 Docker Compose 설치

```bash
# Docker 설치 (Ubuntu)
sudo apt-get update
sudo apt-get install -y docker.io docker-compose

# 현재 사용자를 docker 그룹에 추가
sudo usermod -aG docker $USER
newgrp docker
```

## 테스트 방법

### 방법 1: 자동 테스트 스크립트 (권장)

```bash
# 1. examples 디렉토리로 이동
cd examples

# 2. 환경 변수 설정
cp .env.example .env
vi .env  # 실제 credentials 입력

# 3. docker-compose.test.yaml 수정
vi docker-compose.test.yaml  # 환경 변수 확인/수정

# 4. 테스트 실행
./test-mount.sh
```

스크립트가 자동으로:
- ✓ 9P 모듈 확인
- ✓ Docker Compose로 ZeroFS 시작
- ✓ Unix socket 생성 대기
- ✓ 9P 마운트
- ✓ 읽기/쓰기 테스트

### 방법 2: 수동 테스트

#### Step 1: Docker Compose 시작

```bash
cd examples

# docker-compose.test.yaml 편집 (credentials 설정)
vi docker-compose.test.yaml

# ZeroFS 컨테이너 시작
docker compose -f docker-compose.test.yaml up -d

# 로그 확인
docker compose -f docker-compose.test.yaml logs -f
```

#### Step 2: Unix Socket 확인

```bash
# socket 파일 생성 대기 (최대 30초)
ls -lh ./shared/zerofs.9p.sock

# 컨테이너 내부 확인
docker exec zerofs-test ls -lh /shared/zerofs.9p.sock
```

#### Step 3: 9P 마운트

```bash
# 마운트 포인트 생성
mkdir -p /tmp/zerofs-test

# Unix socket으로 마운트
sudo mount -t 9p -o trans=unix,version=9p2000.L \
  $(pwd)/shared/zerofs.9p.sock \
  /tmp/zerofs-test

# 또는 TCP로 마운트
sudo mount -t 9p -o trans=tcp,port=5564,version=9p2000.L \
  127.0.0.1 \
  /tmp/zerofs-test
```

#### Step 4: 테스트

```bash
# 마운트 확인
mount | grep 9p

# 디렉토리 내용 확인
ls -lah /tmp/zerofs-test

# 파일 생성 테스트
echo "Hello ZeroFS!" | sudo tee /tmp/zerofs-test/test.txt

# 파일 읽기 테스트
sudo cat /tmp/zerofs-test/test.txt
```

## 정리

```bash
# 방법 1: 자동 정리
./test-cleanup.sh

# 방법 2: 수동 정리
sudo umount /tmp/zerofs-test
docker compose -f docker-compose.test.yaml down -v
rm -rf ./shared
```

## 트러블슈팅

### 에러: `unknown filesystem type '9p'`

**원인**: 9P 커널 모듈이 로드되지 않음

**해결**:
```bash
sudo modprobe 9p
sudo modprobe 9pnet_tcp
lsmod | grep 9p
```

### 에러: `No such file or directory` (socket)

**원인**: ZeroFS가 아직 시작되지 않았거나 socket 생성 실패

**해결**:
```bash
# 로그 확인
docker compose -f docker-compose.test.yaml logs zerofs

# 컨테이너 재시작
docker compose -f docker-compose.test.yaml restart
```

### 에러: `Connection refused`

**원인**:
1. ZeroFS가 실행되지 않음
2. 잘못된 포트/주소

**해결**:
```bash
# ZeroFS 프로세스 확인
docker exec zerofs-test ps aux | grep zerofs

# TCP 포트 확인
docker exec zerofs-test netstat -tlnp | grep 5564

# Unix socket 권한 확인
ls -lh ./shared/zerofs.9p.sock
```

### 에러: `Permission denied` (마운트 시)

**원인**: socket 파일 권한 문제

**해결**:
```bash
# socket 권한 확인
ls -lh ./shared/zerofs.9p.sock

# 필요시 권한 수정
sudo chmod 666 ./shared/zerofs.9p.sock
```

## 환경 변수

docker-compose.test.yaml에서 설정:

| 환경 변수 | 필수 | 설명 |
|----------|------|------|
| `AWS_ACCESS_KEY_ID` | ✓ | AWS Access Key |
| `AWS_SECRET_ACCESS_KEY` | ✓ | AWS Secret Key |
| `AWS_ENDPOINT` | ✓ | S3 엔드포인트 |
| `AWS_REGION` | ✓ | AWS Region |
| `ZEROFS_STORAGE_URL` | ✓ | S3 버킷 URL |
| `ZEROFS_ENCRYPTION_PASSWORD` | ✓ | 암호화 비밀번호 |
| `ZEROFS_CACHE_SIZE_GB` |   | 캐시 크기 (기본: 10.0) |

## TCP vs Unix Socket

### Unix Socket (권장)
- 더 빠름
- 보안성 높음
- 컨테이너-호스트 간 파일 공유 필요

```bash
sudo mount -t 9p -o trans=unix,version=9p2000.L \
  $(pwd)/shared/zerofs.9p.sock /tmp/zerofs-test
```

### TCP
- 네트워크를 통한 접근 가능
- 디버깅 쉬움
- 포트 노출 필요

```bash
sudo mount -t 9p -o trans=tcp,port=5564,version=9p2000.L \
  127.0.0.1 /tmp/zerofs-test
```

## K8s 배포 전 체크리스트

이 테스트가 성공하면:
- ✓ Docker 이미지가 정상 작동
- ✓ 환경 변수 설정이 올바름
- ✓ AWS credentials가 유효함
- ✓ 9P 마운트가 작동함

이제 K8s에 배포할 준비가 되었습니다!
→ [../../README.md](../../README.md) 참고
