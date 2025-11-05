#!/bin/bash
set -e

# 환경 변수에서 값 읽기 (기본값 제공)
CACHE_DIR="${ZEROFS_CACHE_DIR:-/var/cache/zerofs}"
CACHE_SIZE="${ZEROFS_CACHE_SIZE_GB:-10.0}"

# 필수 환경 변수 체크
if [ -z "$AWS_ACCESS_KEY_ID" ] || [ -z "$AWS_SECRET_ACCESS_KEY" ]; then
    echo "Error: AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY must be set"
    exit 1
fi

if [ -z "$ZEROFS_STORAGE_URL" ]; then
    echo "Error: ZEROFS_STORAGE_URL must be set (e.g., s3://your-bucket)"
    exit 1
fi

if [ -z "$AWS_ENDPOINT" ]; then
    echo "Error: AWS_ENDPOINT must be set (e.g., https://your-endpoint.r2.cloudflarestorage.com)"
    exit 1
fi

if [ -z "$ZEROFS_ENCRYPTION_PASSWORD" ]; then
    echo "Error: ZEROFS_ENCRYPTION_PASSWORD must be set"
    exit 1
fi

if [ -z "$AWS_REGION" ]; then
    echo "Error: AWS_REGION must be set (e.g., auto, us-east-1, etc.)"
    exit 1
fi

ENCRYPTION_PASSWORD="$ZEROFS_ENCRYPTION_PASSWORD"
STORAGE_URL="$ZEROFS_STORAGE_URL"

# 9P 서버 설정
NINEP_ADDRESS="${ZEROFS_NINEP_ADDRESS:-127.0.0.1:5564}"
NINEP_UNIX_SOCKET="${ZEROFS_NINEP_UNIX_SOCKET:-/tmp/zerofs.9p.sock}"

# 설정 파일 생성
cat > /etc/zerofs/zerofs.toml << EOF
[cache]
dir = "$CACHE_DIR"
disk_size_gb = $CACHE_SIZE

[storage]
url = "$STORAGE_URL"
$([ -n "$ENCRYPTION_PASSWORD" ] && echo "encryption_password = \"$ENCRYPTION_PASSWORD\"")

[aws]
access_key_id = "$AWS_ACCESS_KEY_ID"
secret_access_key = "$AWS_SECRET_ACCESS_KEY"
$([ -n "$AWS_ENDPOINT" ] && echo "endpoint = \"$AWS_ENDPOINT\"")
region = "$AWS_REGION"

[servers.ninep]
addresses = ["$NINEP_ADDRESS"]
unix_socket = "$NINEP_UNIX_SOCKET"
EOF

echo "Configuration file generated at /etc/zerofs/zerofs.toml"

# ZeroFS 실행
exec /usr/local/bin/zerofs run --config /etc/zerofs/zerofs.toml
