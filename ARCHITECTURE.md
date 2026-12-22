# Architecture

## Overview

[SPEC.md](SPEC.md) defines the layout: which files exist, what they mean and
how the levels of an instance combine. It is normative; the rest of the
repository implements or illustrates it. The layout does not depend on the
system that deploys it; SPEC.md's Section 12, the Argo CD binding, holds what
a system that deploys it with Argo CD must also do, and the `argocd.yaml`
files that only such a system reads, one per level next to `app.yaml`.

[`charts/therealm-layout-argocd`](charts/therealm-layout-argocd) implements the layout and
its Argo CD binding.
A release of the chart covers one cluster and renders a single
`ApplicationSet`. Argo CD's ApplicationSet controller then reads the repo
catalogue and the repo platform with git generators and generates one
`Application` per instance of that cluster.

```mermaid
flowchart LR
  registry[("ghcr.io/therealm-tech/charts<br/>therealm-layout-argocd")]
  catalog[("repo catalogue<br/>apps/, lib/")]
  platform[("repo platform<br/>envs/, clusters/")]
  target["cluster, named by its Argo CD cluster Secret"]
  subgraph argocd["Argo CD"]
    root["root Application<br/>clusters/CLUSTER/root.yaml"]
    appset["ApplicationSet root-CLUSTER"]
    app["Application, one per instance"]
  end
  root -->|"pulls the chart, OCI"| registry
  root -->|"reads cluster.yaml as values"| platform
  root -->|"renders"| appset
  appset -->|"git files generators: app.yaml"| catalog
  appset -->|"git files generators: app.yaml"| platform
  appset -->|"generates"| app
  app -->|"source, lib/, values.yaml, extra-manifests/"| catalog
  app -->|"values.yaml, manifests/"| platform
  app -->|"deploys to"| target
```

