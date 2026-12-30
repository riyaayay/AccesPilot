# ==============================================================================
# AccessPilot Payments Control Plane - Multi-stage Production Dockerfile
# ==============================================================================

# --- Stage 1: Build Workspace Binaries ---
FROM rust:1-slim-bookworm AS builder

WORKDIR /usr/src/accesspilot

# Install native dependencies needed for builds
RUN apt-get update && apt-get install -y --no-install-recommends \
    pkg-config \
    libssl-dev \
    && rm -rf /var/lib/apt/lists/*

# Copy full workspace source
COPY . .

# Build production release binary for the gateway service
RUN cargo build --release --bin ap-gateway

# --- Stage 2: Minimal Distroless / Slim Runtime ---
FROM debian:bookworm-slim AS runtime

WORKDIR /app

# Install runtime dependencies: CA certificates for TLS and OpenSSL runtime libraries
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    libssl3 \
    curl \
    && rm -rf /var/lib/apt/lists/*

# Create unprivileged application user
RUN useradd -m -u 10001 -s /bin/sh accesspilot

# Copy release binary and static dashboard assets
COPY --from=builder /usr/src/accesspilot/target/release/ap-gateway /usr/local/bin/ap-gateway
COPY --from=builder /usr/src/accesspilot/dashboard /app/dashboard
COPY --from=builder /usr/src/accesspilot/crates/ap-store/migrations /app/migrations

# Switch to unprivileged user
USER accesspilot

# Expose default HTTP gateway port
EXPOSE 8080

# Environment defaults
ENV PORT=8080
ENV RUST_LOG=info

# Health check against /health endpoint
HEALTHCHECK --interval=5s --timeout=3s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:8080/health || exit 1

ENTRYPOINT ["/usr/local/bin/ap-gateway"]

