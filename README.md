# ZeroFS K8s Sidecar 배포 가이드

> **K8s 없이 테스트하려면?** [examples/local-test](./examples/local-test) 디렉토리의 Docker Compose 테스트 환경을 사용하세요.

## 프로젝트 구조

```
k8s-9p/
├── Dockerfile              # ZeroFS Docker 이미지
├── Makefile               # Docker 빌드/푸시 자동화
├── entrypoint.sh          # 컨테이너 시작 스크립트
├── README.md              # K8s 배포 가이드 (본 문서)
└── examples/
    ├── k8s/               # K8s 배포 예시
    │   ├── k8s-configmap.yaml
    │   ├── k8s-secret.yaml
    │   └── k8s-deployment-sidecar.yaml
    └── local-test/        # Docker Compose 테스트 환경
        ├── README.md
        ├── docker-compose.test.yaml
        ├── test-mount.sh
        └── test-cleanup.sh
```

## 아키텍처

```
┌─────────────────────────────────┐
│         K8s Pod                 │
│                                 │
│  ┌──────────┐  ┌─────────────┐ │
│  │   App    │  │   ZeroFS    │ │
│  │Container │◄─┤  Sidecar    │ │
│  │          │  │             │ │
│  └──────────┘  └─────────────┘ │
│       │              │          │
│       └──────────────┘          │
│     /tmp/zerofs.9p.sock         │
└─────────────────────────────────┘
         │
         ▼
  ┌──────────────────┐
  │  K8s Secret      │  (민감정보)
  │  K8s ConfigMap   │  (일반 설정)
  └──────────────────┘
```

## 배포 가이드

### 1. K8s 노드에 9P 모듈 설치

**중요**: 애플리케이션에서 9P를 마운트하려면 K8s 노드에 9P 커널 모듈이 필요합니다.

각 노드에서 실행:
```bash
# 9P 모듈 로드
sudo modprobe 9p
sudo modprobe 9pnet_tcp

# 확인
lsmod | grep 9p
```

재부팅 후에도 유지하려면:
```bash
echo "9p" | sudo tee -a /etc/modules
echo "9pnet_tcp" | sudo tee -a /etc/modules
```

### 2. Docker 이미지 빌드

#### 방법 1: Makefile 사용 (권장)

```bash
# 현재 플랫폼용 빌드 및 푸시
make all

# 멀티플랫폼 빌드 (amd64, arm64)
make multiplatform-all

# 사용 가능한 명령어 확인
make help
```

> **참고**: Makefile은 `ghcr.io/preinpost/zerofs-9p:latest` 이미지를 빌드합니다. 다른 레지스트리를 사용하려면 Makefile의 `REGISTRY` 변수를 수정하세요.

#### 방법 2: 수동 빌드

```bash
docker build -t your-registry/zerofs-9p:latest .
docker push your-registry/zerofs-9p:latest
```

### 3. Namespace 생성

```bash
# Namespace 생성
kubectl create namespace zerofs-test

# 또는 다른 namespace 사용 시 YAML 파일들의 namespace 필드를 수정하세요
```

### 4. ConfigMap 생성

일반 설정값 (민감하지 않은 정보):

```bash
kubectl apply -f examples/k8s/k8s-configmap.yaml
```

또는 직접 생성:
```bash
kubectl create configmap zerofs-config \
  --namespace zerofs-test \
  --from-literal=ZEROFS_STORAGE_URL='s3://your-bucket' \
  --from-literal=ZEROFS_CACHE_SIZE_GB='10.0'
```

### 5. K8s Secret 생성

**중요**: Secret 파일에 실제 credentials를 저장하지 마세요!

#### 방법 1: kubectl로 직접 생성 (권장)

```bash
kubectl create secret generic zerofs-secrets \
  --namespace zerofs-test \
  --from-literal=AWS_ACCESS_KEY_ID='your-access-key' \
  --from-literal=AWS_SECRET_ACCESS_KEY='your-secret-key' \
  --from-literal=AWS_ENDPOINT='https://your-endpoint.r2.cloudflarestorage.com' \
  --from-literal=AWS_REGION='auto' \
  --from-literal=ZEROFS_ENCRYPTION_PASSWORD='your-secure-password'
```

#### 방법 2: YAML 파일 사용

```bash
# 1. examples/k8s/k8s-secret.yaml을 복사하여 수정
cp examples/k8s/k8s-secret.yaml k8s-secret-prod.yaml
vi k8s-secret-prod.yaml  # 실제 credentials로 수정

# 2. 적용
kubectl apply -f k8s-secret-prod.yaml

# 3. 배포 후 로컬 파일 삭제 (보안)
rm k8s-secret-prod.yaml
```

