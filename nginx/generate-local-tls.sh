#!/bin/sh
set -eu

# старый сертификат истёк, поэтому при запуске выпускаем новый для localhost
umask 077
openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 365 \
    -subj '/CN=localhost' -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' \
    -keyout /etc/nginx/localhost.key -out /etc/nginx/localhost.crt
