# qbus-mqttgw container image and Helm chart

Unofficial multi-arch container image and Helm chart for the [Qbus MQTT gateway](https://github.com/Qbus-iot/qbus-mqttgw),
built for running in Kubernetes with minimal privileges.

- **Pinned upstream:** the Dockerfile pins an exact upstream commit (`ARG QBUS_MQTTGW_COMMIT`).
  Renovate opens (and automerges once CI passes) a PR whenever upstream `main` moves.
- **Platforms:** `linux/amd64`, `linux/386`, `linux/arm/v7` (what upstream `main` ships).
  arm64 nodes that can run 32-bit code (e.g. Raspberry Pi 4/5) pull the `arm/v7` variant automatically.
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

Additional `qbusMqttGw` flags can be passed as container args.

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
  --set mqtt.existingSecret=qbus-mqtt-credentials
```

- **Versions:** the chart version is `<major>.<minor>.<commit count>` (major/minor from `Chart.yaml`), and
  `appVersion` is the immutable image tag built from the same commit. By default the chart deploys exactly that tag.
- **MQTT:** the broker is not part of the chart. Set `mqtt.broker` (required) and either
  `mqtt.username`/`mqtt.password` or `mqtt.existingSecret` (keys configurable via `mqtt.existingSecretKeys`).
- **Persistence:** creates a PVC by default; use `persistence.existingClaim` for an existing one, or
  `persistence.enabled=false` for an `emptyDir` (the gateway configuration is then lost when the pod is recreated).
- **Security:** the pod and container security contexts are fixed (non-root, read-only root filesystem,
  no capabilities, no privilege escalation, `RuntimeDefault` seccomp), matching the "restricted" Pod Security Standard.
  `hostNetwork` can be enabled if controller discovery needs it, which the "restricted" (and "baseline") standard doesn't allow.

- **Network policy:** enabled by default. It allows no ingress, and egress only to DNS, the MQTT broker port
  (taken from `mqtt.broker`) and the controller networks. Set `networkPolicy.controllers.cidrs` to the network(s)
  your Qbus controllers are in; without it the gateway can't reach them. The TCP port the gateway uses to talk to
  controllers isn't documented, so all ports to those networks are allowed unless you set `networkPolicy.controllers.ports`.
  UDP ingress from the controller networks is allowed for TFTP firmware uploads. Controller discovery
  (UDP broadcasts to ports 30718 and 30700) only works with `hostNetwork`, and the policy isn't created then.

See [`charts/qbus-mqttgw/values.yaml`](charts/qbus-mqttgw/values.yaml) for all options.

## Local run

```sh
docker run --rm --read-only --cap-drop ALL --security-opt no-new-privileges \
  --tmpfs /tmp -v qbus-data:/data \
  -e FLAGS_mqttbroker=tcp://192.168.1.10:1883 -e FLAGS_mqttuser=qbus -e FLAGS_mqttpassword=secret \
  ghcr.io/pschichtel/qbus-mqttgw:latest
```

## Following upstream `beta` instead

Upstream's `beta` branch ships newer binaries including native arm64. To track it, change `branch=main` to
`branch=beta` in the `# renovate:` comment in the Dockerfile, set `QBUS_MQTTGW_COMMIT` to the current
`beta` head, and add `linux/arm64` to `PLATFORMS` in `.github/workflows/build.yml`. The Dockerfile handles both
upstream layouts.

## Setup notes

- Enable Renovate for the repository (GitHub app). For automerge to work, allow auto-merge in the repo
  settings and mark the `image` and `chart` checks as required in branch protection.
- After the first push, set the visibility of the GHCR packages (image and `charts/qbus-mqttgw`); they default to private.