[`examples/argocd/`](examples/argocd/) is a repository following the layout and
deployed with Argo CD, with both roles held by one repository. It is what the chart is rendered against, and what
[SPEC.md's Appendix A](SPEC.md#appendix-a-worked-example) describes.

[`trlctl`](https://github.com/therealm-tech/trlctl), which scaffolds and
validates repositories against the specification, lives in its own
repository.

## Components

- **[`templates/application-set.yaml`](charts/therealm-layout-argocd/templates/application-set.yaml)**
  builds the `ApplicationSet`: its generators, from `cluster`, `repo.catalog`
  and `repo.platform`, and its template, from the `application` values. It
  owns everything decided at Helm render time.
- **[`files/template.yaml`](charts/therealm-layout-argocd/files/template.yaml)** is
  the static part of the `ApplicationSet` template: the fields every
  `Application` has, whatever its effective `app.yaml`.
- **[`files/template-patch.yaml`](charts/therealm-layout-argocd/files/template-patch.yaml)**
  is the `templatePatch`: every field that depends on the effective
  `app.yaml`, which Argo CD renders once per instance.
- **[`templates/_helpers.tpl`](charts/therealm-layout-argocd/templates/_helpers.tpl)**
  writes the ApplicationSet expressions the other two need: the shortened
  names of SPEC.md Section 8.4, and the chart values declared as literals at
  the top of the patch.
- **`clusters/<cluster>/root.yaml`** is the bootstrap manifest of an Argo CD
  instance: one root `Application` per cluster it manages, each rendering the
  chart from the registry. The specification reserves the name and leaves its
  content to the deploying system; the example's
  [`root.yaml`](examples/argocd/clusters/mgmt-1/root.yaml) is one.

## Data flow

The resolution of SPEC.md Section 10 maps onto the generators as follows.

```mermaid
flowchart TB
  matrix["matrix"]
  instances["git files<br/>clusters/CLUSTER/envs/*/apps/*/*/app.yaml<br/>repo platform"]
  merge["merge, keyed on values.app"]
  catalogue["git files<br/>apps/APP/app.yaml<br/>repo catalogue"]
  env["git files<br/>envs/ENV/apps/APP/app.yaml<br/>repo platform"]
  clusterApp["git files<br/>clusters/CLUSTER/apps/APP/app.yaml<br/>repo platform"]
  argocdFiles["git files, one per level<br/>argocd.yaml, catalogue to instance<br/>repo catalogue, repo platform"]
  kustomization["git files<br/>apps/APP/extra-manifests/kustomization.yaml<br/>repo catalogue"]
  matrix -->|"first child: one parameter set per instance"| instances
  matrix -->|"second child: rendered once per instance"| merge
  merge -->|"base"| catalogue
  merge -->|"overrides the base"| env
  merge -->|"overrides both"| clusterApp
  merge -->|"then, least to most specific"| argocdFiles
  merge -->|"last"| kustomization
```

- **Instances.** The first matrix child lists every instance `app.yaml` of
  the cluster, at `repo.platform.revision`. `env`, `app` and `instance` come
  from the segments of the file's path, offset by the depth of
  `repo.platform.path`. Under Argo CD's default Git file globbing, `*` matches
  across `/`, so the instance pattern also catches `app.yaml` files nested
  under an instance's `docs/` or `manifests/`, or under an env's `docs/`. An
  `exclude` entry removes every match with five or more segments between
  `envs/` and `app.yaml`; under the opt-in doublestar globbing, where `*` stays
  within one segment, that entry matches nothing and the include alone is
  exact. Either way only instance files remain, whatever the controller's
  setting.
- **`app.yaml` levels.** For each instance, the merge child reads the
  catalogue, env and cluster×app `app.yaml` of its app. The catalogue file is
  the merge base: an instance of an app missing from the catalogue yields no
  parameter set, and no `Application`. A missing env or cluster×app file
  contributes nothing. The matrix then lays the instance's own `app.yaml` over
  the merged result. Both steps merge parameters recursively: nested mappings
  combine key by key, scalars, sequences and null are replaced whole.
- **Source.** The patch reads the effective `app` mapping, where a key
  holding null counts as unset: `chart` or `path`, `url` and `revision`, or
  the catalogue's URL and revision with the catalogue's layout root
  prepended to `path` when `url` is not set. A Helm
  source gets the four levels' `values.yaml` as value files, through `ref`
  sources named `catalog` and `platform`. A source `apps/<app>/jsonnet` gets
  the catalogue's `lib/` as its Jsonnet library path, and `lib/` among the
  `argocd.argoproj.io/manifest-generate-paths` of its `Application`, so a
  commit to a shared library refreshes the apps that can import it.
- **`argocd.yaml` levels.** The merge child also reads the `argocd.yaml` of
  each of the four levels, the instance's included, after the `app.yaml`
  files. They yield the `argocd` parameter, which no `app.yaml` holds, so the
  two files combine independently, as SPEC.md Section 10.5 requires. The
  project, the sync options, the namespace metadata and the ignored
  differences come from it; the patch reads it as an empty mapping when no
  level sets it or a level sets it to null.
- **A fixed project.** `application.project` writes the project literally in
  the `ApplicationSet`'s template instead of reading it from `argocd.yaml`.
  Argo CD hands a git generator the repository credentials scoped to the
  template's project only when that project is a literal, and a
  `templatePatch` cannot set a project: the patch fails an instance whose
  `argocd.yaml` names another one rather than deploying it elsewhere.
- **Extra manifests.** The last merge child reads
  `apps/<app>/extra-manifests/kustomization.yaml` from the repo catalogue, at
  `repo.catalog.revision`. When it exists, it sets the
  `extraManifestsKustomizationFile` parameter, and the file's own keys land
  beside it at the top level, where they shadow nothing: a Kustomization has
  no `app`, `argocd` or `values` key. When it is missing, it contributes
  nothing. Unless the effective `app` sets `extraManifests` to `false`, a
  source then deploys the extra manifests from the repo catalogue, at
  `repo.catalog.revision`: with that parameter, it points at
  `apps/<app>/extra-manifests/` with no type field, and Argo CD's detection
  builds it with Kustomize; without it, it points at `apps/<app>/`, filtered
  to `extra-manifests/*.yaml` at any depth. It is the same whatever the app's
  source is: a chart from a registry, a directory of another repository or
  one of the catalogue.
- **Instance manifests.** A last source points at the instance directory of
  the repo platform, filtered to its `manifests/` by `application.manifests`.

## Design decisions

- **Only Argo CD objects.** The chart renders an `ApplicationSet` and nothing
  else: resolution runs in Argo CD's own ApplicationSet controller and repo
  server, with no plugin, sidecar or controller of its own to deploy and
  keep compatible. The cost is that the merge semantics are those of the
  generators, and the specification's rules have to be expressible in them.
  Null is one of them: the generators let a null at a more specific level
  remove a key, and SPEC.md adopts that rather than have the patch merge
  the levels itself, from each level's `app` passed separately.
- **One release per cluster, no clusters generator.** Each release names its
  cluster, and every `Application` targets it by name through
  `destination.name`. A cluster missing from Argo CD shows up as failing
  `Application`s, rather than as no `Application`s at all.
  Each cluster's `cluster.yaml` stays its own values file, so two clusters can
  read different revisions of the repo catalogue.
- **Static template, dynamic patch.** `template` has a fixed structure: its
  values are templated, but a field cannot be added or left out per
  instance. `templatePatch` is a Go template rendered per instance, so every
  field that depends on the effective `app.yaml` lives there. Both live under `files/`,
  read verbatim, so Helm never evaluates the ApplicationSet syntax they hold.
- **Multi-source `Application`s.** One `Application` carries the app's source,
  the two `ref` sources its Helm values are read through, the app's
  `extra-manifests/` and the instance's `manifests/`. Each file is read from the repository and at the revision
  SPEC.md Section 4 assigns to it, without copying anything between
  repositories.
- **Jsonnet recognised by its path.** Argo CD only takes a Jsonnet library
  path through the source's `directory` field, and any `directory` turns off
  its detection of the source type: a Kustomize source given one is rendered
  as plain YAML. The chart sees `app.yaml`, not the content of the source
  directory, so it cannot tell a Jsonnet `manifests/` from a Kustomize one.
  SPEC.md reserves `apps/<app>/jsonnet` for Jsonnet, as it reserves
  `apps/<app>/charts/<chart>` for Helm, and the chart sets the library path
  on that path only. A Jsonnet source in `manifests/` keeps Argo CD's
  detection and has no shared libraries.
- **Manifest sources rooted at a directory that exists.** Argo CD fails an
  `Application` whose source `path` is missing, and most apps and instances
  have no `extra-manifests/` or `manifests/`. The two plain-manifest sources
  therefore point at `apps/<app>/` and at the instance directory, which exist
  for every instance since their `app.yaml` defines it, and select the files
  with `directory.include`. Argo CD matches `include` before it reads a file,
  and its `*` crosses `/`, so the rest of the directory, `app.yaml`,
  `values.yaml` or a chart, is never parsed as a manifest. A Kustomize
  `extra-manifests/` cannot be read that way: any `directory` field forces
  plain manifests, and Argo CD only detects Kustomize from a kustomization
  file directly in the source's `path`. Its source points at
  `apps/<app>/extra-manifests/` itself, and only when a git files generator
  has found the `kustomization.yaml` there, which SPEC.md makes the one file
  that decides the directory's type. That generator reads the same
  repository and revision as the source, so the two agree once the
  `ApplicationSet` has seen the commit.
- **A published chart.** The chart is released as a public OCI artefact, so a
  repository following the layout depends on a pinned chart version rather
  than on a copy of the chart, and Argo CD pulls it without credentials.

## Invariants and constraints

- SPEC.md is the reference: where the chart and the specification disagree,
  the chart is wrong.
- Every generated `Application` deploys to the release's cluster: no content
  of either repository may change its destination cluster.
- The default `Application` and Helm release names follow SPEC.md
  Sections 8.4 and 12.1: at most `names.maxLength` characters, shortened with
  a SHA-256 suffix past it.

## Limitations

- The chart does not validate the layout: a file that breaks a MUST of
  SPEC.md surfaces as an `Application` that fails to generate or to sync, not
  as an error naming the rule. `trlctl validate` is where the rules are
  checked.
- An instance whose app is missing from the catalogue generates no
  `Application` and reports no error.
- Shared Jsonnet libraries reach only sources held by the repo catalogue.
  Argo CD resolves a Jsonnet library path in the repository of the source,
  so a source whose `url` names another repository cannot read the
  catalogue's `lib/`.
