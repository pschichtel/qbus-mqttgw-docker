#!/bin/bash
# Prepares the storage directory and starts the Qbus MQTT gateway in the foreground.
#
# Configuration is read from environment variables (gflags FLAGS_<name> convention):
#   FLAGS_mqttbroker    MQTT broker URL, e.g. tcp://mosquitto:1883 (required)
#   FLAGS_mqttuser      MQTT username
#   FLAGS_mqttpassword  MQTT password
#   FLAGS_serial        gateway serial/id (default: QBUSMQTTGW)
#   QBUS_DISCOVERY_TARGETS
#                       controller IPv4 addresses (comma separated) to discover by unicast
#                       instead of broadcast, for controllers outside the local L2 network
# Any extra arguments are passed on to qbusMqttGw unchanged.
set -euo pipefail

storage=/data

if [[ ! -w "${storage}" ]]; then
  echo "error: ${storage} is not writable by uid $(id -u) gid $(id -g)" >&2
  exit 1
fi

if [[ -z "${FLAGS_mqttbroker:-}" ]] && [[ " $* " != *mqttbroker* ]]; then
  echo "error: no MQTT broker configured, set FLAGS_mqttbroker (e.g. tcp://mosquitto:1883)" >&2
  exit 1
fi

# Unicast discovery: the shim turns the gateway's discovery broadcasts into unicast
# datagrams to the given controller addresses (see shim/discovery-unicast.c).
if [[ -n "${QBUS_DISCOVERY_TARGETS:-}" ]]; then
  ipv4='^((25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])\.){3}(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])$'
  for target in ${QBUS_DISCOVERY_TARGETS//,/ }; do
    if [[ ! "${target}" =~ ${ipv4} ]]; then
      echo "error: invalid address in QBUS_DISCOVERY_TARGETS: '${target}' (expected IPv4 addresses)" >&2
      exit 1
    fi
  done
  echo "unicast controller discovery: ${QBUS_DISCOVERY_TARGETS}"
  export LD_PRELOAD="/opt/qbus/discovery-unicast.so${LD_PRELOAD:+:${LD_PRELOAD}}"
fi

# config backups (/ubieroot is a symlink into the data volume)
mkdir -p "${storage}/ubieroot"

# The gateway expects firmware in <storagedir>/fw. Always use the firmware shipped
# with this image so that image updates also update the firmware files.
if [[ -e "${storage}/fw" && ! -L "${storage}/fw" ]]; then
  rm -rf "${storage}/fw"
fi
ln -sfn /opt/qbus/fw "${storage}/fw"

# The gateway runs <storagedir>/puttftp to upload XPort firmware to controllers.
ln -sfn /opt/qbus/puttftp "${storage}/puttftp"

exec /opt/qbus/qbusMqttGw \
  -storagedir="${storage}" \
  -logtostderr=true \
  -logbuflevel=-1 \
  -serial=QBUSMQTTGW \
  -tryfromenv=serial,mqttbroker,mqttuser,mqttpassword \
  "$@"
