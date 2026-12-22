# OpenCode + llmfit fallback (deployable on Render.com)
FROM node:20-bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    bash curl ca-certificates git python3 procps tini \
  && rm -rf /var/lib/apt/lists/*

# Install OpenCode (primary binary)
RUN curl -fsSL https://opencode.ai/v2/install | bash
ENV PATH="/root/.opencode/bin:/root/.local/bin:/usr/local/bin:${PATH}"

# Install llmfit (hardware-aware local model selector)
RUN curl -fsSL https://raw.githubusercontent.com/AlexsJones/llmfit/main/install.sh | sh -s -- --local || true

WORKDIR /app
COPY install.sh /app/install.sh
COPY docker-entrypoint.sh /app/docker-entrypoint.sh
RUN chmod +x /app/install.sh /app/docker-entrypoint.sh

# Writable config/data location (Render disk can be mounted at /data)
ENV XDG_CONFIG_HOME=/data/config
RUN mkdir -p /data/config/opencode

EXPOSE 4096

ENTRYPOINT ["/usr/bin/tini","--","/app/docker-entrypoint.sh"]
# Default: serve web/API (Render provides $PORT)
CMD ["serve"]
