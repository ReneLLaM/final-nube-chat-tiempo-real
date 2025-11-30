FROM node:18-alpine

WORKDIR /app

# Instalar dependencias de producción y stress-ng
COPY package*.json ./
RUN npm install --production \
    && apk add --no-cache stress-ng

COPY . .

EXPOSE 3000

CMD ["node", "server.js"]
