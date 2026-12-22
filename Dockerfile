FROM nginx:1.27-alpine

RUN apk add --no-cache wireguard-tools python3 iproute2 && \
    mkdir -p /etc/wireguard /app /etc/nginx/frontdoor.d

COPY locked.html unlocked.html brand.js /usr/share/nginx/html/
COPY entrypoint.sh /app/entrypoint.sh
COPY peer-api.py /app/peer-api.py
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY domains/ /etc/nginx/frontdoor.d/

RUN chmod +x /app/entrypoint.sh /app/peer-api.py

EXPOSE 80 8081 51820/udp

ENV WG_INTERFACE=wg0 \
    WG_LISTEN_PORT=51820 \
    WG_ADDRESS=10.88.0.2/24

CMD ["/app/entrypoint.sh"]
