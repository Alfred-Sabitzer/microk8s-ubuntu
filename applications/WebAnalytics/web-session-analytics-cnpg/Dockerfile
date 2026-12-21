FROM alpine:3.23
ENV TZ=Europe/Vienna
RUN apk add --no-cache nginx php84 php84-fpm php84-session php84-pdo_pgsql php84-pecl-redis php84-openssl php84-mbstring php84-phar php84-curl php84-iconv php84-ctype php84-tokenizer php84-dom php84-xml php84-xmlwriter php84-simplexml php84-zip supervisor tzdata curl python3 py3-prometheus-client fcgi composer && ln -sf /usr/share/zoneinfo/Europe/Vienna /etc/localtime && mkdir -p /run/nginx /app/public /opt/monitoring
WORKDIR /app
COPY app/ /app/
RUN composer install --no-dev --no-interaction --prefer-dist
COPY config/nginx.conf /etc/nginx/nginx.conf
COPY config/trusted-proxies.conf /etc/nginx/trusted-proxies.conf
COPY config/php-fpm.conf /etc/php84/php-fpm.conf
COPY config/php.ini /etc/php84/conf.d/99-app.ini
COPY config/supervisord.conf /etc/supervisord.conf
COPY monitoring/ /opt/monitoring/
RUN nginx -t && php-fpm84 -t
EXPOSE 8080 8081
HEALTHCHECK CMD curl -fsS http://127.0.0.1:8081/healthz || exit 1
CMD ["supervisord","-n","-c","/etc/supervisord.conf"]
