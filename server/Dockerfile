# The Duou server. `docker compose up -d --build` in server/ runs it with Postgres and the sandbox.
FROM node:22-slim
# The server runs commands in the sandbox with `docker exec` through the host's Docker socket.
COPY --from=docker:cli /usr/local/bin/docker /usr/local/bin/docker
# Claude Code, for "My Claude" in Settings. Log in once: docker compose exec server claude auth login
RUN npm install -g @anthropic-ai/claude-code && npm cache clean --force
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force
COPY schema.sql ./
COPY src ./src
COPY bin ./bin
ENV HOST=0.0.0.0 CLAUDE_CONFIG_DIR=/claude
CMD ["node", "src/server.ts"]
