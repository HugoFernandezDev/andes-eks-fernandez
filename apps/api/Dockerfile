# Stage 1: Install production dependencies only
FROM node:20-alpine AS builder
WORKDIR /app
COPY package.json ./
RUN npm install --omit=dev

# Stage 2: Minimal runtime image running as non-root user
FROM node:20-alpine AS runtime
WORKDIR /app

# Create non-root user and group (UID 1001)
RUN addgroup -S -g 1001 appgroup && adduser -S -u 1001 -G appgroup appuser

COPY --from=builder --chown=appuser:appgroup /app/node_modules ./node_modules
COPY --chown=appuser:appgroup package.json server.js ./

ENV NODE_ENV=production
ENV PORT=3000

USER 1001:1001
EXPOSE 3000

CMD ["node", "server.js"]
