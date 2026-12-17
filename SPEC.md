# The THEREALM GitOps Repository Layout

| | |
|---|---|
| Category | Project specification |
| Scope | Repository layout for GitOps deployments to Kubernetes clusters |
| Version | 2.0 |

## Abstract

This document specifies where the files that describe deployments to
Kubernetes clusters live, what each file means, and how files at different
levels combine into the description of one deployed instance. It defines two
roles, the repo catalogue and the repo platform, which one repository may
hold together. The layout does not depend on the system that deploys it;
its binding to Argo CD (Section 12) applies only to a system that deploys it
with Argo CD. Everything that operates on the layout (installing the
deploying system, synchronising instances, validating files) is outside its
scope, except for what a deploying system deploys and how it names it
(Sections 8.4, 10.4, 12), and the version of this document a system states
it implements.

## Status of This Memo

This document is the specification of this project. It is normative for
any repository that claims to follow the THEREALM layout; for any system
that deploys such a repository, on what it deploys and how it names it
(Sections 8.4, 10.4), and, when it deploys it with Argo CD, on Section 12;
and for any system that deploys or validates such a repository, on the
version it states. It is not an IETF document and makes
no claim to be one. Distribution of this memo is unlimited.

Each version of this document is numbered MAJOR.MINOR, as its header
shows. A repository conforms to a version when it meets every requirement
that version places on a repository. A version increments MINOR when every
repository that conforms to the previous version also conforms to it and
deploys the same content under it (Section 10.4), and when it changes no
requirement on a system that deploys or validates the layout; it increments
MAJOR, resetting MINOR to 0, otherwise. A system that deploys or validates
repositories following the layout MUST state the version of this document
it implements. A repository that conforms to version X.Y therefore conforms
to every later version X.Z, and deploys the same content under it.

## Table of Contents

