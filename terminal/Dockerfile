# Build stage: compile node-pty native addon
FROM node:20-bookworm-slim AS build
WORKDIR /app

# node-pty needs python/make/g++ to build its native bindings
RUN apt-get update && apt-get install -y --no-install-recommends \
    python3 make g++ \
  && rm -rf /var/lib/apt/lists/*

# Supports build context = repo root (Render) OR terminal/ (local).
COPY . /tmp/ctx/
RUN set -eux; \
    mkdir -p /tmp/src; \
    if [ -f /tmp/ctx/terminal/package.json ]; then cp -a /tmp/ctx/terminal/. /tmp/src/; cp -a /tmp/ctx/install.sh /tmp/src/install.sh 2>/dev/null || true; cp -a /tmp/ctx/docker-entrypoint.sh /tmp/src/docker-entrypoint.sh 2>/dev/null || true;     elif [ -f /tmp/ctx/package.json ]; then cp -a /tmp/ctx/. /tmp/src/;     else echo "package.json not found in build context" >&2; ls -la /tmp/ctx; exit 1; fi;     cd /tmp/src;     if [ -f package-lock.json ]; then npm ci --omit=dev; else npm install --omit=dev --no-audit --no-fund; fi;     mkdir -p /app; cp -a node_modules /app/node_modules;     # stash sources for next stage
    mkdir -p /tmp/appsrc && cp -a /tmp/src/. /tmp/appsrc/

# Runtime stage
FROM node:20-bookworm-slim
WORKDIR /app
ENV NODE_ENV=production

# Runtime tools + X11/VNC/noVNC stack + OpenCode/llmfit deps
RUN apt-get update && apt-get install -y --no-install-recommends \
    bash ca-certificates curl git python3 procps tini \
    xvfb x11vnc fluxbox xterm novnc websockify \
    xauth x11-utils \
    fonts-dejavu-core dbus-x11 \
  && rm -rf /var/lib/apt/lists/*

# Install OpenCode (primary binary)
RUN curl -fsSL https://opencode.ai/install | bash || true
ENV PATH="/root/.opencode/bin:/root/.local/bin:/usr/local/bin:${PATH}"

# Install llmfit (hardware-aware local model selector) - optional, best-effort
RUN curl -fsSL https://raw.githubusercontent.com/AlexsJones/llmfit/main/install.sh | sh -s -- --local || true

COPY --from=build /app/node_modules ./node_modules
COPY --from=build /tmp/appsrc/ ./
# Ensure scripts exist and are executable (install.sh/docker-entrypoint.sh are optional)
RUN chmod +x /app/start.sh 2>/dev/null || true;     chmod +x /app/install.sh 2>/dev/null || true;     chmod +x /app/docker-entrypoint.sh 2>/dev/null || true

# Writable config/data location (Render disk can be mounted at /data)
ENV XDG_CONFIG_HOME=/data/config
RUN mkdir -p /data/config/opencode /data

# Run as non-root user (Xvfb uses a private display; /tmp is writable)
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
ENV PATH="/home/appuser/.opencode/bin:/home/appuser/.local/bin:/usr/local/bin:${PATH}"

EXPOSE 3000
ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["/bin/bash", "/app/start.sh"]
