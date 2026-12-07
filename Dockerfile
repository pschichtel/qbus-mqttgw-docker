# syntax=docker.io/docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183

# Upstream commit of https://github.com/Qbus-iot/qbus-mqttgw that is packaged.
# Updated automatically by Renovate (see renovate.json5).
# renovate: datasource=git-refs packageName=https://github.com/Qbus-iot/qbus-mqttgw branch=beta
ARG QBUS_MQTTGW_COMMIT=5b2d49f742597d359bb318d5f8c54c273e0a05e9

# ---------------------------------------------------------------------------
# Fetch upstream at the pinned commit and pick the binary for the target arch.
# Runs on the build platform, no emulation needed.
# ---------------------------------------------------------------------------
FROM --platform=$BUILDPLATFORM docker.io/library/debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS upstream
ARG QBUS_MQTTGW_COMMIT
ARG TARGETARCH
ADD --keep-git-dir=false https://github.com/Qbus-iot/qbus-mqttgw.git#${QBUS_MQTTGW_COMMIT} /src
RUN <<EOF
set -eu
case "${TARGETARCH}" in
  amd64) arch=x64 ;;
  386)   arch=x86 ;;
  arm)   arch=arm ;;
  arm64) arch=arm64 ;;
  *) echo "unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 ;;
esac
src=/src/qbusMqtt
out=/out/opt/qbus
mkdir -p "${out}"
# main branch ships tarballs, beta branch ships plain binaries; support both.
if [ -f "${src}/qbusMqttGw/qbusMqttGw-${arch}/qbusMqttGw" ]; then
  cp "${src}/qbusMqttGw/qbusMqttGw-${arch}/qbusMqttGw" "${out}/qbusMqttGw"
elif [ -f "${src}/qbusMqttGw/qbusMqttGw-${arch}.tar" ]; then
  tar -xf "${src}/qbusMqttGw/qbusMqttGw-${arch}.tar" -C "${out}" qbusMqttGw
else
  echo "upstream commit ${QBUS_MQTTGW_COMMIT} has no binary for ${arch} (${TARGETARCH})" >&2
  exit 1
fi
cp -r "${src}/fw" "${out}/fw"
# upstream's puttftp is replaced by puttftp.sh (see there)
chmod 0755 "${out}/qbusMqttGw"
chmod -R a+rX,go-w "${out}"
EOF

# ---------------------------------------------------------------------------
# Cross-compile the unicast discovery shim (shim/discovery-unicast.c) for the
# target arch. Runs on the build platform, no emulation needed.
# ---------------------------------------------------------------------------
FROM --platform=$BUILDPLATFORM docker.io/library/debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS shim
ARG TARGETARCH
RUN <<EOF
set -eu
case "${TARGETARCH}" in
  amd64) debarch=amd64 triplet=x86_64-linux-gnu ;;
  386)   debarch=i386  triplet=i686-linux-gnu ;;
  arm)   debarch=armhf triplet=arm-linux-gnueabihf ;;
  arm64) debarch=arm64 triplet=aarch64-linux-gnu ;;
  *) echo "unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 ;;
esac
dpkg --add-architecture "${debarch}"
apt-get update
apt-get install -y --no-install-recommends binutils "gcc-$(echo "${triplet}" | tr _ -)" "libc6-dev:${debarch}"
rm -rf /var/lib/apt/lists/*
ln -s "$(command -v "${triplet}-gcc")" /usr/local/bin/target-gcc
EOF
COPY shim/discovery-unicast.c /src/
RUN target-gcc -O2 -Wall -Wextra -Werror -shared -fPIC -o /discovery-unicast.so /src/discovery-unicast.c

# ---------------------------------------------------------------------------
# Runtime image
# ---------------------------------------------------------------------------
FROM docker.io/library/debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
ARG QBUS_MQTTGW_COMMIT

# libstdc++6: linked by the gateway binary; libcrypt1: only needed by upstream main builds
# bash, tftp-hpa: used by puttftp.sh for firmware uploads to controllers
# iproute2, net-tools, iputils-ping, unzip, wget, ca-certificates: shelled out to by the gateway
RUN <<EOF
set -eu
apt-get update
apt-get install -y --no-install-recommends \
  ca-certificates \
  iproute2 \
  iputils-ping \
  libcrypt1 \
  libstdc++6 \
  net-tools \
  tftp-hpa \
  unzip \
  wget
rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/*
useradd --system --uid 10001 --user-group --home-dir /data --no-create-home --shell /usr/sbin/nologin qbus
install -d -o 10001 -g 10001 -m 0750 /data
# the gateway hardcodes /ubieroot (config backups); keep it on the data volume
ln -s /data/ubieroot /ubieroot
EOF

COPY --from=upstream /out/ /
COPY --from=shim --chmod=0644 /discovery-unicast.so /opt/qbus/discovery-unicast.so
COPY --chmod=0755 puttftp.sh /opt/qbus/puttftp
COPY --chmod=0755 entrypoint.sh /usr/local/bin/qbus-mqttgw
COPY --chmod=0755 healthcheck.sh /usr/local/bin/qbus-mqttgw-healthcheck

LABEL org.opencontainers.image.title="qbus-mqttgw" \
      org.opencontainers.image.description="Qbus MQTT gateway (unofficial container image)" \
      io.qbus.mqttgw.upstream.source="https://github.com/Qbus-iot/qbus-mqttgw" \
      io.qbus.mqttgw.upstream.revision="${QBUS_MQTTGW_COMMIT}"

USER 10001:10001
WORKDIR /data
ENTRYPOINT ["/usr/local/bin/qbus-mqttgw"]
