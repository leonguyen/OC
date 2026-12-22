# Build stage: TypeScript server + node-pty native addon
FROM node:20-bookworm-slim AS build
WORKDIR /app

# node-pty needs python/make/g++ to build its native bindings
RUN apt-get update && apt-get install -y --no-install-recommends \
    python3 make g++ \
  && rm -rf /var/lib/apt/lists/*

COPY package.json package-lock.json tsconfig.json ./
COPY server ./server
RUN npm install --no-audit --no-fund && npm run build

# Runtime stage: X11/VNC desktop + xterm.js/noVNC web server + OpenCode/llmfit
FROM node:20-bookworm-slim
WORKDIR /app
ENV NODE_ENV=production

RUN apt-get update && apt-get install -y --no-install-recommends \
    bash ca-certificates curl git python3 procps tini \
    xvfb x11vnc fluxbox xterm novnc websockify \
    xauth x11-utils fonts-dejavu-core \
  && rm -rf /var/lib/apt/lists/*

# Install OpenCode + llmfit (available inside the web terminal)
# Install ttyd (web terminal over WebSocket, proxied at /ttyd/ by the Node server)
# https://github.com/tsl0922/ttyd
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

RUN curl -fsSL https://opencode.ai/v2/install | bash || true
ENV PATH="/root/.opencode/bin:/root/.local/bin:/usr/local/bin:${PATH}"
RUN curl -fsSL https://raw.githubusercontent.com/AlexsJones/llmfit/main/install.sh | sh -s -- --local || true

COPY --from=build /app/dist ./dist
COPY --from=build /app/node_modules ./node_modules
COPY package.json ./
COPY public ./public
# start.sh lives in terminal/ (Render build context is repo root)
COPY terminal/start.sh ./start.sh
COPY install.sh ./install.sh
COPY docker-entrypoint.sh ./docker-entrypoint.sh

# Writable config/data location (Render disk can be mounted at /data)
ENV XDG_CONFIG_HOME=/data/config
RUN mkdir -p /data/config/opencode /data

RUN chmod +x /app/start.sh /app/install.sh /app/docker-entrypoint.sh 2>/dev/null || true

# Non-root user (Xvfb uses a private display; /tmp is writable)
RUN useradd -m -s /bin/bash appuser \
  && mkdir -p /home/appuser/.local/bin /home/appuser/.opencode/bin \
  && cp -a /root/.opencode /home/appuser/.opencode 2>/dev/null || true \
  && cp -a /root/.local/bin/llmfit /home/appuser/.local/bin/llmfit 2>/dev/null || true \
  && chown -R appuser:appuser /app /data /home/appuser
USER appuser
ENV HOME=/home/appuser
ENV SHELL=/bin/bash
ENV DISPLAY=:0
ENV ENABLE_NOVNC=1
ENV ENABLE_TTYD=1
ENV NOVNC_DIR=/usr/share/novnc
ENV VNC_HOST=127.0.0.1
ENV VNC_PORT=5900
ENV TTYD_HOST=127.0.0.1
ENV TTYD_PORT=7681
ENV TTYD_BASE_PATH=/ttyd
ENV PATH="/home/appuser/.opencode/bin:/home/appuser/.local/bin:/usr/local/bin:${PATH}"

EXPOSE 3000
ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["/bin/bash", "/app/start.sh"]
