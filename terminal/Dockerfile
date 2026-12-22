# Build stage: compile node-pty native addon
FROM node:20-bookworm-slim AS build
WORKDIR /app

# node-pty needs python/make/g++ to build its native bindings
RUN apt-get update && apt-get install -y --no-install-recommends \
    python3 make g++ \
  && rm -rf /var/lib/apt/lists/*

COPY package*.json ./
RUN if [ -f package-lock.json ]; then npm ci --omit=dev; else npm install --omit=dev --no-audit --no-fund; fi

# Runtime stage
FROM node:20-bookworm-slim
WORKDIR /app
ENV NODE_ENV=production

# Runtime tools useful inside the web terminal
RUN apt-get update && apt-get install -y --no-install-recommends \
    bash ca-certificates curl git procps tini \
  && rm -rf /var/lib/apt/lists/*

COPY --from=build /app/node_modules ./node_modules
COPY package*.json ./
COPY server.js ./
COPY public ./public

# Run as non-root user
RUN useradd -m -s /bin/bash appuser && chown -R appuser:appuser /app
USER appuser
ENV HOME=/home/appuser
ENV SHELL=/bin/bash

EXPOSE 3000
ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["node", "server.js"]
