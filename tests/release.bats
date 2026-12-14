#!/usr/bin/env bats
# Runs scripts/release.sh against a scratch repository whose origin is a local
# bare repository, so that nothing reaches this repository, a remote or the
# network.

bats_require_minimum_version 1.5.0

release="$BATS_TEST_DIRNAME/../scripts/release.sh"

setup() {
	export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
	export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
	export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

	# release.sh only checks that helm-docs exists before a bump; this one fails
	# the test if a dry run ever calls it.
	mkdir "$BATS_TEST_TMPDIR/bin"
	printf '#!/bin/sh\necho "helm-docs ran" >&2\nexit 1\n' >"$BATS_TEST_TMPDIR/bin/helm-docs"
	chmod +x "$BATS_TEST_TMPDIR/bin/helm-docs"
	PATH="$BATS_TEST_TMPDIR/bin:$PATH"

	git init --quiet --bare --initial-branch=main "$BATS_TEST_TMPDIR/origin.git"
	repo="$BATS_TEST_TMPDIR/repo"
	git init --quiet --initial-branch=main "$repo"
	cd "$repo" || return
	write_fixture 1.0 0.1.0 0.1.0
	git add --all
	git commit --quiet -m "initial commit"
	git remote add origin "$BATS_TEST_TMPDIR/origin.git"
	git push --quiet origin main
	git remote set-head origin main
}

# Writes the files release.sh reads, holding the specification version $1, the
# chart version $2 in Chart.yaml, and $3 in the references to the chart.
write_fixture() {
	mkdir -p charts/therealm-layout-argocd examples/argocd/clusters/mgmt-1
	printf '# Layout\n\n| Version | %s |\n' "$1" >SPEC.md
	printf 'apiVersion: v2\nname: therealm-layout-argocd\nversion: %s\n' "$2" \
		>charts/therealm-layout-argocd/Chart.yaml
	printf 'It implements version %s of the layout specified in [SPEC.md](https://github.com/therealm-tech/layout-spec/blob/v%s/SPEC.md),\n' "$1" "$1" \
		>charts/therealm-layout-argocd/README.md.gotmpl
	printf '# therealm-layout-argocd\n' >charts/therealm-layout-argocd/README.md
	printf 'sources:\n  - path: apps\n    targetRevision: main\n  - chart: therealm-layout-argocd\n    targetRevision: %s\n' "$3" \
		>examples/argocd/clusters/mgmt-1/root.yaml
	printf 'helm template root oci://ghcr.io/therealm-tech/charts/therealm-layout-argocd --version %s --namespace argocd\n' "$3" \
		>README.md
}

commit_fixture() {
	write_fixture "$@"
	git commit --quiet --all -m "set versions"
}

