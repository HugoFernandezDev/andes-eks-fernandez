# Stage 1: Prepare static web assets
FROM alpine:3.20 AS builder
WORKDIR /build
COPY index.html ./

# Stage 2: Unprivileged Nginx running as non-root user (UID 101) on port 8080
FROM nginxinc/nginx-unprivileged:1.27-alpine AS runtime
COPY --chown=101:101 nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=builder --chown=101:101 /build/index.html /usr/share/nginx/html/index.html

USER 101:101
EXPOSE 8080

CMD ["nginx", "-g", "daemon off;"]
