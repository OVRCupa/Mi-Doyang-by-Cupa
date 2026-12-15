# Servidor central de Mi Doyang by Cupa para la nube (Postgres).
# Construir desde la carpeta backend/:  docker build -t mi-doyang-api .
FROM node:24-slim

WORKDIR /app
ENV NODE_ENV=production \
    MI_DOYANG_HOST=0.0.0.0 \
    MI_DOYANG_DB_ENGINE=postgres \
    MI_DOYANG_SEED_DEMO=false

COPY package.json package-lock.json ./
RUN npm ci --omit=dev

COPY src ./src
COPY sql ./sql

USER node
EXPOSE 8097
# Al arrancar aplica las migraciones que falten y luego atiende.
CMD ["node", "src/server.ts"]
