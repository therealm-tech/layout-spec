<p align="center">
  <a href="https://therealm.tech"><img src="docs/assets/therealm-mark.svg" alt="THEREALM logo" width="120"></a>
</p>

# layout-spec

[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/therealm-tech/layout-spec/badge)](https://scorecard.dev/viewer/?uri=github.com/therealm-tech/layout-spec)

The THEREALM GitOps repository layout: where the files describing deployments
to Kubernetes clusters live, and a Helm chart that deploys a repository laid
out that way with Argo CD.

Built and maintained by [THEREALM](https://therealm.tech).

## Description

[SPEC.md](SPEC.md) is the specification: a catalogue of applications
(`apps/`), per-environment overrides (`envs/`) and per-cluster deployments
(`clusters/`), split between a repo catalogue and a repo platform, and how
their files combine into one deployed instance.
[`charts/therealm-layout-argocd`](charts/therealm-layout-argocd) deploys a
repository following it with Argo CD, one release per cluster;
[`examples/argocd/`](examples/argocd/) is such a repository. Installing Argo
CD and synchronising instances are out of scope, and validating a repository
is [`trlctl`](https://github.com/therealm-tech/trlctl)'s job.

See [ARCHITECTURE.md](ARCHITECTURE.md) for how the chart implements it, and why.

## Getting started

### Prerequisites

- Argo CD ≥ 3.5, with its ApplicationSet controller, in either of its Git
  file globbing modes.
- One Argo CD cluster `Secret` per cluster of the layout, named after its
  directory under `clusters/`.
- A Git repository following [SPEC.md](SPEC.md). Argo CD needs read access to
  it, and to the repo catalogue when that is a different repository.
- [Helm](https://helm.sh/docs/intro/install/) ≥ 3.8, to render the chart
  locally.
- [kubectl](https://kubernetes.io/docs/tasks/tools/#kubectl), with access to
  the cluster running Argo CD, to apply the bootstrap manifest.
- [GitHub CLI](https://cli.github.com) ≥ 2.49, to verify a published chart.

### Installation

```sh
git clone https://github.com/therealm-tech/layout-spec.git
```

### Configuration

The chart reads one cluster's `clusters/<cluster>/cluster.yaml` as a values
file, and its name through the `cluster` value. Every other value is optional;
see [the chart's README](charts/therealm-layout-argocd/README.md).

### Usage

Render the ApplicationSet of one cluster of the example:

```sh
helm template root-prod-eu-1 charts/therealm-layout-argocd --namespace argocd -f examples/argocd/clusters/prod-eu-1/cluster.yaml --set cluster=prod-eu-1
```

The chart is published to the GitHub container registry, as the public OCI
artefact `oci://ghcr.io/therealm-tech/charts/therealm-layout-argocd`. Render a
released version from there:

```sh
helm template root-prod-eu-1 oci://ghcr.io/therealm-tech/charts/therealm-layout-argocd --version 0.3.0 --namespace argocd -f examples/argocd/clusters/prod-eu-1/cluster.yaml --set cluster=prod-eu-1
```

Each published version carries a build provenance attestation. Check that
this repository's CI built the version you pull, replacing `<version>`:

```sh
gh attestation verify oci://ghcr.io/therealm-tech/charts/therealm-layout-argocd:<version> --repo therealm-tech/layout-spec
```

In a real repository, each Argo CD instance is bootstrapped by one manifest
holding a root `Application` per cluster it manages, which renders this chart
with that cluster's `cluster.yaml`. The example's
[`clusters/mgmt-1/root.yaml`](examples/argocd/clusters/mgmt-1/root.yaml) is such a
manifest. Apply a repository's own manifest once, from the repo platform's
layout root:

```sh
kubectl apply -f clusters/mgmt-1/root.yaml
```

Its root `Application`s pull the chart from that registry with
`repoURL: ghcr.io/therealm-tech/charts` and `chart: therealm-layout-argocd`. An
`Application` names an OCI registry without the `oci://` scheme: Argo CD
recognises a scheme-less `repoURL` as one. The registry is public, so Argo CD
needs no repository `Secret` for it.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT — see [LICENSE](LICENSE).
