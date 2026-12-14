# whoami

![Version: 0.1.0](https://img.shields.io/badge/Version-0.1.0-informational?style=flat-square) ![Type: application](https://img.shields.io/badge/Type-application-informational?style=flat-square) ![AppVersion: v1.12.0](https://img.shields.io/badge/AppVersion-v1.12.0-informational?style=flat-square)

Tiny HTTP server echoing the request it receives.

## Values

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| whoami | object | see the keys below | The whoami HTTP server. |
| whoami.extraEnv | list | `[]` | Extra environment variables for the container. |
| whoami.extraVolumeMounts | list | `[]` | Extra volume mounts for the container. |
| whoami.extraVolumes | list | `[]` | Extra volumes for the pod. |
| whoami.image | object | see the keys below | Container image of the server. |
| whoami.image.repository | string | `"mirror.gcr.io/traefik/whoami"` | Image repository. |
| whoami.image.tag | string | `nil` | Image tag. Defaults to `.Chart.AppVersion`. |
| whoami.podSecurityContext | object | `{"fsGroup":65532,"runAsGroup":65532,"runAsNonRoot":true,"runAsUser":65532,"seccompProfile":{"type":"RuntimeDefault"}}` | Pod-level security context, at the restricted Pod Security Standard. |
| whoami.podSecurityContext.fsGroup | int | `65532` | GID owning mounted volumes. |
| whoami.podSecurityContext.runAsGroup | int | `65532` | GID of the container process. |
| whoami.podSecurityContext.runAsNonRoot | bool | `true` | Refuse to start a container whose image runs as UID 0. |
| whoami.podSecurityContext.runAsUser | int | `65532` | UID of the container process. |
| whoami.podSecurityContext.seccompProfile | object | `{"type":"RuntimeDefault"}` | Seccomp profile filtering the system calls of every container. |
| whoami.podSecurityContext.seccompProfile.type | string | `"RuntimeDefault"` | `RuntimeDefault` applies the container runtime's default profile. |
| whoami.port | int | `8080` | Port the container listens on. |
| whoami.replicaCount | int | `1` | Number of pods. |
| whoami.resources | object | `{"limits":{"ephemeral-storage":"32Mi","memory":"32Mi"},"requests":{"cpu":"10m","ephemeral-storage":"16Mi","memory":"16Mi"}}` | Container resources. No CPU limit: a limit throttles a compressible resource. |
| whoami.resources.limits | object | `{"ephemeral-storage":"32Mi","memory":"32Mi"}` | Caps past which the container is killed or evicted. |
| whoami.resources.limits.ephemeral-storage | string | `"32Mi"` | Ephemeral storage limit. |
| whoami.resources.limits.memory | string | `"32Mi"` | Memory limit. |
| whoami.resources.requests | object | `{"cpu":"10m","ephemeral-storage":"16Mi","memory":"16Mi"}` | Resources reserved for the container when it is scheduled. |
| whoami.resources.requests.cpu | string | `"10m"` | CPU request. |
| whoami.resources.requests.ephemeral-storage | string | `"16Mi"` | Ephemeral storage request. |
| whoami.resources.requests.memory | string | `"16Mi"` | Memory request. |
| whoami.revisionHistoryLimit | int | `0` | Number of old ReplicaSets kept for rollback. |
| whoami.securityContext | object | `{"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]},"readOnlyRootFilesystem":true}` | Container-level security context, at the restricted Pod Security Standard. |
| whoami.securityContext.allowPrivilegeEscalation | bool | `false` | Forbid a process from gaining more privileges than its parent. |
| whoami.securityContext.capabilities | object | `{"drop":["ALL"]}` | Linux capabilities of the container. |
| whoami.securityContext.capabilities.drop | list | `["ALL"]` | Capabilities dropped from the container; `ALL` leaves it none. |
| whoami.securityContext.readOnlyRootFilesystem | bool | `true` | Mount the root filesystem read-only. |
