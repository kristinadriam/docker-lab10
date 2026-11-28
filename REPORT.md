# Практическая работа 10

## Исходное состояние

Все три образа были собраны. При первом запуске заработало только приложение `app1` на порту 8080. В логах `app2` указана ошибка запуска отсутствующего файла `app1.py`, а в логах nginx — ошибка разрешения имени сервера в строке `app2:81`. При запуске Compose также получено предупреждение об устаревшем поле `version`.

## Что исправлено

- В `app2/Dockerfile` исправлена команда запуска второго приложения — `python3 app2.py`. Для обоих приложений выбран порт 8080 и отключен отладчик Flask. Доступ к привилегированному порту 80 для пользователя `www` в app2 больше не требуется.
- Для шаблонов указан общий каталог `/storage` через `template_folder='/storage'`. Раньше использовался стандартный каталог `templates`. В app2 добавлена передача имени приложения в шаблон. В `storage/index.html` исправлен открывающий тег `<h1>`.
- В `docker-compose.yml` удалено поле `version`. Для доступа по `https://localhost` проброс портов `445:445` заменен на `127.0.0.1:443:443`. Для обоих приложений добавлена проверка `/hello`. Запуск nginx разрешен после успешного ответа от каждого приложения.
- В `nginx/nginx.conf` указаны адреса `app1:8080` и `app2:8080`. В `proxy_pass` исправлено имя группы на `loadbalancer`, а для запросов к `/` настроено проксирование на маршрут `/hello`. Директива `least_conn` удалена для распределения запросов по кругу.
- Срок действия старого сертификата закончился в 2023 году. В нем отсутствовало имя `localhost`, а в образе nginx — сам сертификат. В образ добавлены OpenSSL и скрипт `generate-local-tls.sh`. При запуске создаются ключ и самоподписанный сертификат для `localhost` и `127.0.0.1` сроком на год. В nginx указаны пути к сертификату и ключу, разрешены TLS 1.2 и 1.3.

## Выполненные команды и результаты

```sh
$ docker compose version
Docker Compose version v2.31.0-desktop.2

$ openssl x509 -in nginx/www.example.com.crt -noout -subject -dates -ext subjectAltName
No extensions in certificate
subject=C=DE
notBefore=Aug 15 13:53:03 2022 GMT
notAfter=Aug 15 13:53:03 2023 GMT
```

### Запуск и проверка nginx

```sh
$ docker compose -p docker-lab10-check up --build --wait --wait-timeout 60
 ...
 Container docker-lab10-check-app1-1  Healthy
 Container docker-lab10-check-app2-1  Healthy
 Container docker-lab10-check-nginx-1  Starting
 Container docker-lab10-check-nginx-1  Started
```

Для проверки через `curl --cacert` сертификат скопирован из контейнера во временный файл. Путь к файлу можно задать командой `cert=$(mktemp)`. При первом запуске на все шесть запросов к `/` получен один и тот же ответ — `Hello World from app1!`.

```sh
$ for n in 1 2 3 4 5 6; do
    curl --noproxy '*' -fsS --cacert "$cert" --resolve localhost:443:127.0.0.1 https://localhost/ | rg '<h1>'
  done
<h1>Hello World from app1!</h1>
<h1>Hello World from app1!</h1>
<h1>Hello World from app1!</h1>
<h1>Hello World from app1!</h1>
<h1>Hello World from app1!</h1>
<h1>Hello World from app1!</h1>
```

Для рабочих процессов nginx добавлена общая зона `zone loadbalancer 64k`, чтобы порядок выбора серверов был общим. Затем образ nginx пересобран.

