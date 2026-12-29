# =============================================================================
# leptos-store Showcase — Multi-stage Docker Build
# =============================================================================

# ---------------------------------------------------------------------------
# Stage 0a: cargo-leptos
# Built from source: upstream published no release binaries for 0.3.12 (its
# release run was cancelled), and it needs a newer Rust than the project's
# pinned 1.92. The stage depends on nothing in the build context, so a layer
# cache keeps it until this instruction or the base image changes.
# ---------------------------------------------------------------------------
FROM rust:1.97-bookworm AS cargo-leptos

RUN cargo install --locked cargo-leptos --version 0.3.12 \
    && rm -rf /usr/local/cargo/registry

# ---------------------------------------------------------------------------
# Stage 0b: wasm-bindgen
# Upstream's prebuilt, statically linked (musl) CLI, checked against a pinned
# SHA-256. The version must equal the `wasm-bindgen = "=..."` pin in the
# examples' Cargo.toml.
# ---------------------------------------------------------------------------
FROM rust:1.92-bookworm AS wasm-bindgen

ARG TARGETARCH
ARG WASM_BINDGEN_VERSION=0.2.130

RUN set -eu; \
    case "${TARGETARCH}" in \
        amd64) triple=x86_64-unknown-linux-musl; \
               sha256=9687f3bb551b9f66f37ed32a40d7913a00f7962db653054e56857bc306c3227f ;; \
        arm64) triple=aarch64-unknown-linux-musl; \
               sha256=99ffc93ce80081b91632e2b539b782821a8f3439ab0fddc645287462b2f55d3d ;; \
        *) echo "No pinned wasm-bindgen binary for architecture '${TARGETARCH}'" >&2; exit 1 ;; \
    esac; \
    name="wasm-bindgen-${WASM_BINDGEN_VERSION}-${triple}"; \
    curl -fsSL --retry 3 -o /tmp/wasm-bindgen.tar.gz \
        "https://github.com/wasm-bindgen/wasm-bindgen/releases/download/${WASM_BINDGEN_VERSION}/${name}.tar.gz"; \
    echo "${sha256}  /tmp/wasm-bindgen.tar.gz" | sha256sum -c -; \
    tar -xzf /tmp/wasm-bindgen.tar.gz -C /tmp; \
    install -m 0755 "/tmp/${name}/wasm-bindgen" /usr/local/bin/wasm-bindgen; \
    rm -rf /tmp/wasm-bindgen.tar.gz "/tmp/${name}"; \
    wasm-bindgen --version | grep -F "${WASM_BINDGEN_VERSION}"

# ---------------------------------------------------------------------------
# Stage 1: Builder
# ---------------------------------------------------------------------------
FROM rust:1.92-bookworm AS builder

RUN rustup target add wasm32-unknown-unknown

COPY --from=cargo-leptos /usr/local/cargo/bin/cargo-leptos /usr/local/cargo/bin/
COPY --from=wasm-bindgen /usr/local/bin/wasm-bindgen /usr/local/cargo/bin/

WORKDIR /app
COPY . .

RUN cd examples/showcase && cargo leptos build --release

# ---------------------------------------------------------------------------
# Stage 2: Runtime
# ---------------------------------------------------------------------------
FROM debian:bookworm-slim AS runtime

RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY --from=builder /app/target/release/showcase /app/showcase
COPY --from=builder /app/target/site /app/site

ENV LEPTOS_OUTPUT_NAME="showcase"
ENV LEPTOS_SITE_ROOT="site"
ENV LEPTOS_SITE_PKG_DIR="pkg"
ENV LEPTOS_SITE_ADDR="0.0.0.0:8080"
ENV LEPTOS_RELOAD_PORT="0"

EXPOSE 8080

CMD ["/app/showcase"]