1. [Introduction](#1-introduction)
2. [Requirements Language](#2-requirements-language)
3. [Terminology](#3-terminology)
4. [Repositories and Revisions](#4-repositories-and-revisions)
5. [Names](#5-names)
6. [The Repo Catalogue](#6-the-repo-catalogue)
7. [The Repo Platform](#7-the-repo-platform)
8. [The `app.yaml` File](#8-the-appyaml-file)
9. [The `cluster.yaml` File](#9-the-clusteryaml-file)
10. [Resolution of an Instance](#10-resolution-of-an-instance)
11. [Documentation](#11-documentation)
12. [Argo CD Binding](#12-argo-cd-binding)
13. [Security Considerations](#13-security-considerations)
14. [IANA Considerations](#14-iana-considerations)
15. [References](#15-references)
- [Appendix A. Worked Example](#appendix-a-worked-example)

## 1. Introduction

The layout separates three concerns:

- **what** can be deployed: the catalogue of applications, with their
  sources and default configuration;
- **how** an application is configured in a given environment;
- **where** it is actually deployed: on which cluster, in which environment,
  under which instance name.

Each concern has its own directory tree; `clusters/` also carries the
configuration specific to a cluster (Sections 7.2, 9). An application is
deployed only where an instance declares it. No level other than the
instance deploys anything by itself.

A file or directory that this document does not specify has no meaning in
the layout and is not read, except as part of the content of a source or
of a Kustomize `extra-manifests/` (Sections 3, 6.8, 8.2). Dependencies and documentation files describe the layout
to its readers and change nothing it deploys (Sections 8.5, 11).

The layout does not depend on the system that deploys it. What a system
needs only because it deploys the layout with a given tool is specified
apart, in a binding to that tool: Section 12 is the binding to Argo CD.

## 2. Requirements Language

The key words "MUST", "MUST NOT", "REQUIRED", "SHALL", "SHALL NOT",
"SHOULD", "SHOULD NOT", "RECOMMENDED", "NOT RECOMMENDED", "MAY", and
"OPTIONAL" in this document are to be interpreted as described in BCP 14
[RFC2119] [RFC8174] when, and only when, they appear in all capitals, as
shown here.

## 3. Terminology

- **Repo catalogue**: The role of providing `apps/` and `lib/`, and the
  documentation of the catalogue (Section 4), held by a repository at a
  layout root. Each cluster names the repository and layout
  root that hold it (Section 9).

- **Repo platform**: The role of providing `envs/` and `clusters/`, and the
  documentation of the platform (Section 4), held by a repository at a
  layout root. Each cluster names the repository and
  layout root that hold it (Section 9).

- **Layout root**: The directory of a repository under which a role's part
  of the layout starts. Paths under `apps/` and `lib/` are relative to the
  repo catalogue's layout root; paths under `envs/` and `clusters/` are
  relative to the repo platform's. `path` set together with `url` is
  relative to the root of that repository (Section 8.2); `repo.catalog.path` and
  `repo.platform.path` are relative to the root of their repository
  (Section 9).

- **Catalogue**: The set of apps of a repo catalogue (Section 6.1).

- **App**: An entry of the catalogue, identified by its name `<app>`.

- **Env (environment)**: A name grouping instances, which can carry
  overrides under `envs/<env>/apps/` and documentation under `envs/<env>/`.

- **Deploying system**: A system that deploys the instances of a repository
  following the layout to their clusters.

- **Deployment unit**: The object through which the deploying system deploys
  one instance and tracks its state. It MAY group several objects of the
  deploying system. Section 12.1 names it for Argo CD.

- **Binding**: The requirements that apply, on top of the rest of this
  document, to a deploying system that deploys the layout with a given tool,
  and the binding file that only such a system reads (Section 10.5).

- **Binding file**: The file a binding defines at each level, in the
  directory of the level (Section 10.5).

- **Cluster**: A Kubernetes cluster known to the deploying system,
  identified by its name `<cluster>`, which is the name the deploying system
  knows it by.

- **Cluster×app**: The level `clusters/<cluster>/apps/<app>/` (Section 7.2).

- **Instance**: One deployment of one app in one env on one cluster,
  identified by the tuple (`<cluster>`, `<env>`, `<app>`, `<instance>`).
  Each instance corresponds to one deployment unit of the deploying system.

- **Level**: One of the four places an instance's configuration is read
  from, from least to most specific: catalogue, env, cluster×app, instance.
  The catalogue level is named after the catalogue: it is
  `apps/<app>/app.yaml` and `apps/<app>/values.yaml` in the repo catalogue.

- **Set**: A field of `app.yaml`, `cluster.yaml` or a binding file is set
  when its key is present with a non-null value. A key with a null value is
  equivalent to an absent key, except that in an `app.yaml` level or a
  binding file it removes the value the less specific levels set
  (Sections 10.2, 10.5).

- **Plain manifests**: Kubernetes manifests deployed as they are written,
  with no Helm, Kustomize or Jsonnet processing.

- **Source**: What an app deploys besides its extra manifests: a Helm
  chart, or a Kustomize, Jsonnet or plain-manifests directory, designated by
  `chart` or `path` (Section 8.2), together with the files those tools read
  from it and, for a source `apps/<app>/jsonnet`, the libraries of `lib/` it
  imports (Section 6.7).

- **Extra manifests**: The manifests of `apps/<app>/extra-manifests/`,
  plain or built with Kustomize, which every instance of the app deploys
  alongside its source, whatever that source is, unless its effective
  configuration sets `extraManifests` to false (Section 6.8).

- **Documentation file**: A file that Section 11.1 lists as documentation
  of a role, an app, an env, a cluster, an env on a cluster, a level or an
  instance. It changes nothing that is deployed. A file of a source, such as
  a chart's own `README.md`, is not one.

- **Effective configuration**: The `app` mapping that results from combining
  the `app.yaml` files of an instance's levels (Section 10.2).

- **Effective revision**: The revision the app's source is read at:
  `revision` of the effective configuration when `url` is set,
  `repo.catalog.revision` when it is not (Section 8.2).

- **Held by the repo catalogue**: Said of a source whose effective
  configuration sets `path` and does not set `url`: its `path` is under
  `apps/<app>/` and it is read at `repo.catalog.revision` (Section 8.2). A
  source whose `url` names the repository of the repo catalogue is not held
  by it.

## 4. Repositories and Revisions

For a given cluster, the layout has two roles, the repo catalogue and the
repo platform, each held by a repository. One repository MAY hold both
roles. When distinct repositories hold them, the repo catalogue can be
public while the repo platform is confidential.

Each role has a layout root. The layout root MAY be the root of the
repository that holds the role; it MAY also be a subdirectory, which lets a
repository hold the layout next to unrelated content. When one repository
holds both roles, both layout roots MAY be the same directory.

The repo catalogue provides, under its layout root:

```text
apps/
lib/
README.md     OPTIONAL  documentation of the repo catalogue (Section 11)
docs/         OPTIONAL  documentation of the repo catalogue (Section 11)
```

The repo platform provides, under its layout root:

```text
envs/
clusters/
README.md     OPTIONAL  documentation of the repo platform (Section 11)
docs/         OPTIONAL  documentation of the repo platform (Section 11)
```

When both roles share a layout root, its `README.md` and `docs/` document
both, and they are files of the repo platform: they are read at
`repo.platform.revision`, which the repo platform controls.

Each cluster states in its `cluster.yaml` (Section 9) which repo catalogue
and which repo platform it reads, and at which revisions. For an instance on
that cluster:

- `apps/<app>/app.yaml`, `apps/<app>/values.yaml`, the binding files of
  `apps/<app>/` (Section 10.5), `apps/<app>/extra-manifests/`
  (Section 6.8) and the documentation files of the repo catalogue
  (Section 11.1), other than those of a layout root it shares with
  the repo platform, are read from the repo catalogue at
  `repo.catalog.revision`;
- the app's source is read at its effective revision (Section 8.2). A
  source held by the repo catalogue is therefore always read at
  `repo.catalog.revision`, the same revision as the catalogue level files.
  Everything that belongs to the source, such as a chart's own `values.yaml`, or
  `apps/<app>/manifests/` or `apps/<app>/jsonnet/` when it is the source
  (Sections 6.5, 6.6), is read with it, and so are the shared libraries of
  `lib/` that a source `apps/<app>/jsonnet` imports (Section 6.7);
- every other file of the repo platform that the layout reads, except
  `clusters/<cluster>/cluster.yaml` and `clusters/<cluster>/root.yaml`, is
  read from the repo platform at `repo.platform.revision`.

## 5. Names

`<app>`, `<env>`, `<cluster>` and `<instance>` are directory names. Each
MUST be a valid DNS label as defined in Section 2.1 of [RFC1123], restricted
to lowercase: lowercase letters, digits and `-`, starting and ending with a
letter or a digit, at most 63 characters.

The names `cluster.yaml`, `root.yaml`, `README.md`, `BOOTSTRAP.md`, `docs`,
`apps` and `envs` are reserved directly under `clusters/<cluster>/`. The
layout assigns a meaning to `cluster.yaml` (Section 9), `README.md`,
`BOOTSTRAP.md` and `docs/` (Section 11), `apps/` (Section 7.2) and `envs/`
(Section 7.3).
It reserves the OPTIONAL file `root.yaml` for bootstrapping the deploying
system; its content is outside the scope of this document. Any other file or directory
directly under `clusters/<cluster>/` has no meaning in the layout.

The names `README.md`, `docs` and `apps` are reserved directly under
`envs/<env>/` and directly under `clusters/<cluster>/envs/<env>/`. The
layout assigns a meaning to `README.md` and `docs/` (Section 11) and to
`apps/` (Sections 7.1, 7.3). Any other file or directory directly under
`envs/<env>/` or `clusters/<cluster>/envs/<env>/` has no meaning in the
layout. Apps are grouped under `apps/` there, as under
`clusters/<cluster>/`, so that no name of the layout collides with the name
of an app.

## 6. The Repo Catalogue

```text
apps/
  <app>/
    app.yaml          defines the app (Section 6.1)
    values.yaml       OPTIONAL
    <binding>.yaml    OPTIONAL  binding file (Section 10.5)
    README.md         OPTIONAL  documentation (Section 11)
    docs/             OPTIONAL  documentation (Section 11)
    charts/
      <chart>/        OPTIONAL  Helm chart
    jsonnet/          OPTIONAL  Jsonnet importing the shared libraries
    manifests/        OPTIONAL  plain manifests, Kustomize or Jsonnet
    extra-manifests/  OPTIONAL  plain manifests or Kustomize, deployed alongside the source (Section 6.8)
lib/                  OPTIONAL  Jsonnet libraries of the apps/<app>/jsonnet sources (Section 6.7)
```

### 6.1. Membership

An app is part of the catalogue if and only if `apps/<app>/app.yaml` exists
at `repo.catalog.revision` (Section 4). A directory under `apps/` without
`app.yaml` is not an app, and nothing it contains is read.

### 6.2. `apps/<app>/app.yaml`

The catalogue level of the app's configuration (Section 8). It MUST set
exactly one of `chart` and `path`. Every field, `chart`, `path` and `url`
included, MAY be set at any level; the constraints of Section 8.2 apply to
the effective configuration.

### 6.3. `apps/<app>/values.yaml`

The catalogue level of the app's Helm values. It applies only when the
app's source is a Helm chart (Section 8.3).

### 6.4. `apps/<app>/charts/<chart>/`

A Helm chart stored under `apps/<app>/`. An app uses it by setting `path`
to `apps/<app>/charts/<chart>` with no `url`. An app MAY hold several
charts; only the one designated by `path` is deployed.

### 6.5. `apps/<app>/manifests/`

The source of a non-Helm app held by the repo catalogue, designated by
setting `path` to `apps/<app>/manifests` with no `url`. `manifests/` has a
meaning only as the target of `path`; when the app's source is elsewhere,
`apps/<app>/manifests/` is not read: manifests deployed alongside a source,
whatever it is, belong in `apps/<app>/extra-manifests/` (Section 6.8). The
type of `manifests/` is decided by the rules of Section 8.3. A Jsonnet
source in `manifests/` does not have `lib/` on its library search path
(Section 6.7); a Jsonnet source that imports shared libraries lives in
`apps/<app>/jsonnet/` instead.

### 6.6. `apps/<app>/jsonnet/`

The source of a Jsonnet app held by the repo catalogue whose files import
the shared libraries of `lib/`, designated by setting `path` to
`apps/<app>/jsonnet` with no `url`. The source is Jsonnet by its path
(Section 8.3): `jsonnet/` MUST contain at least one `*.jsonnet` file
directly in it, and MUST NOT contain a kustomization file. `jsonnet/` has a
meaning only as the target of `path`; when the app's source is elsewhere,
`apps/<app>/jsonnet/` is not read.

### 6.7. `lib/`

Jsonnet [JSONNET] libraries shared by the `apps/<app>/jsonnet` sources of the
catalogue. `lib/` is
the library search path of every source `apps/<app>/jsonnet`, and of no
other source. An import in such a source resolves, in order, relative to
the directory of the importing file, relative to `lib/`, then relative to
`apps/<app>/jsonnet/`: a library `lib/<file>.libsonnet` is imported as
`import '<file>.libsonnet'`, from any depth. Libraries MAY import one
another the same way.

`lib/` is read at `repo.catalog.revision`, the revision of the sources
that import it (Section 4). A file of `lib/` has an effect only through the
sources that import it; nothing in `lib/` is deployed by itself.

### 6.8. `apps/<app>/extra-manifests/`

The extra manifests of the app: manifests that every instance of the app
deploys alongside its source, whatever that source is, a chart from a
Helm chart repository or an OCI registry included. They hold what every
instance needs and the source does not render, such as NetworkPolicies
that, carrying no namespace, land in the namespace of each instance
(Section 8.4), without a copy in the `manifests/` of each instance
(Section 7.3).

`extra-manifests/` is a Kustomize directory if it contains
`kustomization.yaml` directly in it, and a plain-manifests directory
otherwise. Either way, it is read from the repo catalogue at
`repo.catalog.revision`, like `apps/<app>/app.yaml`, whatever the effective
revision of the source (Section 4).

In a plain-manifests directory, the extra manifests are the `.yaml` files at
any depth under `apps/<app>/extra-manifests/`. Files with other extensions
are not read. The directory MUST NOT contain, at any depth, a kustomization
file (Section 8.3).

In a Kustomize directory, the extra manifests are the resources that
`kustomize build` [KUSTOMIZE] renders from `apps/<app>/extra-manifests/`: a
file it does not read, whatever its extension, is not deployed. The
directory MUST NOT contain `kustomization.yml` or `Kustomization` directly
in it. A kustomization file below it is read only when the kustomization
directly in it reaches it, directly or through another one, as a resource,
a component, a generator, a transformer or a validator. The kustomization
directly in it, and every one it reaches:

- MUST build with the default options of `kustomize build`, which rule out
  `helmCharts` and exec or KRM-function plugins; Kustomize's built-in
  generators and transformers MAY be used;
- MUST reference only files and directories under
  `apps/<app>/extra-manifests/`, and no remote resource;
- MUST NOT set its `namespace` field nor use a `NamespaceTransformer`, which
  would override the namespace of each instance (Section 8.4) and the one a
  resource carries. A resource MAY carry its own namespace, in its manifest
  or through the `namespace` of a generator, as a plain extra manifest may.

An instance deploys the extra manifests of its app unless its effective
configuration sets `extraManifests` to false (Section 8.1). For each
instance that deploys them, the extra manifests MUST NOT declare a resource
that the instance's source also renders, with the Helm release name the
deploying system chooses (Section 8.4) when the source is a Helm chart, nor
a resource that a manifest of the instance's `manifests/` declares
(Section 7.3). In a Kustomize directory, the resources they declare are
those `kustomize build` renders, under the names it gives them.

`apps/<app>/manifests/` is never deployed alongside a source: it is a source
or it is not read (Section 6.5). `extra-manifests/` is deployed alongside the
source even when that source is `apps/<app>/manifests`.

## 7. The Repo Platform

```text
envs/
  <env>/
    README.md                  OPTIONAL  documentation (Section 11)
    docs/                      OPTIONAL  documentation (Section 11)
    apps/
      <app>/                   env level
        app.yaml               OPTIONAL
        values.yaml            OPTIONAL
        <binding>.yaml         OPTIONAL  binding file (Section 10.5)
        README.md              OPTIONAL  documentation (Section 11)
        docs/                  OPTIONAL  documentation (Section 11)
clusters/
  <cluster>/
    cluster.yaml               REQUIRED (Section 7.4)
    root.yaml                  OPTIONAL, reserved (Section 5)
    README.md                  OPTIONAL  documentation (Section 11)
    BOOTSTRAP.md               OPTIONAL  documentation (Section 11)
    docs/                      OPTIONAL  documentation (Section 11)
    apps/
      <app>/                   cluster×app level
        app.yaml               OPTIONAL
        values.yaml            OPTIONAL
        <binding>.yaml         OPTIONAL  binding file (Section 10.5)
        README.md              OPTIONAL  documentation (Section 11)
        docs/                  OPTIONAL  documentation (Section 11)
    envs/
      <env>/
        README.md              OPTIONAL  documentation (Section 11)
        docs/                  OPTIONAL  documentation (Section 11)
        apps/
          <app>/
            <instance>/
              app.yaml         defines the instance, MAY be empty (Section 7.3)
              values.yaml      OPTIONAL
              <binding>.yaml   OPTIONAL  binding file (Section 10.5)
              README.md        OPTIONAL  documentation (Section 11)
              docs/            OPTIONAL  documentation (Section 11)
              manifests/       OPTIONAL  plain manifests
```

### 7.1. Environments

`envs/<env>/apps/<app>/app.yaml` and `envs/<env>/apps/<app>/values.yaml`
are the env level of the app's configuration and Helm values. Both are
OPTIONAL. An env with no override needs no directory under `envs/`. A file
under `envs/<env>/apps/<app>/` has no effect unless an instance of `<app>`
in `<env>` exists.

### 7.2. Cluster×app

`clusters/<cluster>/apps/<app>/app.yaml` and
`clusters/<cluster>/apps/<app>/values.yaml` are the cluster×app level: they
apply to every instance of `<app>` on `<cluster>`, whatever its env. Both are
OPTIONAL. A file under `clusters/<cluster>/apps/<app>/` has no effect unless
an instance of `<app>` on `<cluster>` exists.

### 7.3. Instances

An instance exists if and only if
`clusters/<cluster>/envs/<env>/apps/<app>/<instance>/app.yaml` exists. Its
content is the instance level of the configuration and MAY be empty: an
empty file deploys the instance with the configuration resolved from the
other levels.

`clusters/<cluster>/envs/<env>/`, `clusters/<cluster>/envs/<env>/apps/` and
`clusters/<cluster>/envs/<env>/apps/<app>/` only group instances: they are
not levels of the configuration. Directly in
`clusters/<cluster>/envs/<env>/`, only `apps/` and the documentation of the
env on the cluster, `README.md` and `docs/`, have a meaning (Sections 5,
11); a file directly in either of the other two has no meaning in the
layout.

`<app>` MUST be an app of the repo catalogue read by `<cluster>`, at
`repo.catalog.revision` (Section 6.1). `<env>` is
any name allowed by Section 5; no file under `envs/<env>/` is required.

`values.yaml` in the instance directory is the instance level of the Helm
values.

`manifests/` in the instance directory holds plain manifests deployed by the
same instance, alongside the app's source: the `.yaml` files at any depth
under it. Files with other extensions are not read. Unlike the
plain-manifests rule of Section 8.3, which takes only the files directly in
the directory, this rule includes subdirectories. `manifests/` MUST NOT
contain, at any depth, a kustomization file (Section 8.3), and a manifest
under it MUST NOT declare a resource that the app's source also renders,
with the Helm release name the deploying system chooses (Section 8.4) when
the source is a Helm chart, nor one that the extra manifests the instance
deploys declare (Section 6.8).

### 7.4. Clusters

`clusters/<cluster>/cluster.yaml` is REQUIRED for every
`clusters/<cluster>/` directory (Section 9).

## 8. The `app.yaml` File

### 8.1. Structure

An `app.yaml` file is a YAML [YAML] document whose only root key is `app`.
It MUST NOT contain any other root key. An empty file, or a file whose `app`
key holds an empty mapping, contributes nothing to the effective
configuration. A file whose `app` key is null discards the `app` mappings of
the less specific levels (Section 10.2); `app:` with no value after it is
null [YAML], not an empty mapping.

| Field | Type | Meaning |
|---|---|---|
| `url` | string | Repository of the app's source (Section 8.2). |
| `chart` | string | Name of a Helm chart in the repository `url`. |
| `path` | string | Directory of the app's source (Section 8.2). |
| `revision` | string | Chart version when `chart` is set; Git revision of `url` when `path` and `url` are set. MUST NOT be set when `url` is not set (Section 8.2). |
| `namespace` | string | Namespace the instance deploys into. |
| `dependencies` | mapping | Instances the instance depends on (Section 8.5). |
| `extraManifests` | boolean | Whether the instance deploys the extra manifests of its app (Section 6.8). Not set means it does. |
| `sbom` | mapping | Charts and container images the instance runs that its deployed content does not name (Section 8.6). |

Except as Section 6.2 requires for the catalogue level, every field is
OPTIONAL at a given level. The constraints below apply to the effective
configuration (Section 10). `url`, `chart`, `path`, `revision` and
`namespace`, when set in the effective configuration, MUST be non-empty;
`extraManifests`, when set in it, MUST be a YAML boolean, `true` or `false`
[YAML].
Keys of `app` other than those in the table have no meaning in the layout
and are not read. A field of type string holds a YAML string: a
value YAML would read as a number, such as the chart version `1.10`, which
it reads as the number 1.1, MUST be quoted (`revision: "1.10"`) [YAML].

### 8.2. Source

Exactly one of `chart` and `path` MUST be set.

A repository URL, in `url` and in `cluster.yaml` (Section 9), is written as
follows: an OCI registry without a scheme (`<host>/<path>`); an HTTP(S) Helm
chart repository with its scheme (`https://...`); a Git repository in a Git
URL form that the deploying system accepts.

When `chart` is set, `url` and `revision` MUST be set, `url` MUST be a Helm
chart repository or an OCI registry, and `revision` is the chart version.

When `path` is set and `url` is not, the source is held by the repo
catalogue and `path` is relative to its layout root. `path` MUST then be
`apps/<app>/charts/<chart>`, `apps/<app>/jsonnet` or `apps/<app>/manifests`,
where `<app>` is the instance's own app. `revision` MUST NOT be set when
`url` is not set; the source is then read at `repo.catalog.revision`
(Section 9), and the catalogue is pinned only through that field. A source
held by the repo catalogue MUST NOT read files of the repo catalogue
outside `apps/<app>/`, except that a source `apps/<app>/jsonnet` reads the
libraries of `lib/` it imports (Section 6.7).

When `path` and `url` are set, `url` MUST be a Git repository, `path` is
relative to its root, and `revision` MUST be set.

When `url` is set, `revision` selects the revision of the app's source
only. Every level file listed in Section 10.1, and every binding file
(Section 10.5), is read at the revision Section 4 assigns to it, whatever
`revision` is.

### 8.3. Source type

The source is a Helm chart if and only if `chart` is set, or `url` is not
set and `path` is `apps/<app>/charts/<chart>`. A directory designated by
`path` MUST NOT contain a `Chart.yaml` unless `url` is not set and `path` is
`apps/<app>/charts/<chart>`.

The source is Jsonnet, whatever its content, if `url` is not set and `path`
is `apps/<app>/jsonnet`. It is evaluated as rule 2 below describes, with the
library search path of Section 6.7.

Any other source is Kustomize, Jsonnet or plain manifests, decided by the
content of the directory designated by `path`, as it is at the source's
revision, whether that directory is `apps/<app>/manifests/` or a directory
of another repository:

1. **Kustomize** [KUSTOMIZE] if it contains a kustomization file directly
   in it (`kustomization.yaml`, `kustomization.yml` or `Kustomization`), which
   MAY reference remote bases;
2. otherwise **Jsonnet** [JSONNET] if it contains `*.jsonnet` files directly
   in it. Each of them is evaluated to one manifest or an array of
   manifests, and the `.yaml` files directly in the directory are deployed
   alongside as plain manifests. Other files, directly in the directory or
   below it, are read only through Jsonnet imports;
3. otherwise **plain manifests**: the `.yaml` files directly in that
   directory. Files in its subdirectories, and files with other extensions,
   are not read.

A plain-manifests `.yaml` file, here, in an app's plain-manifests
`extra-manifests/` (Section 6.8) or in an instance's `manifests/`
(Section 7.3), MAY contain several YAML documents.

`values.yaml` files of the levels apply to Helm sources only. For any other
source type, they are not read.

### 8.4. Namespace and Names

When `namespace` is set, it is the Helm release namespace and the
namespace of every namespaced resource that does not carry its own; a
resource that carries a namespace keeps it. When it is not set, the instance
has no default namespace: every namespaced resource it deploys MUST carry
its own namespace.

The layout assigns no Helm release name; the deploying system chooses it.
The layout assigns no name to the deployment unit of an instance; the
deploying system chooses it.

The Helm release name, as chosen by the deploying system, MUST be at most
53 characters, Helm's release name limit.

When the Helm release name, or a name that a binding limits to 53
characters (Section 12.1), is built from `<cluster>`, `<env>`, `<app>` and
`<instance>` and exceeds 53 characters, it SHOULD be shortened as follows:
take its first 44 characters, remove any trailing `-`, append `-`, then
append the first 8 characters of the lowercase hexadecimal SHA-256 [RFC6234]
digest of the full name, encoded in UTF-8. The result is at most 53
characters, and names that share their first 44 characters differ by their
digest. For example, `prod-eu-west-1-production-kube-prometheus-stack-default`
(55 characters) becomes `prod-eu-west-1-production-kube-prometheus-st-c3a6b83a`
(53 characters).

### 8.5. Dependencies

`dependencies` declares the instances an instance depends on, on its own
cluster and in its own env. It is a mapping whose keys are app names and
whose values are mappings, which MAY be empty:

| Field | Type | Meaning |
|---|---|---|
| `instance` | string | Instance of the app depended on. OPTIONAL. |

For the instance (`<cluster>`, `<env>`, `<app>`, `<instance>`), an entry
`<dep>` set in the effective configuration designates the instances
(`<cluster>`, `<env>`, `<dep>`, `<i>`) that exist (Section 7.3): every one
of them when `instance` is not set, only the one whose `<i>` is `instance`
when it is. Keys of an entry other than `instance` have no meaning in the
layout and are not read.

- Each entry set in the effective configuration MUST designate at least one
  instance: an app deployed outside the layout therefore cannot be one.
- An instance MUST NOT be reached from itself by following, from each
  instance, the instances its entries designate: an instance does not depend
  on itself, directly or through others.

`dependencies` and its entries are mappings, so they combine across levels
key by key (Section 10.2): a level adds an entry, changes its `instance` or
removes it with null, without repeating the entries of the levels below it.
An entry that designates every instance of its app is written with an empty
mapping, `<dep>: {}`, or, over a less specific level that sets `instance`,
with `instance: null`: an empty mapping combines with the entry below it and
leaves its `instance` in place. `<dep>:` with no value after it is null,
which removes the entry [YAML]:

```yaml
app:
  dependencies:
    cert-manager: {}
    postgres:
      instance: main
```

Dependencies change nothing an instance deploys (Section 10.4). The layout
does not order the deployment of instances.

### 8.6. Software Bill of Materials

`sbom` declares the Helm charts and container images an instance runs that
its deployed content (Section 10.4) does not name: an image that an operator
of the instance reads from a custom resource or from a configuration of its
own, or that its code pulls; a chart that an operator installs. A system
that lists what an instance runs, such as a software bill of materials, adds
them to what it finds in the deployed content. It is a mapping whose fields
are OPTIONAL:

| Field | Type | Meaning |
|---|---|---|
| `images` | mapping | Container images, keyed by image name. |
| `charts` | mapping | Helm charts, keyed by chart name. |

The key of an entry of `images` is an image name: an image reference
without its tag and digest, as a container's `image` field would write it,
such as `ghcr.io/kubeflow/katib/suggestion-optuna`. Its value is a string:
the image's tag, its digest (`<algorithm>:<encoded>`), or both as
`<tag>@<digest>`. The value of an entry of `charts` is a mapping:

| Field | Type | Meaning |
|---|---|---|
| `url` | string | Helm chart repository or OCI registry the chart is pulled from, written as in Section 8.2. |
| `version` | string | Chart version. |

```yaml
app:
  sbom:
    images:
      ghcr.io/kubeflow/katib/suggestion-optuna: v0.19.0
      ghcr.io/kubeflow/katib/file-metrics-collector: v0.19.0
    charts:
      cilium:
        url: https://helm.cilium.io
        version: "1.16.1"
```

`sbom`, `images`, `charts` and the entries of `charts` are mappings, so
they combine across levels key by key (Section 10.2): a level adds an image,
changes its version or removes it with null, without repeating the entries
of the levels below it.

This section places no requirement on a repository. In the effective
configuration, an `sbom`, `images` or `charts` that is not a mapping, an
entry of `images` whose value is not a non-empty string, and an entry of
`charts` that is not a mapping whose `url` and `version` are non-empty
strings have no meaning in the layout and are not read, nor are keys of
`sbom` and of an entry of `charts` other than those above. A version YAML
reads as a number is not a string: quoted, `version: "1.10"`, it is read
[YAML]. A system that reads `sbom` MAY report what it does not read.

`sbom` changes nothing an instance deploys (Section 10.4). The layout does
not check it against what the instance runs: what it leaves out is not
listed.

## 9. The `cluster.yaml` File

`clusters/<cluster>/cluster.yaml` is a YAML document whose only root key is
`repo`. It MUST NOT contain any other root key. It states which
repositories hold the repo catalogue and the repo platform of the cluster,
and at which revisions they are read:

| Field | Type | Meaning |
|---|---|---|
| `repo.catalog.url` | string | URL of the Git repository holding the repo catalogue, in the Git form of Section 8.2. REQUIRED. |
| `repo.catalog.revision` | string | Revision at which `apps/<app>/app.yaml`, `apps/<app>/values.yaml`, the binding files of `apps/<app>/` (Section 10.5), `apps/<app>/extra-manifests/` (Section 6.8), the documentation files of the repo catalogue (Section 11.1), every source held by the repo catalogue and `lib/` are read. REQUIRED. |
| `repo.catalog.path` | string | Layout root of the repo catalogue. OPTIONAL; not set or empty means the repository root. |
| `repo.platform.url` | string | URL of the Git repository holding the repo platform, in the Git form of Section 8.2. REQUIRED. |
| `repo.platform.revision` | string | Revision at which the files of the repo platform are read, except `cluster.yaml` and `root.yaml` (Section 4). REQUIRED. |
| `repo.platform.path` | string | Layout root of the repo platform. OPTIONAL; not set or empty means the repository root. |

Keys under `repo` other than those in the table have no meaning in the
layout and are not read. `repo.platform` MUST designate the repository and
layout root that hold this `cluster.yaml`. The revision at which
`cluster.yaml` itself is read is outside the scope of this document.

## 10. Resolution of an Instance

### 10.1. Levels

The configuration of the instance (`<cluster>`, `<env>`, `<app>`,
`<instance>`) is read from four levels, from least to most specific:

| Level | `app.yaml` | `values.yaml` | Repository |
|---|---|---|---|
| catalogue | `apps/<app>/app.yaml` | `apps/<app>/values.yaml` | repo catalogue |
| env | `envs/<env>/apps/<app>/app.yaml` | `envs/<env>/apps/<app>/values.yaml` | repo platform |
| cluster×app | `clusters/<cluster>/apps/<app>/app.yaml` | `clusters/<cluster>/apps/<app>/values.yaml` | repo platform |
| instance | `clusters/<cluster>/envs/<env>/apps/<app>/<instance>/app.yaml` | `clusters/<cluster>/envs/<env>/apps/<app>/<instance>/values.yaml` | repo platform |

A missing file contributes nothing. The catalogue and instance `app.yaml`
files define the app and the instance (Sections 6.1, 7.3); every other level
file is optional.

### 10.2. Effective `app.yaml`

The effective configuration is the catalogue `app` mapping, overridden in
turn by the env, cluster×app and instance `app` mappings:

- when a key holds a mapping at both levels, the two mappings are combined
  key by key, recursively;
- otherwise, a key present at the more specific level replaces the value at
  the less specific one. Scalars and sequences are replaced as a whole: a
  sequence is never concatenated with the sequence of another level.
  `false`, an empty sequence and null replace the value below them like any
  other value.

A null value therefore removes a key that a less specific level sets: the
key is not set in the effective configuration unless a more specific level
sets it again. The same holds for `app` itself: a level whose `app` key is
null discards the `app` mappings of the less specific levels, and the
effective configuration is made of the more specific levels only.

A more specific level can replace or remove any value that a less
specific level sets. An app whose catalogue `app.yaml` sets `chart` becomes a
`path` app at a level that sets `chart` to null and sets `path`, and that
sets `url` and `revision` to values valid for a `path` or to null (Section
8.2).

### 10.3. Effective Helm values

For a Helm source, the values files of the four levels are passed to Helm in
order, catalogue first and instance last, and combined with Helm's own
semantics [HELM], including for null values. The chart's own `values.yaml`
is the base they all override.

### 10.4. Deployed content

An instance deploys, to the cluster `<cluster>`, into the namespace of its
effective configuration when one is set (Section 8.4):

- the app's source, rendered according to its type (Section 8.3), with the
  effective Helm values when it is a Helm chart;
- the extra manifests of the app, unless the effective configuration sets
  `extraManifests` to false (Section 6.8);
- the plain manifests of the instance's `manifests/` directory, if any
  (Section 7.3).

Its dependencies (Section 8.5), its `sbom` (Section 8.6) and its
documentation files (Section 11) are not part of what it deploys, and change
nothing in it.

The deploying system chooses the name of the instance's deployment unit
and the Helm release name of a Helm source (Section 8.4). A binding MAY
place further requirements on how the instance is deployed, and MAY add to
what it deploys objects that the deploying system creates for it, such as
its namespace and the metadata of that namespace (Section 12.4).

The deploying system MAY resolve the layout ahead of deployment, with a
tool of its own, and deploy the result. What this document specifies is
what each instance deploys, not how the deploying system arrives at it.

### 10.5. Binding Files

The bindings are those this document defines: Section 12 is the only one,
and its binding file is `argocd.yaml`. Any other file in the directory of a
level that this document does not specify has no meaning in the layout
(Section 1).

A binding defines one binding file, named after the binding:
`<binding>.yaml`. It is read at each of the four levels of Section 10.1,
from the directory of the level, whether or not that directory holds an
`app.yaml`, in the repository and at the revision Section 4 assigns to that
level. Only a deploying system the binding applies to deploys anything from
it.

The requirements this document places on a binding file, in this section and
in its binding, apply to every repository that holds one, whatever system
deploys it: whether a repository conforms does not depend on the system
that deploys it.

A binding file is a YAML [YAML] document whose only root key is the name of
its binding. It MUST NOT contain any other root key. A missing file, an
empty file, or a file whose root key holds an empty mapping contributes
nothing. The rules of Section 8.1 on string values apply to its fields.

The binding files of an instance's levels combine, from least to most
specific, by the rules of Section 10.2, null included: a level whose root
key is null discards the mappings of the less specific levels. They combine
independently of `app.yaml`: a null `app` does not discard them, and a null
root key does not discard `app`.

A binding file does not make an instance exist (Section 7.3). At the env and
cluster×app levels, it has no effect unless an instance of the app exists
there, like the other files of its level (Sections 7.1, 7.2).

## 11. Documentation

### 11.1. Documentation Files

Each directory below is a place that the layout lets one document. It MAY
hold a `README.md` and a `docs/` directory:

| Place | Documents | Repository |
|---|---|---|
| the layout root of the repo catalogue | the catalogue as a whole | repo catalogue |
| the layout root of the repo platform | the platform as a whole | repo platform |
| `apps/<app>/` | the app, whatever its instances | repo catalogue |
| `envs/<env>/` | the env | repo platform |
| `envs/<env>/apps/<app>/` | the env level of the app | repo platform |
| `clusters/<cluster>/` | the cluster | repo platform |
| `clusters/<cluster>/apps/<app>/` | the cluster×app level of the app | repo platform |
| `clusters/<cluster>/envs/<env>/` | the env on the cluster | repo platform |
| `clusters/<cluster>/envs/<env>/apps/<app>/<instance>/` | the instance level | repo platform |

- `README.md` is a CommonMark [COMMONMARK] document that documents the
  place.
- `docs/` holds further documentation of the same place: the CommonMark
  documents whose name ends in `.md`, at any depth under it, and the other
  files under it that those documents reference, such as images. Any other
  file under `docs/` is not read.
- `clusters/<cluster>/BOOTSTRAP.md` is a CommonMark document that says how
  the deploying system is bootstrapped from the cluster's directory, with its
  `root.yaml` when it has one (Section 5).

These are the documentation files. Each is OPTIONAL, read from the
repository and at the revision Section 4 assigns to its place, and only to
document the layout: it changes nothing that is deployed (Section 10.4). A
relative link or image reference in a documentation file SHOULD designate
a documentation file of the same place: the places are read from different
repositories and revisions, and may be published apart.

Like the other files of their level, the documentation of
`envs/<env>/apps/<app>/` and of `clusters/<cluster>/apps/<app>/` documents
nothing unless an instance of `<app>` in `<env>`, or on `<cluster>`, exists
(Sections 7.1, 7.2). An env is a name grouping instances (Section 3): the
documentation of `envs/<env>/` documents nothing unless an instance in
`<env>` exists, and that of `clusters/<cluster>/envs/<env>/` nothing unless
an instance in `<env>` on `<cluster>` exists.

### 11.2. Documentation of an Instance

The documentation of the instance (`<cluster>`, `<env>`, `<app>`,
`<instance>`) is the `README.md` of each of its four levels (Section 10.1),
from least to most specific: catalogue, env, cluster×app, instance. Unlike
`app.yaml` and `values.yaml`, documentation files do not override one
another: each adds to the less specific ones, and none removes them,
whatever the `app.yaml` files of the levels hold. A missing file contributes
nothing. The documentation of the env, of the cluster and of the env on the
cluster is not part of it.

`docs/` directories are not combined: each documents its own place only,
and none adds to or overrides another, at the same level or at another.

How documentation files are rendered or published is outside the scope of
this document.

## 12. Argo CD Binding

This section is the binding of the layout to Argo CD [ARGOCD]. It applies to
a deploying system that deploys the layout with Argo CD, and to no other.
Such a system meets the requirements of the rest of this document and those
of this section. A repository conforms to the layout whether or not it
holds `argocd.yaml` files (Section 12.3); one that holds them meets the
requirements Section 12.3 places on them, whatever system deploys it
(Section 10.5). A deploying system to which this section does not apply
deploys nothing from them.

### 12.1. Clusters and Applications

The cluster `<cluster>` of an instance is the cluster Argo CD knows under
that name.

Each instance corresponds to one Argo CD Application, its deployment unit
(Section 3). The deploying system chooses the name of the Application
(Section 8.4), which MUST be at most 53 characters, the limit Section 8.4
places on the Helm release name: Argo CD tracks the resources of an
Application with a label whose value holds its name and is limited to 63
characters [ARGOCD]. When the name is built from `<cluster>`, `<env>`,
`<app>` and `<instance>` and exceeds 53 characters, it SHOULD be shortened
as Section 8.4 describes.

### 12.2. Repository URLs

Argo CD reads a repository URL in the form Section 8.2 writes it, in `url`
and in `cluster.yaml`: it recognises an OCI registry by the absence of a
scheme, and an HTTP(S) Helm chart repository by its scheme. A Git repository
URL MUST be in a Git URL form that Argo CD accepts [ARGOCD].

### 12.3. The `argocd.yaml` File

`argocd.yaml` is the binding file of this binding (Section 10.5). Each level
MAY hold one:

| Level | File |
|---|---|
| catalogue | `apps/<app>/argocd.yaml` |
| env | `envs/<env>/apps/<app>/argocd.yaml` |
| cluster×app | `clusters/<cluster>/apps/<app>/argocd.yaml` |
| instance | `clusters/<cluster>/envs/<env>/apps/<app>/<instance>/argocd.yaml` |

Its only root key is `argocd`, a mapping:

| Field | Type | Meaning |
|---|---|---|
| `project` | string | Argo CD project of the instance. |
| `syncOptions` | sequence of strings | Argo CD sync options of the instance [ARGOCD]. |
| `managedNamespaceMetadata` | mapping | Labels and annotations Argo CD sets on `namespace` [ARGOCD]. |
| `ignoreDifferences` | sequence of mappings | Differences between the desired and the live state of the instance's resources that Argo CD ignores [ARGOCD]. |

Every field is OPTIONAL at a given level. The effective `argocd`
configuration is the `argocd` mapping that results from combining the
`argocd.yaml` files of an instance's levels (Section 10.5). `project`, when
set in it, MUST be non-empty. Keys of `argocd` other than those in the
table have no meaning in the layout and are not read.

```yaml
argocd:
  project: default
  syncOptions:
    - CreateNamespace=true
```

A level sets one field of `argocd` without repeating the others, and
`argocd: null` at a level discards the `argocd` mappings of the less
specific levels; a null `app` does not (Section 10.5). Labels and
annotations under `managedNamespaceMetadata` accumulate across levels, and
one set to null at a level is removed, while `syncOptions` or
`ignoreDifferences` set at a level replaces the whole sequence of the levels
below it: its entries are never combined with the entries of another level.

When the effective `argocd` configuration sets no `project`, the layout
assigns no project, and the deploying system decides which project the
instance belongs to.

`syncOptions`, `managedNamespaceMetadata` and `ignoreDifferences` are
passed to Argo CD as they are. Creating `namespace` is requested through
`syncOptions` (`CreateNamespace=true`); the layout has no separate field for
it. `managedNamespaceMetadata` has no effect unless the effective
configuration sets `namespace` (Section 8.4) and `syncOptions` contains
`CreateNamespace=true` [ARGOCD].

Each entry of `ignoreDifferences` is an Argo CD ignore-differences entry: it
selects resources of the instance and the fields of them that Argo CD leaves
out when it compares their live state with their desired state, such as
fields a controller writes after deployment or data the source generates
anew at each rendering [ARGOCD]. It changes the comparison only: a sync still
applies those fields unless `syncOptions` contains
`RespectIgnoreDifferences=true`; the layout has no separate field for it
[ARGOCD].

### 12.4. Deployed Content

The Application of an instance deploys the content Section 10.4 lists under
the Argo CD project that its effective `argocd` configuration sets, or, when
it sets none, under the project the deploying system chooses
(Section 12.3). When the effective configuration sets `namespace` and the
effective `syncOptions` contains `CreateNamespace=true`, it also creates that
namespace if it does not exist, with the labels and annotations of the
effective `managedNamespaceMetadata`.

## 13. Security Considerations

### 13.1. The Layout

The repo catalogue provides only what is common to every deployment of an
app, and it may be public. Files under `apps/` and `lib/` MUST NOT contain
secrets, and SHOULD NOT contain facts specific to an env or a cluster, such
as hostnames, network ranges or capacity. Those belong to the repo
platform, whose confidentiality is what the split exists for.

The split protects confidentiality, not integrity. Through `app.yaml`
(`url`, `chart`, `path`, `revision`, `namespace`), `values.yaml`, its
binding files (Section 10.5), the sources it holds under `apps/<app>/`, the
extra manifests of its apps (Section 6.8), and the remote bases of its
Kustomize sources, the repo catalogue decides what is deployed, into which
namespace, and whatever its binding files control (Section 13.2), on every
cluster that has an instance of the app, except where the repo platform
overrides or removes it with null (Sections 10.2, 10.5) or turns the extra
manifests off (Section 6.8).
Write access to the repo catalogue at a revision a cluster reads
(`repo.catalog.revision`) gives control of everything the repo platform does
not override, on every cluster that has an instance of the app. A source,
remote base or chart dependency outside both repositories, or read from
either of them at a revision other than the `repo.catalog.revision` or
`repo.platform.revision` the cluster reads it at (`url` and `revision`,
Section 8.2; the `?ref=` of a Kustomize remote base, or its absence),
extends the same trust to that repository or revision.

The extra manifests of an app reach every instance of it, whatever its
source: a level of the repo platform that replaces the source, with `url`
and `path` or `chart`, does not replace them. One change to them reaches
all of those instances at once, on every cluster that reads the repo
catalogue at that revision, except the instances whose effective
configuration sets `extraManifests` to false (Section 6.8).

A library of `lib/` is part of the source of every instance whose
effective source is `apps/<app>/jsonnet`, held by the repo catalogue, for
an app whose `apps/<app>/jsonnet/` imports it, directly or through another
library. One change to it reaches all of those instances at once, on every
cluster that reads the repo catalogue at that revision: write access to
`lib/` gives control of what those instances deploy, except where the repo
platform overrides it.

The repo platform chooses which repo catalogue a cluster reads, and at
which revision, through `repo.catalog` in `cluster.yaml`. Its `app.yaml`
levels can replace any catalogue value, `chart`, `path`, `url` and
`revision` included, and remove any of them with null (Section 10.2), as
its binding files can for the catalogue's (Section 10.5); its `values.yaml`
levels can remove catalogue values with null as well (Section 10.3); and
its `app.yaml` levels keep an instance from deploying the extra manifests
of its app with `extraManifests: false` (Section 6.8). Nothing the repo
catalogue sets, such as a namespace label enforcing a Pod Security level or
a NetworkPolicy of its extra manifests, binds the repo platform: a
constraint that must hold whatever the repo platform says belongs outside
the layout, for example in the access controls of the deploying system or in
an admission policy of the cluster.

The documentation files of the repo catalogue, under `apps/` and at a
layout root it does not share with the repo platform, are in the repository
that may be public, and the first paragraph of this section applies to them
as to the files under `apps/` and `lib/`: facts specific to an env or a
cluster go in the documentation files of the repo platform (Section 11.1).

Dependencies, `sbom` and documentation files change nothing that is
deployed, but people act on them. `BOOTSTRAP.md` holds the steps an operator follows with
administrative access to the cluster that runs the deploying system: write
access to the repository of the repo platform lets one change those steps,
as it lets one change `root.yaml`. The `sbom` of the repo catalogue declares
images for every instance of its app, and a level of the repo platform
changes or removes them with null (Section 10.2): write access to either
repository decides which images a list of what an instance runs shows, and
an image left out of it is not listed (Section 8.6).

### 13.2. The Argo CD Binding

Through its `argocd.yaml` files (Section 12.3), the repo catalogue decides under which
Argo CD project an instance deploys, with which sync options and namespace
labels, and which drift Argo CD does not report, on every cluster that has
an instance of the app, except where the repo platform overrides or removes
it with null (Section 10.5).

Any level can name any Argo CD project: the boundary is what each project
allows, not which project a level names. Argo CD restricts an Application to
the source repositories, destinations and resource kinds its project allows
[ARGOCD], whatever either repository says. A constraint that must hold
whatever the repo catalogue and the repo platform say, such as the
namespaces an app may deploy into, belongs in the projects, and a project
SHOULD allow only what every instance that may name it is allowed to do.

An `ignoreDifferences` entry hides from Argo CD every change to the fields it
selects, including a change made in the cluster outside the layout; with
`RespectIgnoreDifferences=true`, a sync does not revert it either. An entry
SHOULD select only the resources and fields that are expected to drift.

## 14. IANA Considerations

This document has no IANA actions.

## 15. References

### 15.1. Normative References

- **[ARGOCD]** Argo CD, "Argo CD Documentation",
  <https://argo-cd.readthedocs.io/en/stable/>.
- **[COMMONMARK]** MacFarlane, J., "CommonMark Spec",
  <https://spec.commonmark.org/>.
- **[HELM]** Helm, "Values Files",
  <https://helm.sh/docs/chart_template_guide/values_files/>.
- **[JSONNET]** Jsonnet, "Jsonnet Language Reference",
  <https://jsonnet.org/ref/language.html>.
- **[KUSTOMIZE]** Kubernetes, "Kustomize",
  <https://kubectl.docs.kubernetes.io/references/kustomize/>.
- **[RFC1123]** Braden, R., Ed., "Requirements for Internet Hosts -
  Application and Support", STD 3, RFC 1123,
  <https://www.rfc-editor.org/info/rfc1123>.
- **[RFC2119]** Bradner, S., "Key words for use in RFCs to Indicate
  Requirement Levels", BCP 14, RFC 2119,
  <https://www.rfc-editor.org/info/rfc2119>.
- **[RFC6234]** Eastlake 3rd, D. and T. Hansen, "US Secure Hash Algorithms
  (SHA and SHA-based HMAC and HKDF)", RFC 6234,
  <https://www.rfc-editor.org/info/rfc6234>.
- **[RFC8174]** Leiba, B., "Ambiguity of Uppercase vs Lowercase in RFC 2119
  Key Words", BCP 14, RFC 8174,
  <https://www.rfc-editor.org/info/rfc8174>.
- **[YAML]** "YAML Ain't Markup Language (YAML) Version 1.2",
  <https://yaml.org/spec/1.2.2/>.

### 15.2. Informative References

This document has no informative references.

## Appendix A. Worked Example

This appendix is informative.

[`examples/argocd/`](examples/argocd/) is a repository following this layout, with the repo
catalogue and the repo platform held by the same repository. Its catalogue
holds five apps:

- a Helm chart from an OCI registry (`argocd`), whose `extra-manifests/` is
  a Kustomize directory that generates a Grafana dashboard ConfigMap from a
  JSON file;
- a Helm chart held by the repo catalogue (`whoami`);
- a Kustomize source (`katib`);
- two Jsonnet sources sharing a library of `lib/` (`team-quotas` and
  `team-network-policies`).

It holds `argocd.yaml` files (Section 12.3), since it is deployed with Argo
CD. It has three envs and three clusters, one of which
holds two envs and one of which pins the repo catalogue to a tag. On that cluster, the instance of
`whoami` adds a HorizontalPodAutoscaler and a PodDisruptionBudget from its
`manifests/`, and has Argo CD ignore the replica count the autoscaler sets
on the app's Deployment. Every instance of `whoami` deploys, beside its
chart, the NetworkPolicies of its `extra-manifests/`, except in the `dev`
env, which sets `extraManifests` to false. On the cluster
that runs Argo CD, a null `app` and a null `argocd` at the cluster×app level
discard the catalogue's `app.yaml` and `argocd.yaml` of `argocd`, which the
instance declares anew; in the
`dev` env, `whoami` removes a namespace label of the catalogue with a null.

`team-network-policies` depends on `team-quotas`, whose namespaces its
policies select. `katib` declares in its `sbom` the images that its
KatibConfig names and that it runs for its experiments. The `README.md` and `docs/` at its layout root document
the repository as a whole. Other documentation files describe two apps, the
`dev` env, the production cluster, the `staging` env on `nonprod-1` and the
production instance of `whoami`; `whoami` has a troubleshooting page under
its `docs/`, and `BOOTSTRAP.md` says how Argo CD is bootstrapped from the
cluster that runs it.

[`charts/therealm-layout-argocd/`](charts/therealm-layout-argocd/) is a Helm chart that
implements this layout and its Argo CD binding; it is outside the scope of
this document, except as a system deploying the layout with Argo CD
(Sections 8.4, 10.4, 12).
