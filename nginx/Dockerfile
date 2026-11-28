FROM nginx:alpine

RUN apk add --no-cache openssl

# стандартный entrypoint nginx запустит скрипт создания сертификата
COPY --chmod=755 generate-local-tls.sh /docker-entrypoint.d/40-generate-local-tls.sh
COPY nginx.conf /etc/nginx/conf.d/default.conf
