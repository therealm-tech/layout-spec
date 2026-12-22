# Contributing

Bug reports and feature requests go to the
[issue tracker](https://github.com/therealm-tech/layout-spec/issues); a
vulnerability goes through [SECURITY.md](SECURITY.md) instead, never a public
issue. Changes go through pull requests on
[therealm-tech/layout-spec](https://github.com/therealm-tech/layout-spec): the
pre-commit hooks pass locally, the same hooks and the chart renders pass in CI.

## Development setup

See [README.md](README.md#getting-started) for what the repository holds and
how the chart is used.

[mise](https://mise.jdx.dev) installs every tool the hooks, the tests and the
tasks run, at the versions pinned in [`mise.toml`](mise.toml) and locked in
[`mise.lock`](mise.lock). Install mise itself, on macOS or Linux:

```bash
curl https://mise.run | sh
```

Other install methods are on [mise's install page](https://mise.jdx.dev/installing-mise.html),
along with how to activate mise in your shell, which puts the tools on your
`PATH`. Then, from a fresh clone, trust the repository's mise configuration, install
the tools and the git hooks:

```bash
mise trust
```

```bash
mise install
```

```bash
task setup
```

In a shell where mise is activated, entering the repository runs `task setup`.

The commands contributors run are tasks in [`Taskfile.yml`](Taskfile.yml);
`task --list` shows them. The setup works when `task lint` passes.

## Running the tests

The tests render the chart against each cluster of the example, then run three
checks, each described in its header; `helm lint` runs with the pre-commit
hooks. They need Git, Bash, Helm and bats.

- [`scripts/check-instance-files.sh`](scripts/check-instance-files.sh) covers
  the instance generator: under both Argo CD file globbing modes, its patterns
  select exactly the example's instances, and no `app.yaml` nested under
  `docs/` or `manifests/`. A change to the generator's patterns, or to the
  layout's paths, keeps it green.
- [`scripts/check-template-patch.sh`](scripts/check-template-patch.sh) covers
  the `templatePatch`, which `helm template` leaves as text for Argo CD to
  render per instance: the sources it yields for one effective `app` mapping
  per source type, with plain-manifests and Kustomize extra manifests. A new
  source type, or an `app` key or generator parameter that changes the
  sources, gets a case of its own; the script says when a change to the patch
  needs it adapted.
- [`tests/release.bats`](tests/release.bats) covers
  [`scripts/release.sh`](scripts/release.sh), in `--dry-run` against a scratch
  repository whose `origin` is local: specification and chart releases, stable
  and pre-release, bump flags, a version already held, and every usage error and
  refusal.
  Nothing reaches this repository, a remote or the network. A change to
  `release.sh` updates these tests in the same change.

Run every check:

```bash
task test
```

Render a single cluster, named after its directory under `examples/argocd/clusters/`:

```bash
task render CLUSTER=mgmt-1
```

Run the release script's tests alone, or those whose name matches a pattern:

```bash
bats tests
```

```bash
bats tests --filter 'pre-release'
```

A change to the chart or to the layout updates the example in the same
change, so that it keeps rendering and keeps illustrating [SPEC.md](SPEC.md).

## Pre-commit hooks

Hooks must pass before a commit is pushed. `task setup` installs them. Run
them all, or one while iterating:

```bash
task lint
```

```bash
pre-commit run <hook-id> --all-files
```

The hooks are defined in [`.pre-commit-config.yaml`](.pre-commit-config.yaml).
Those whose failure needs explaining:

| Hook | Checks | Fix |
| --- | --- | --- |
| `yamllint` | YAML style, per [`.yamllint.yaml`](.yamllint.yaml) | fix the file |
| `actionlint` | the workflows; a `runs-on` label it does not list fails as `runner-label` | fix the workflow; a GitHub-hosted label or a workflow key actionlint does not know yet is declared in [`.github/actionlint.yaml`](.github/actionlint.yaml) |
| `no-co-authors` | no `Co-Authored-By:` or `Generated with` line in a commit message; `--all-files` skips it | rewrite the message |
| `shellcheck` | the shell scripts | fix the script |
| `jsonnet-format`, `mise-fmt` | Jsonnet and `mise.toml` formatting | fixes itself; re-run |
| `helm-lint` | `charts/therealm-layout-argocd`, with `values-lint.yaml` | fix the chart |
| `helm-lint-whoami` | the example's `whoami` chart | fix the chart |
| `helm-docs` | each chart's `README.md`, the example's included, matches its `values.yaml` | fixes itself; commit the regenerated README |
| `trivy-chart` | Kubernetes misconfigurations in the rendered `therealm-layout-argocd` chart | fix the chart |
| `trivy-chart-whoami` | the same, in the example's `whoami` chart | fix the chart |
| `renovate-config-validator` | [`renovate.json`](renovate.json), with `--strict`: an option Renovate has renamed fails | apply the migrated configuration it prints |

`--no-verify` and `SKIP=` are not the fix: a red hook is a real finding. If a
rule is wrong for this repository, change its configuration in the same change
and say why. CI runs the same hooks, so skipping them locally only moves the
failure somewhere slower.

## Continuous integration

| Workflow | Purpose | Reproduce locally |
| --- | --- | --- |
| [`quality.yaml`](.github/workflows/quality.yaml) | quality gate: the `lint` and `test` jobs | `task lint`, `task test` |
| [`chart.yaml`](.github/workflows/chart.yaml) | checks a `chart-<name>-X.Y.Z` tag against the committed versions, then publishes the chart to `oci://ghcr.io/therealm-tech/charts` with a provenance attestation | `helm package charts/therealm-layout-argocd`; the push and the attestation have no local equivalent |
| [`scorecard.yaml`](.github/workflows/scorecard.yaml) | grades the repository's supply-chain practices with [OpenSSF Scorecard](https://scorecard.dev), for the README badge and code scanning | — |
| [`renovate.yaml`](.github/workflows/renovate.yaml) | runs Renovate, daily and on demand | no local equivalent; a manual run with `dryRun` logs what it would do |

Both jobs of `quality.yaml`, `lint` and `test`, are required to merge. CI
installs its tools with mise from the same `mise.lock`. `chart.yaml`,
`scorecard.yaml` and `renovate.yaml` never run on a pull request, and a manual
run of `chart.yaml` on anything but a chart tag fails. `chart.yaml` and
`scorecard.yaml` use the `GITHUB_TOKEN` GitHub provides. `chart.yaml` grants it
`packages: write`, and the OIDC token Sigstore certifies (`id-token: write`), in
its publishing job only; `scorecard.yaml` takes an OIDC token to sign the
results it publishes. `renovate.yaml` authenticates with the `RENOVATE_TOKEN`
secret: a pull request opened with the `GITHUB_TOKEN` would trigger no CI.

No checkout leaves the token in `.git/config`: each one sets
`persist-credentials: false`. `chart.yaml` publishes, so it restores and saves
no cache (`cache-mode: none`): a release must not ship what another job planted
in one.

[Renovate](https://docs.renovatebot.com) keeps every version the repository
pins up to date, so that none is left behind by hand; each rule of
[`renovate.json`](renovate.json) says what it does and why. None of its pull
requests merges automatically: each is read and merged like any other change.
It reads `examples/` like the rest of the repository: its empty
`ignorePaths` lifts the `**/examples/**` that `config:recommended` ignores.
A manual run of `renovate.yaml` with `dryRun` and the `debug` log level lists
every version Renovate tracks, under `packageFiles with updates`, and what it
skips. The chart's own version and the specification's move with
[`scripts/release.sh`](scripts/release.sh) only.

## Submitting a change

- Commit subjects are imperative and lowercase, without a trailing period;
  `git log --oneline` is the reference.
- A change to the layout, or to its Argo CD binding, updates
  [SPEC.md](SPEC.md), the chart and the example together. The chart
  implements the binding, SPEC.md's Section 12; nothing specific to Argo CD
  goes in the rest of SPEC.md.
- CI is green before the change lands.

## Releasing

The specification and the chart are released apart, each with its own
version. [`scripts/release.sh`](scripts/release.sh) is the only supported way
to cut either. Run it through `task release` from a clean `main`, up to date
with `origin`; it commits, tags, then asks before pushing both, defaulting to
no. When the file holding the version already holds the one asked for, it
commits nothing and tags `HEAD`.

The first argument says what to release, `spec` or `chart`. Then comes either
the version or a flag that increments the committed one: `--major`, `--minor`
or, for the chart only, `--patch`. The flags are refused when the committed
version is a pre-release.

### The specification

The specification is released under `vX.Y` tags, X.Y as SPEC.md's Status of
This Memo defines it:

```bash
task release -- spec --minor --dry-run
```

```bash
task release -- spec --minor
```

It sets the `Version` row of [SPEC.md](SPEC.md)'s header, moves the version
the chart's README says it implements, in
[`README.md.gotmpl`](charts/therealm-layout-argocd/README.md.gotmpl), then regenerates
that README with `helm-docs`: a change to the layout updates the chart in the
same change, so the chart on `main` implements the specification on `main`. It
commits `release spec <version>` and tags `v<version>`. Pushing the tag is the
release: no workflow runs on a `v*` tag.

### The chart

The chart is released under `chart-<name>-X.Y.Z` tags, `chart-<name>-X.Y.Z-rcN`
for a pre-release: `chart-therealm-layout-argocd-1.1.0`, the name its
`Chart.yaml` gives. `chart.yaml` publishes the chart under `charts/<name>/`
whose `name` matches the tag, and refuses a tag that names no chart or
disagrees with the committed versions:

```bash
task release -- chart --minor --dry-run
```

```bash
task release -- chart --minor
```

A pre-release is cut with an explicit version:

```bash
task release -- chart 1.1.0-rc1
```

It sets `version` in [`Chart.yaml`](charts/therealm-layout-argocd/Chart.yaml) and
regenerates the chart's README with `helm-docs`. A stable release also moves
the chart's `targetRevision` in
[`examples/argocd/clusters/mgmt-1/root.yaml`](examples/argocd/clusters/mgmt-1/root.yaml) and
the `--version` of the registry command in [README.md](README.md); a
pre-release leaves them on the last stable version. It then commits
`release chart <version>` and tags
`chart-therealm-layout-argocd-<version>`.

Pushing the tag runs `chart.yaml`, which publishes
`oci://ghcr.io/therealm-tech/charts/therealm-layout-argocd:<version>`, then attests
its build provenance with [`actions/attest`](https://github.com/actions/attest)
and pushes the attestation to GHCR beside the chart. A chart release has no
GitHub release page. GHCR creates a package private: the
`therealm-layout-argocd` package is set to public in its package settings, so that
Helm and Argo CD pull it without credentials.
