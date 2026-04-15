#!/bin/bash
# HAProxy Config Generator
# Generate production-ready HAProxy configs

BACKEND_NAME="${1:-backend}"
BACKEND_SERVERS="${2:-localhost:8080,localhost:8081}"
MODE="${3:-http}"

[ -z "$BACKEND_SERVERS" ] && {
    cat << 'EOF'
HAProxy Config Generator
Usage: haproxy-conf <backend_name> <servers> [mode]

Examples:
  haproxy-conf api localhost:8080,localhost:8081 http
  haproxy-conf db 10.0.0.1:3306,10.0.0.2:3306 tcp
EOF
    exit 1
}

cat > "haproxy-${BACKEND_NAME}.cfg" << HAPROXY
global
    log stdout format raw local0
    maxconn 4096
    tune.ssl.default-dh-param 2048
    ssl-default-bind-ciphers ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256
    ssl-default-bind-options no-sslv3

defaults
    log     global
    mode    ${MODE}
    option  httplog
    option  dontlognull
    timeout connect 5000ms
    timeout client  50000ms
    timeout server  50000ms
    option  httpchk
    http-check expect status 200

frontend http
    bind :80
    bind :443 ssl crt /etc/ssl/certs/default.pem
    default_backend ${BACKEND_NAME}_backend
    
    acl is_api path_beg /api
    use_backend ${BACKEND_NAME}_api if is_api

frontend stats
    bind :8404
    stats enable
    stats uri /stats
    stats refresh 10s

backend ${BACKEND_NAME}_backend
    balance roundrobin
    option httpchk /
    http-check expect status 200
    SERVER_CHUNKS

backend ${BACKEND_NAME}_api
    balance leastconn
    option httpchk /health
    SERVER_CHUNKS

listen admin
    bind :9000
    stats enable
    stats uri /
    stats auth admin:CHANGE_ME
HAPROXY

# Replace SERVER_CHUNKS with actual servers
SERVERS_LINE=""
IFS=',' read -ra SERVERS <<< "$BACKEND_SERVERS"
for server in "${SERVERS[@]}"; do
    SERVERS_LINE+="    server ${server} ${server} check inter 2000 rise 2 fall 3\n"
done

sed -i "s/SERVER_CHUNKS/${SERVERS_LINE}/g" "haproxy-${BACKEND_NAME}.cfg"

echo "✓ Created haproxy-${BACKEND_NAME}.cfg"
echo "  Test: haproxy -f haproxy-${BACKEND_NAME}.cfg -c"
echo "  Run:  haproxy -f haproxy-${BACKEND_NAME}.cfg"