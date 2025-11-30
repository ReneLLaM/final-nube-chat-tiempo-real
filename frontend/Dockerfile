FROM nginx:alpine

# Instalar stress-ng en el contenedor frontend
RUN apk add --no-cache stress-ng

COPY index.html /usr/share/nginx/html/
COPY style.css /usr/share/nginx/html/
COPY script.js /usr/share/nginx/html/

CMD ["nginx", "-g", "daemon off;"]