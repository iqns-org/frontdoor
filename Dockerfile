FROM nginx:1.27-alpine

RUN apk add --no-cache wireguard-tools python3 iproute2 && \
    mkdir -p /etc/wireguard /app /etc/nginx/frontdoor.d /etc/frontdoor /usr/share/nginx/html

# Copy Go edge container binary (built from k8s/frontdoor/cmd/ingress-wg-frontdoor)
COPY ingress-wg-frontdoor /app/ingress-wg-frontdoor
COPY entrypoint.sh /app/entrypoint.sh
COPY peer-api.py /app/peer-api.py
COPY nginx.conf /etc/nginx/conf.d/default.conf

RUN chmod +x /app/ingress-wg-frontdoor /app/entrypoint.sh /app/peer-api.py

EXPOSE 80 8081 51820/udp

ENV WG_INTERFACE=wg0 \
    WG_LISTEN_PORT=51820 \
    WG_ADDRESS=10.88.0.2/24 \
    FRONTDOOR_CONFIG=/etc/frontdoor/config.yaml

CMD ["/app/entrypoint.sh"]
