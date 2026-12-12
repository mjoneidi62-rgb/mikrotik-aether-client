FROM alpine:3.23

ARG TARGETARCH
ARG TARGETVARIANT
ARG AETHER_VERSION=2.5.0

RUN apk add --no-cache ca-certificates curl tar iproute2

RUN set -eux; \
    case "${TARGETARCH}/${TARGETVARIANT}" in \
        arm64/*) ARCH="aarch64" ;; \
        amd64/*) ARCH="x86_64" ;; \
        arm/v7) ARCH="armv7" ;; \
        *) echo "Unsupported architecture"; exit 1 ;; \
    esac; \
    FILE="aether-linux-${ARCH}-musl.tar.gz"; \
    URL="https://github.com/CluvexStudio/Aether/releases/download/v${AETHER_VERSION}"; \
    mkdir -p /tmp/aether /opt/aether /data; \
    cd /tmp/aether; \
    curl -fSL "${URL}/${FILE}" -o "${FILE}"; \
    curl -fSL "${URL}/${FILE}.sha256" -o "${FILE}.sha256"; \
    sha256sum -c "${FILE}.sha256"; \
    tar -xzf "${FILE}" -C /opt/aether; \
    BIN="$(find /opt/aether -type f -name aether | head -n 1)"; \
    test -n "${BIN}"; \
    chmod +x "${BIN}"; \
    ln -s "${BIN}" /usr/local/bin/aether; \
    rm -rf /tmp/aether

ENV AETHER_SOCKS=0.0.0.0:1819
ENV AETHER_CONFIG=/data/aether.toml

WORKDIR /data

VOLUME ["/data"]

EXPOSE 1819/tcp
EXPOSE 1819/udp

ENTRYPOINT ["/usr/local/bin/aether"]
