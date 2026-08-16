FROM node:20-alpine
WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund

COPY . .
ENV NEXT_TELEMETRY_DISABLED=1
RUN npx next build

ENV NODE_ENV=production
EXPOSE 3000
# migrate (waits for DB) -> seed (idempotent; skips if data exists or SEED_DEMO=false) -> serve
CMD ["sh", "-c", "npx tsx scripts/migrate.ts && npx tsx src/db/seed.ts && npx next start -p 3000"]
