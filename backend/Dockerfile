FROM node:18-alpine

WORKDIR /app

RUN apk add --no-cache openssl

COPY package*.json ./
COPY prisma ./prisma

RUN npm install
RUN npx prisma generate

COPY . .

RUN npm run build && chmod +x /app/docker-entrypoint.sh

EXPOSE 5001

CMD ["/app/docker-entrypoint.sh"]

