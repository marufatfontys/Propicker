# Build from repo root:
#   docker build -f server/Dockerfile -t picker-cloud-server .
FROM node:24-slim

WORKDIR /app

COPY server/package.json server/package-lock.json* ./
RUN npm ci --omit=dev 2>/dev/null || npm install --omit=dev

COPY server/src ./src
COPY server/public ./public

ENV NODE_ENV=production
ENV PORT=8000
ENV HOST=0.0.0.0
ENV DB_PATH=/app/data/picker.db
ENV WEB_DIR=/app/public
ENV HEARTBEAT_TIMEOUT_MS=8000

RUN mkdir -p /app/data
VOLUME ["/app/data"]

EXPOSE 8000

CMD ["node", "src/index.js"]
