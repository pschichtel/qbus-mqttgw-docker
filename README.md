# qbus-mqttgw container image and Helm chart

Unofficial multi-arch container image and Helm chart for the [Qbus MQTT gateway](https://github.com/Qbus-iot/qbus-mqttgw),
built for running in Kubernetes with minimal privileges.

- **Pinned upstream:** the Dockerfile pins an exact upstream commit (`ARG QBUS_MQTTGW_COMMIT`) of the `beta` branch.
  Renovate opens (and automerges once CI passes) a PR whenever upstream `beta` moves.
- **Platforms:** `linux/amd64`, `linux/arm64`, `linux/386`, `linux/arm/v7` (what upstream `beta` ships).
- **Hardened:** runs as uid/gid `10001`, works with a read-only root filesystem, all capabilities dropped,
  `allowPrivilegeEscalation: false` and the `RuntimeDefault` seccomp profile (Pod Security Standard "restricted").

## Tags

| Tag | Meaning |
| --- | --- |
| `latest` | latest build of `main` |
| `<upstream-short-sha>` | latest build for that upstream commit |
| `<upstream-short-sha>-<repo-short-sha>` | immutable build of a specific commit of this repo (used as chart `appVersion`) |

## Configuration

Settings are passed as environment variables (gflags `FLAGS_<flag>` convention), so the password never
appears on the command line:

| Variable | Description |
| --- | --- |
| `FLAGS_mqttbroker` | MQTT broker, e.g. `tcp://mosquitto:1883` (required) |
| `FLAGS_mqttuser` | MQTT username |
| `FLAGS_mqttpassword` | MQTT password |
| `FLAGS_serial` | gateway id (default `QBUSMQTTGW`) |
| `QBUS_DISCOVERY_TARGETS` | controller IPv4 addresses (comma separated) to discover by unicast, see below |

Additional `qbusMqttGw` flags can be passed as container args.

## Controller discovery

The gateway finds controllers by broadcasting to `255.255.255.255` on UDP 30718 (Lantronix XPort discovery)
and 30700 every 30 seconds. Broadcasts only reach the local L2 network, which in Kubernetes is the pod network,
so controllers are normally never found.

When `QBUS_DISCOVERY_TARGETS` is set, the entrypoint loads a small `LD_PRELOAD` shim
([`shim/discovery-unicast.c`](shim/discovery-unicast.c)) into the gateway. It sends those broadcasts as unicast
to each listed address instead. The controllers answer the sender directly, so they can be in any routed network,
and no host networking or extra privileges are needed. The router must allow UDP 30718/30700 and the gateway's
TCP connection to the controllers.

## Volumes

| Path | Purpose |
| --- | --- |
| `/data` | storage dir (controller config etc.) — must be writable by uid/gid `10001` and persistent |
| `/tmp` | scratch space — needs a writable `emptyDir` when the root filesystem is read-only |

The firmware files shipped with the image are linked into `/data/fw` on every start, and the gateway's
hardcoded `/ubieroot` (config backups) points to `/data/ubieroot`.

## Helm chart

The chart is published as an OCI artifact next to the image:

```sh
helm install qbus-mqttgw oci://ghcr.io/pschichtel/charts/qbus-mqttgw \
  --namespace qbus --create-namespace \
  --set mqtt.broker=tcp://mosquitto.mqtt.svc.cluster.local:1883 \
  --set mqtt.existingSecret=qbus-mqtt-credentials \
  --set 'controllers={192.168.20.10}'
```

- **Versions:** the chart version is `<major>.<minor>.<commit count>` (major/minor from `Chart.yaml`), and
  `appVersion` is the immutable image tag built from the same commit. By default the chart deploys exactly that tag.
- **MQTT:** the broker is not part of the chart. Set `mqtt.broker` (required) and either
  `mqtt.username`/`mqtt.password` or `mqtt.existingSecret` (keys configurable via `mqtt.existingSecretKeys`).
- **Persistence:** creates a PVC by default; use `persistence.existingClaim` for an existing one, or
  `persistence.enabled=false` for an `emptyDir` (the gateway configuration is then lost when the pod is recreated).
- **Security:** the pod and container security contexts are fixed (non-root, read-only root filesystem,
  no capabilities, no privilege escalation, `RuntimeDefault` seccomp), matching the "restricted" Pod Security Standard.
- **Controllers:** list your controllers' IPv4 addresses in `controllers` to enable unicast discovery
  (see [Controller discovery](#controller-discovery)). `hostNetwork` is still available for broadcast discovery
  in the node's network, but the "restricted" and "baseline" Pod Security Standards don't allow it.
- **Network policy:** enabled by default. It allows no ingress, and egress only to DNS, the MQTT broker port
  (taken from `mqtt.broker`) and the controllers in `controllers` (plus `networkPolicy.controllers.cidrs`).
  The TCP port the gateway uses to talk to controllers isn't documented, so all ports to the controllers are allowed
  unless you set `networkPolicy.controllers.ports` (discovery stays allowed). UDP ingress from the controllers is
  allowed for TFTP firmware uploads. With `hostNetwork` the policy isn't created.

See [`charts/qbus-mqttgw/values.yaml`](charts/qbus-mqttgw/values.yaml) for all options.

## Local run

```sh
docker run --rm --read-only --cap-drop ALL --security-opt no-new-privileges \
  --tmpfs /tmp -v qbus-data:/data \
  -e FLAGS_mqttbroker=tcp://192.168.1.10:1883 -e FLAGS_mqttuser=qbus -e FLAGS_mqttpassword=secret \
  -e QBUS_DISCOVERY_TARGETS=192.168.20.10 \
  ghcr.io/pschichtel/qbus-mqttgw:latest
```

## Upstream branch

The image tracks upstream's `beta` branch. Its binaries are newer than `main`'s (2026 vs. 2022), expose more
outputs, add native arm64, and are the same binaries the Home Assistant add-on ships. To follow `main` instead,
change `branch=beta` to `branch=main` in the `# renovate:` comment in the Dockerfile, set `QBUS_MQTTGW_COMMIT` to the
current `main` head, and remove `linux/arm64` from `PLATFORMS` in `.github/workflows/build.yml`. The Dockerfile
handles both upstream layouts.

## Setup notes

- Enable Renovate for the repository (GitHub app). For automerge to work, allow auto-merge in the repo
  settings and mark the `image` and `chart` checks as required in branch protection.
- After the first push, set the visibility of the GHCR packages (image and `charts/qbus-mqttgw`); they default to private.
