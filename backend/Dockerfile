FROM node:22-bookworm-slim AS build
WORKDIR /app

# argon2 ships prebuilt binaries for common platforms, but keep a toolchain so a
# source build still works on hosts without them.
RUN apt-get update \
    && apt-get install -y --no-install-recommends python3 make g++ \
    && rm -rf /var/lib/apt/lists/*

COPY package.json package-lock.json ./
RUN npm ci

COPY tsconfig.json tsconfig.build.json ./
COPY src ./src
RUN npm run build \
    && npm prune --omit=dev

FROM node:22-bookworm-slim AS runtime
ENV NODE_ENV=production
WORKDIR /app

RUN groupadd --system forma \
    && useradd --system --gid forma --home-dir /app forma

COPY --from=build /app/package.json ./package.json
COPY --from=build /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist

# Avatar uploads live on a mounted volume in production; create the directory so
# the process starts even before a disk is attached.
RUN mkdir -p /var/data/uploads \
    && chown -R forma:forma /app /var/data
USER forma

EXPOSE 8080
CMD ["node", "dist/index.js"]