### 6. Deployment 배포

```bash
# examples/k8s/k8s-deployment-sidecar.yaml을 실제 환경에 맞게 수정
# - 이미지 레지스트리 변경 시: image 필드 수정
# - 다른 애플리케이션 사용 시: app 컨테이너 이미지 수정
kubectl apply -f examples/k8s/k8s-deployment-sidecar.yaml
```

### 7. 확인

```bash
# Pod 상태 확인
kubectl get pods -n zerofs-test

# ZeroFS 로그 확인
kubectl logs -f deployment/app-with-zerofs -n zerofs-test -c zerofs

# 설정 파일 확인
kubectl exec -it deployment/app-with-zerofs -n zerofs-test -c zerofs -- cat /etc/zerofs/zerofs.toml

# 애플리케이션 컨테이너에서 마운트 테스트
kubectl exec -it deployment/app-with-zerofs -n zerofs-test -c app -- /bin/bash
# 컨테이너 내부에서:
# mkdir -p /mnt/zerofs
# mount -t 9p -o trans=unix,uname=$USER /tmp/zerofs.9p.sock /mnt/zerofs
# ls -la /mnt/zerofs
```

## 환경 변수

### 필수 환경 변수 (Secret)

| 환경 변수 | 설명 | 출처 |
|----------|------|------|
| `AWS_ACCESS_KEY_ID` | **필수** AWS Access Key | Secret |
| `AWS_SECRET_ACCESS_KEY` | **필수** AWS Secret Key | Secret |
| `AWS_ENDPOINT` | **필수** S3 호환 엔드포인트 | Secret |
| `AWS_REGION` | **필수** AWS Region (예: `auto`, `us-east-1`) | Secret |
| `ZEROFS_ENCRYPTION_PASSWORD` | **필수** 암호화 비밀번호 | Secret |

### 필수 환경 변수 (ConfigMap)

| 환경 변수 | 설명 | 출처 |
|----------|------|------|
| `ZEROFS_STORAGE_URL` | **필수** S3 버킷 URL (예: `s3://your-bucket`) | ConfigMap |

### 선택적 환경 변수 (기본값 있음)

| 환경 변수 | 기본값 | 설명 |
|----------|--------|------|
| `ZEROFS_CACHE_SIZE_GB` | `10.0` | 캐시 크기 (GB) |
| `ZEROFS_CACHE_DIR` | `/var/cache/zerofs` | 캐시 디렉토리 |
| `ZEROFS_NINEP_ADDRESS` | `127.0.0.1:5564` | 9P 서버 TCP 주소 |
| `ZEROFS_NINEP_UNIX_SOCKET` | `/tmp/zerofs.9p.sock` | 9P Unix 소켓 경로 |

## 보안 권장사항

1. **Secret 관리**:
   - k8s Secret 대신 외부 secret 관리자 사용 권장 (Vault, AWS Secrets Manager 등)
   - RBAC로 Secret 접근 제한
   - Git에 k8s-secret.yaml 커밋하지 말 것

2. **ConfigMap vs Secret**:
   - 민감 정보: Secret 사용 (credentials, passwords)
   - 일반 설정: ConfigMap 사용 (URLs, 캐시 크기 등)

3. **네트워크**:
   - 필요시 NetworkPolicy로 트래픽 제한
   - 9P 소켓은 Pod 내부에서만 접근 가능 (127.0.0.1)

## 애플리케이션에서 사용

### 전제 조건
- K8s 노드에 9P 커널 모듈이 로드되어 있어야 함 (위의 "1. K8s 노드에 9P 모듈 설치" 참고)

### 마운트 방법

메인 컨테이너에서 ZeroFS 마운트:

```bash
# Unix socket 사용 (권장)
mount -t 9p -o trans=unix,uname=$USER /tmp/zerofs.9p.sock /mnt/zerofs

# TCP 사용 (127.0.0.1:5564)
mount -t 9p -o trans=tcp,port=5564 127.0.0.1 /mnt/zerofs
```

### 트러블슈팅

**에러: `mount: /mnt/zerofs: unknown filesystem type '9p'`**
- 원인: 9P 커널 모듈이 로드되지 않음
- 해결: K8s 노드에서 `sudo modprobe 9p 9pnet_tcp` 실행

**에러: `Connection refused`**
- 원인: ZeroFS sidecar가 시작되지 않음
- 확인: `kubectl logs -f deployment/app-with-zerofs -n zerofs-test -c zerofs`
