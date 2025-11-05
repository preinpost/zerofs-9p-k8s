FROM ubuntu:22.04

# Docker가 자동으로 제공하는 플랫폼 정보
ARG TARGETARCH

RUN apt-get update && apt-get install -y \
    curl \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN curl -LO https://github.com/Barre/ZeroFS/releases/latest/download/zerofs-pgo-multiplatform.tar.gz \
    && tar -xzf zerofs-pgo-multiplatform.tar.gz \
    && mv zerofs-linux-${TARGETARCH}-pgo /usr/local/bin/zerofs \
    && chmod +x /usr/local/bin/zerofs \
    && rm zerofs-pgo-multiplatform.tar.gz

RUN mkdir -p /etc/zerofs /var/cache/zerofs

# Entrypoint 스크립트 복사
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

# Entrypoint 스크립트가 환경 변수로부터 설정 파일 생성
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]