```sh
$ docker compose -p docker-lab10-check up -d --build --wait --wait-timeout 60 nginx

$ docker compose -p docker-lab10-check ps
NAME                         IMAGE                      COMMAND                  SERVICE   CREATED          STATUS                    PORTS
docker-lab10-check-app1-1    docker-lab10-check-app1    "python3 app1.py"        app1      23 seconds ago   Up 12 seconds (healthy)
docker-lab10-check-app2-1    docker-lab10-check-app2    "python3 app2.py"        app2      23 seconds ago   Up 12 seconds (healthy)
docker-lab10-check-nginx-1   docker-lab10-check-nginx   "/docker-entrypoint.…"   nginx     13 seconds ago   Up 10 seconds             80/tcp, 127.0.0.1:443->443/tcp

$ docker compose -p docker-lab10-check exec -T nginx nginx -t
nginx: the configuration file /etc/nginx/nginx.conf syntax is ok
nginx: configuration file /etc/nginx/nginx.conf test is successful
```

### Ответы сайта после пересборки

После пересборки новый сертификат скопирован в файл `$cert`. При повторной проверке отправлены те же шесть запросов к `/`. Ответы получены по очереди от app1 и app2.

```sh
$ docker compose -p docker-lab10-check exec -T nginx cat /etc/nginx/localhost.crt > "$cert"
$ openssl x509 -in "$cert" -noout -subject -dates -ext subjectAltName
subject=CN=localhost
notBefore=Nov 28 17:17:34 2026 GMT
notAfter=Nov 28 17:17:34 2027 GMT
X509v3 Subject Alternative Name:
    DNS:localhost, IP Address:127.0.0.1

$ for n in 1 2 3 4 5 6; do
    curl --noproxy '*' -fsS --cacert "$cert" --resolve localhost:443:127.0.0.1 https://localhost/ | rg '<h1>'
  done
<h1>Hello World from app1!</h1>
<h1>Hello World from app2!</h1>
<h1>Hello World from app1!</h1>
<h1>Hello World from app2!</h1>
<h1>Hello World from app1!</h1>
<h1>Hello World from app2!</h1>

$ curl --noproxy '*' -fsS --tlsv1.2 --tls-max 1.2 --cacert "$cert" --resolve localhost:443:127.0.0.1 -o /dev/null -w 'TLS 1.2, /hello: HTTP %{http_code}\n' https://localhost/hello
TLS 1.2, /hello: HTTP 200
```

### Версии TLS

При попытке подключения по TLS 1.3 получена ошибка системного curl. В этой сборке клиента запрошенный режим недоступен.

```sh
$ curl --noproxy '*' -fsS --tlsv1.3 --tls-max 1.3 --cacert "$cert" --resolve localhost:443:127.0.0.1 -o /dev/null -w 'TLS 1.3, /hello: HTTP %{http_code}\n' https://localhost/hello
curl: (4) A requested feature, protocol or option was not found built-in in this libcurl due to a build-time decision.
TLS 1.3, /hello: HTTP 000
```

Поддержка TLS 1.2 и 1.3 проверена через OpenSSL в контейнере nginx. Для обоих соединений подтверждены версия протокола и имя `localhost` в сертификате.

```sh
$ for protocol in tls1_2 tls1_3; do
    docker compose -p docker-lab10-check exec -T nginx openssl s_client \
      -connect 127.0.0.1:443 -servername localhost -verify_hostname localhost \
      -CAfile /etc/nginx/localhost.crt -verify_return_error -brief "-$protocol" </dev/null
  done
Protocol version: TLSv1.2
Verification: OK
Verified peername: localhost

Protocol version: TLSv1.3
Verification: OK
Verified peername: localhost
```

При первой проверке TLS 1.1 получена ошибка клиента OpenSSL `no protocols available`. Для повторной проверки уровень безопасности снижен только на один вызов клиента. От сервера получен ответ `alert protocol version`. Код завершения команды — 1.

```sh
$ docker compose -p docker-lab10-check exec -T nginx openssl s_client \
    -connect 127.0.0.1:443 -servername localhost -brief -tls1_1 \
    -cipher 'DEFAULT:@SECLEVEL=0' </dev/null
Connecting to 127.0.0.1
289DECA8FFFF0000:error:0A00042E:SSL routines:ssl3_read_bytes:tlsv1 alert protocol version:ssl/record/rec_layer_s3.c:918:SSL alert number 70
```
