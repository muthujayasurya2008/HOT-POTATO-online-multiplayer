FROM node:22-alpine

WORKDIR /app

COPY package.json package-lock.json* ./
RUN npm ci --omit=dev

COPY schema.sql ./
COPY schema.postgres.sql ./
COPY src ./src

ENV NODE_ENV=production
ENV HOST=0.0.0.0
ENV PORT=8787
ENV DB_PATH=/data/hot_potato.sqlite

VOLUME ["/data"]
EXPOSE 8787

CMD ["node", "src/server.js"]
