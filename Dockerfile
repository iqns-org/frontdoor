FROM nginx:1.27-alpine

RUN apk add --no-cache python3 && \
    mkdir -p /app /etc/nginx/frontdoor.d /etc/frontdoor /usr/share/nginx/html

COPY entrypoint.sh /app/entrypoint.sh
COPY peer-api.py /app/peer-api.py
COPY nginx.conf /etc/nginx/conf.d/default.conf

RUN chmod +x /app/entrypoint.sh /app/peer-api.py

EXPOSE 80 8081

ENV FRONTDOOR_CONFIG=/etc/frontdoor/config.yaml

CMD ["/app/entrypoint.sh"]
