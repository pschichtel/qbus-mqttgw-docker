#!/bin/bash
# Liveness check for the Qbus MQTT gateway.
#
# The gateway has no health endpoint, but serves a CLI on 127.0.0.1:5000. If it no
# longer answers with its banner, the process is hung. MQTT state is deliberately not
# checked: the gateway reconnects on its own, so a restart would not help during
# broker outages.
set -euo pipefail

exec 3<>/dev/tcp/127.0.0.1/5000
IFS= read -r -t 3 -d '>' banner <&3
printf 'quit\r\n' >&3
[[ "${banner}" == *"Qbus Enterprise"* ]]