@test "a specification dry run reports the bump, the commit and the tag" {
	run -0 "$release" --dry-run 1.1

	[ "$output" = "spec version: 1.0 -> 1.1
files:
  SPEC.md
  charts/therealm-layout-argocd/README.md.gotmpl (implements 1.0 -> 1.1)
  charts/therealm-layout-argocd/README.md
commit: release spec 1.1
tag: v1.1, on the release commit
dry run: nothing changed" ]
}

@test "a stable chart dry run also moves the root targetRevision and the README command" {
	run -0 "$release" --chart --dry-run 0.2.0

	[ "$output" = "chart version: 0.1.0 -> 0.2.0 (stable)
files:
  charts/therealm-layout-argocd/Chart.yaml
  charts/therealm-layout-argocd/README.md
  examples/argocd/clusters/mgmt-1/root.yaml (targetRevision 0.1.0 -> 0.2.0)
  README.md (--version 0.1.0 -> 0.2.0)
commit: release chart 0.2.0
tag: therealm-layout-argocd-0.2.0, on the release commit
dry run: nothing changed" ]
}

@test "a chart pre-release dry run leaves the references to the chart alone" {
	run -0 "$release" --chart --dry-run 0.2.0-rc1

	[ "$output" = "chart version: 0.1.0 -> 0.2.0-rc1 (pre-release)
files:
  charts/therealm-layout-argocd/Chart.yaml
  charts/therealm-layout-argocd/README.md
commit: release chart 0.2.0-rc1
tag: therealm-layout-argocd-0.2.0-rc1, on the release commit
dry run: nothing changed" ]
}

@test "a dry run from a subdirectory reads the files at the repository root" {
	cd charts

	run -0 "$release" --dry-run 1.1

	[[ $output == "spec version: 1.0 -> 1.1"* ]]
}

@test "a dry run leaves the working tree, the commits and the tags untouched" {
	head=$(git rev-parse HEAD)

	run -0 "$release" --chart --dry-run 0.2.0

	[ -z "$(git status --porcelain)" ]
	[ "$(git rev-parse HEAD)" = "$head" ]
	[ -z "$(git tag)" ]
	[ -z "$(git ls-remote --tags origin)" ]
}

@test "a specification version already in SPEC.md tags HEAD without a commit" {
	run -0 "$release" --dry-run 1.0

	[ "$output" = "spec version: 1.0 -> 1.0
commit: none, SPEC.md already holds 1.0
tag: v1.0, on HEAD ($(git rev-parse --short HEAD))
dry run: nothing changed" ]
}

@test "a chart version already in Chart.yaml tags HEAD without a commit" {
	run -0 "$release" --chart --dry-run 0.1.0

	[ "$output" = "chart version: 0.1.0 -> 0.1.0 (stable)
commit: none, charts/therealm-layout-argocd/Chart.yaml already holds 0.1.0
tag: therealm-layout-argocd-0.1.0, on HEAD ($(git rev-parse --short HEAD))
dry run: nothing changed" ]
}

@test "a pre-release already in Chart.yaml ignores the references still on the last stable version" {
	commit_fixture 1.0 0.2.0-rc1 0.1.0

	run -0 "$release" --chart --dry-run 0.2.0-rc1

	[[ $output == *"commit: none, charts/therealm-layout-argocd/Chart.yaml already holds 0.2.0-rc1"* ]]
}

@test "a stable chart version already in Chart.yaml is refused while the references lag" {
	commit_fixture 1.0 0.2.0 0.1.0

	run -1 --separate-stderr "$release" --chart --dry-run 0.2.0

	[ "$stderr" = "release: charts/therealm-layout-argocd/Chart.yaml already holds 0.2.0, but these references do not:
  examples/argocd/clusters/mgmt-1/root.yaml: targetRevision 0.1.0
  README.md: --version 0.1.0
Bring them to 0.2.0 in a pull request, then re-run." ]
}

@test "a specification version already in SPEC.md is refused while the chart README lags" {
	printf '# Layout\n\n| Version | 1.1 |\n' >SPEC.md
	git commit --quiet --all -m "set the specification version alone"

	run -1 --separate-stderr "$release" --dry-run 1.1

	[[ $stderr == "release: SPEC.md already holds 1.1, but these references do not:"* ]]
	[[ $stderr == *"charts/therealm-layout-argocd/README.md.gotmpl: specification version 1.0"* ]]
}

@test "help is printed on stdout and exits zero" {
	run -0 --separate-stderr "$release" --help

	[[ $output == "Usage: "* ]]
	[ -z "$stderr" ]
}

@test "no version prints the usage on stderr" {
	run -1 --separate-stderr "$release" --dry-run

	[[ $stderr == "Usage: "* ]]
	[ -z "$output" ]
}

@test "an unknown option is refused" {
	run -1 --separate-stderr "$release" --push 1.1

	[ "$stderr" = "release: unknown option: --push (see --help)" ]
}

@test "two versions are refused" {
	run -1 --separate-stderr "$release" 1.1 1.2

	[ "$stderr" = "release: expected one version, got '1.1' and '1.2'" ]
}

@test "a chart version without --chart points at --chart" {
	run -1 --separate-stderr "$release" --dry-run 0.2.0

	[ "$stderr" = "release: '0.2.0' is not X.Y; a chart release takes --chart" ]
}

@test "a specification version with a v prefix is refused" {
	run -1 --separate-stderr "$release" --dry-run v1.1

	[ "$stderr" = "release: 'v1.1' is not X.Y; pass the bare version, without 'v'" ]
}

@test "a chart version that is not X.Y.Z or X.Y.Z-rcN is refused" {
	run -1 --separate-stderr "$release" --chart --dry-run 0.2.0-beta1

	[[ $stderr == "release: '0.2.0-beta1' is not X.Y.Z or X.Y.Z-rcN;"* ]]
}

@test "a dirty working tree is refused" {
	echo change >>SPEC.md

	run -1 --separate-stderr "$release" --dry-run 1.1

	[ "$stderr" = "release: the working tree is not clean; commit or stash first" ]
}

@test "a branch other than the default branch is refused" {
	git switch --quiet --create feature

	run -1 --separate-stderr "$release" --dry-run 1.1

	[ "$stderr" = "release: on 'feature'; releases are cut from main" ]
}

@test "a default branch behind origin is refused" {
	git commit --quiet --allow-empty -m "ahead"
	git push --quiet origin main
	git reset --quiet --hard HEAD~1

	run -1 --separate-stderr "$release" --dry-run 1.1

	[ "$stderr" = "release: main is 1 commit(s) behind origin; run 'git pull --ff-only'" ]
}

@test "an existing tag is refused" {
	git tag v1.1

	run -1 --separate-stderr "$release" --dry-run 1.1

	[ "$stderr" = "release: tag v1.1 already exists" ]
}
