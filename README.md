# qbus-mqttgw container image

Unofficial multi-arch container image for the [Qbus MQTT gateway](https://github.com/Qbus-iot/qbus-mqttgw),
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
| `<upstream-short-sha>-sha-<repo-short-sha>` | immutable build of a specific commit of this repo |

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

See [`deploy/kubernetes.yaml`](deploy/kubernetes.yaml) for a complete example.

## Local run

```sh
docker run --rm --read-only --cap-drop ALL --security-opt no-new-privileges \
  --tmpfs /tmp -v qbus-data:/data \
  -e FLAGS_mqttbroker=tcp://192.168.1.10:1883 -e FLAGS_mqttuser=qbus -e FLAGS_mqttpassword=secret \
  ghcr.io/OWNER/REPO:latest
```

## Following upstream `beta` instead

Upstream's `beta` branch ships newer binaries including native arm64. To track it, change `branch=main` to
`branch=beta` in the `# renovate:` comment in the Dockerfile, set `QBUS_MQTTGW_COMMIT` to the current
`beta` head, and add `linux/arm64` to `PLATFORMS` in `.github/workflows/build.yml`. The Dockerfile handles both
upstream layouts.

## Setup notes

- Enable Renovate for the repository (GitHub app). For automerge to work, allow auto-merge in the repo
  settings and mark the `build` check as required in branch protection.
- After the first push, set the GHCR package visibility (it defaults to private).
