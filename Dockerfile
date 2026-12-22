# ttyd web terminal (replaces legacy OpenCode image)
# https://github.com/tsl0922/ttyd
FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    bash ca-certificates curl tini \
  && rm -rf /var/lib/apt/lists/*

ARG TTYD_VERSION=1.7.7
RUN set -eux; \
    arch="$(dpkg --print-architecture)"; \
    case "$arch" in \
      amd64) ttyd_arch=x86_64 ;; \
      arm64) ttyd_arch=aarch64 ;; \
      *) ttyd_arch="" ;; \
    esac; \
    if [ -n "$ttyd_arch" ]; then \
      curl -fsSL "https://github.com/tsl0922/ttyd/releases/download/${TTYD_VERSION}/ttyd.${ttyd_arch}" -o /usr/local/bin/ttyd; \
    else \
      apt-get update && apt-get install -y --no-install-recommends ttyd && rm -rf /var/lib/apt/lists/*; \
      ttyd --version; \
      exit 0; \
    fi; \
    chmod +x /usr/local/bin/ttyd; \
    ttyd --version

COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

# Non-root user
RUN useradd -m -s /bin/bash appuser
USER appuser
ENV HOME=/home/appuser
ENV SHELL=/bin/bash

EXPOSE 7681
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/docker-entrypoint.sh"]
