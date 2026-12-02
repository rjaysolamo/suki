# Build stage
FROM rust:1.100.0-slim-bookworm AS builder

WORKDIR /app

COPY . .

RUN cargo build --release --locked -p suki-backend


# Runtime stage
FROM debian:bookworm-slim

RUN apt-get update && \
    apt-get upgrade -y --no-install-recommends && \
    apt-get install -y --no-install-recommends \
        ca-certificates \
        libssl3 && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/* && \
    mkdir -p /app && \
    chown 10001:10001 /app

WORKDIR /app

COPY --from=builder --chown=10001:10001 /app/target/release/suki-api /app/suki-api

USER 10001:10001

EXPOSE 8080

CMD ["/app/suki-api"]
