# Build with the exact toolchain pinned in rust-toolchain.toml.
FROM rust:1.99.1-slim-bookworm AS builder

WORKDIR /app
COPY . .
RUN cargo build --release --locked -p suki-backend

# Runtime image: no compiler, package manager cache, or build tools.
FROM debian:bookworm-slim AS runtime

RUN apt-get update \
    && apt-get install --yes --no-install-recommends ca-certificates wget \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /var/lib/suki/vendor-images \
    && chown 10001:10001 /var/lib/suki/vendor-images \
    && chmod 0750 /var/lib/suki/vendor-images

WORKDIR /app

COPY --from=builder --chown=0:0 /app/target/release/suki-api /app/suki-api
COPY --chown=0:0 docker/entrypoint.sh /usr/local/bin/suki-entrypoint

RUN chmod 0555 /app/suki-api /usr/local/bin/suki-entrypoint

ENV BIND_ADDR=0.0.0.0:8080 \
    SUKI_MEDIA_DIR=/var/lib/suki/vendor-images

USER 10001:10001

EXPOSE 8080

# The API health endpoint also checks MariaDB readiness.
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
    CMD wget --quiet --tries=1 --timeout=3 --spider http://127.0.0.1:8080/api/health || exit 1

ENTRYPOINT ["/usr/local/bin/suki-entrypoint"]
CMD ["/app/suki-api"]
