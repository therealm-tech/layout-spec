#!/usr/bin/env bash
set -euo pipefail

spec=SPEC.md
chart_dir=charts/therealm-layout-argocd
chart_yaml=$chart_dir/Chart.yaml
chart_readme=$chart_dir/README.md
chart_readme_tmpl=$chart_dir/README.md.gotmpl
root_yaml=examples/argocd/clusters/mgmt-1/root.yaml
readme=README.md
chart_ref=oci://ghcr.io/therealm-tech/charts/therealm-layout-argocd

usage() {
	cat <<EOF
Usage: task release -- spec (<version> | --major | --minor) [--dry-run]
       task release -- chart [name] (<version> | --major | --minor | --patch) [--dry-run]
       scripts/release.sh spec|chart ...

Cut a release of the specification or of the ${chart_dir##*/} chart: set
its version, regenerate what derives from it, commit, tag, then ask before
pushing.

spec: <version> is X.Y. The script sets the Version row of ${spec}'s header,
moves the specification version the chart's README states it implements, from
${chart_readme_tmpl}, and tags v<version>.
Pushing the tag is the release; nothing else is published.

chart: <version> is X.Y.Z, or X.Y.Z-rcN for a pre-release. The script sets the
version in ${chart_yaml}, regenerates its README and tags
chart-${chart_dir##*/}-<version>. Pushing the tag is what publishes the
chart to ${chart_ref%/*}. A stable release also moves every
committed reference to the chart version: the targetRevision of the root
Applications in ${root_yaml}, and the --version of
the helm command in ${readme}. A pre-release leaves them on the last stable
version. The name may be left out: the repository holds one chart.

When the file already holds <version>, there is nothing to commit: HEAD is
tagged, once the other references are checked to match.

Options:
  --major, --minor, --patch
              increment the committed version and reset the lower components;
              refused when it is a pre-release
  --dry-run   print what would change, the commit and the tag, then stop
  -h, --help  show this help

Examples:
  task release -- spec --minor --dry-run
  task release -- spec 1.1
  task release -- chart --patch
  task release -- chart 1.1.0-rc1
  task release -- chart ${chart_dir##*/} 1.1.0
EOF
}

die() {
	printf 'release: %s\n' "$*" >&2
	exit 1
}

usage_error() {
	printf 'release: %s\n\n' "$*" >&2
	usage >&2
	exit 1
}

# Prints version $1 with its component $2 incremented and the lower ones reset.
bump_version() {
	local major minor patch
	IFS=. read -r major minor patch <<<"$1"
	case $2 in
	major) major=$((major + 1)) minor=0 patch=${patch:+0} ;;
	minor) minor=$((minor + 1)) patch=${patch:+0} ;;
	patch) patch=$((patch + 1)) ;;
	esac
	printf '%s.%s%s\n' "$major" "$minor" "${patch:+.$patch}"
}

spec_version() {
	sed -nE 's/^\| Version \| ([^ |]+) \|$/\1/p' "$spec"
}

# The chart's README states the specification version it implements, in its
# text and in the tag its SPEC.md link points at.
implemented_spec_versions() {
	sed -nE 's/.*It implements version ([0-9.]+) of the layout.*/\1/p' "$chart_readme_tmpl"
	sed -nE 's#.*/layout-spec/blob/v([0-9.]+)/SPEC\.md.*#\1#p' "$chart_readme_tmpl"
}

# Prints each reference to the specification version that does not hold $1.
stale_spec_references() {
	local v
	for v in $(implemented_spec_versions); do
		[ "$v" = "$1" ] || printf '  %s: specification version %s\n' "$chart_readme_tmpl" "$v"
	done
}

chart_version() {
	sed -n 's/^version:[[:space:]]*//p' "$chart_yaml"
}

# The chart sources are the only ones in root.yaml pinned to a version; the git
# sources track a branch.
root_versions() {
	sed -nE 's/^[[:space:]]+targetRevision:[[:space:]]+([0-9][^[:space:]]*)$/\1/p' "$root_yaml"
}

readme_versions() {
	sed -nE "s#.*${chart_ref} --version ([^[:space:]]+).*#\\1#p" "$readme"
}

# Prints each committed reference that does not hold $1, one per line.
stale_references() {
	local v
	for v in $(root_versions); do
		[ "$v" = "$1" ] || printf '  %s: targetRevision %s\n' "$root_yaml" "$v"
	done
	for v in $(readme_versions); do
		[ "$v" = "$1" ] || printf '  %s: --version %s\n' "$readme" "$v"
	done
}

rewrite() {
	local file=$1
	shift
	sed -E "$@" "$file" >"$file.tmp"
	mv "$file.tmp" "$file"
}

case ${1-} in
-h | --help)
	usage
	exit 0
	;;
spec) chart=false ;;
chart) chart=true ;;
'') usage_error "expected what to release: spec or chart" ;;
app) usage_error "this repository releases no application; expected spec or chart" ;;
*) usage_error "expected what to release, spec or chart, got '$1'" ;;
esac
shift

chart_name=${chart_dir##*/}
if $chart && [[ ${1-} =~ ^[a-z] ]] && ! [[ $1 =~ ^v[0-9] ]]; then
	[ "$1" = "$chart_name" ] || usage_error "no chart named '$1'; the repository's chart is $chart_name"
	shift
fi

dry_run=false
version=
part=
while [ $# -gt 0 ]; do
	case $1 in
	-h | --help)
		usage
		exit 0
		;;
	--dry-run) dry_run=true ;;
	--major | --minor | --patch)
		[ -z "$version$part" ] || usage_error "expected one version or bump flag, got '${version:---$part}' and '$1'"
		part=${1#--}
		;;
	-*) usage_error "unknown option: $1" ;;
	*)
		[ -z "$version$part" ] || usage_error "expected one version or bump flag, got '${version:---$part}' and '$1'"
		[ -n "$1" ] || usage_error "the version is empty"
		version=$1
		;;
	esac
	shift
done

[ -n "$version$part" ] || usage_error "expected a version or a bump flag"

if $chart; then
	file=$chart_yaml
	[ -n "$part" ] ||
		[[ $version =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-rc[1-9][0-9]*)?$ ]] ||
		usage_error "'$version' is not X.Y.Z or X.Y.Z-rcN; pass the bare version, without 'v' or the chart name"
else
	file=$spec
	[ "$part" != patch ] || usage_error "a specification version is X.Y; --patch only applies to the chart"
	[ -n "$part" ] ||
		[[ $version =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] ||
		usage_error "'$version' is not X.Y; pass the bare version, without 'v'"
fi

toplevel=$(git rev-parse --show-toplevel)
cd "$toplevel"

if $chart; then
	# chart.yaml finds the chart to publish from the name in the tag.
	name=$(sed -n 's/^name:[[:space:]]*//p' "$chart_yaml")
	[ "$name" = "$chart_name" ] ||
		die "$chart_yaml says name: '$name'; it must match its directory, $chart_name"
fi

dirty=$(git status --porcelain)
[ -z "$dirty" ] || die "the working tree is not clean; commit or stash first"

git fetch --quiet --tags origin
default_branch=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD) ||
	die "origin/HEAD is not set; run 'git remote set-head origin --auto'"
default_branch=${default_branch#origin/}
branch=$(git symbolic-ref --quiet --short HEAD) || die "HEAD is detached; check out $default_branch"
[ "$branch" = "$default_branch" ] || die "on '$branch'; releases are cut from $default_branch"

behind=$(git rev-list --count "HEAD..origin/$default_branch")
[ "$behind" -eq 0 ] || die "$default_branch is $behind commit(s) behind origin; run 'git pull --ff-only'"

if $chart; then
	[ -n "$(root_versions)" ] || die "no chart targetRevision found in $root_yaml"
	[ -n "$(readme_versions)" ] || die "no '$chart_ref --version' command found in $readme"
	current=$(chart_version)
	[ -n "$current" ] || die "no top-level version in $chart_yaml"
else
	[ "$(implemented_spec_versions | wc -l)" -eq 2 ] ||
		die "no 'It implements version X.Y' sentence linking blob/vX.Y/SPEC.md in $chart_readme_tmpl"
	current=$(spec_version)
	[ -n "$current" ] || die "no '| Version | X.Y |' row in the header of $spec"
fi

if [ -n "$part" ]; then
	[[ $current != *-* ]] ||
		die "$file holds the pre-release $current; give the version to release instead of --$part"
	version=$(bump_version "$current" "$part")
fi

stable=true
kind=stable
if $chart; then
	if [[ $version == *-* ]]; then
		stable=false
		kind=pre-release
	fi
	subject="release chart $version"
	tag=chart-$chart_name-$version
else
	subject="release spec $version"
	tag=v$version
fi

! git rev-parse --quiet --verify "refs/tags/$tag" >/dev/null || die "tag $tag already exists"

if [ "$current" = "$version" ]; then
	bump=false
	if $chart; then
		stale=
		if $stable; then
			stale=$(stale_references "$version")
		fi
	else
		stale=$(stale_spec_references "$version")
	fi
	[ -z "$stale" ] || die "$file already holds $version, but these references do not:
$stale
Bring them to $version in a pull request, then re-run."
else
	bump=true
	command -v helm-docs >/dev/null || die "helm-docs is not installed; see CONTRIBUTING.md"
fi

if $dry_run; then
	if $chart; then
		printf 'chart version: %s -> %s (%s)\n' "$current" "$version" "$kind"
	else
		printf 'spec version: %s -> %s\n' "$current" "$version"
	fi
	if $bump; then
		printf 'files:\n  %s\n' "$file"
		if ! $chart; then
			printf '  %s (implements %s -> %s)\n' "$chart_readme_tmpl" "$(implemented_spec_versions | sort -u | paste -sd, -)" "$version"
			printf '  %s\n' "$chart_readme"
		else
			printf '  %s\n' "$chart_readme"
			if $stable; then
				printf '  %s (targetRevision %s -> %s)\n' "$root_yaml" "$(root_versions | sort -u | paste -sd, -)" "$version"
				printf '  %s (--version %s -> %s)\n' "$readme" "$(readme_versions | sort -u | paste -sd, -)" "$version"
			fi
		fi
		printf 'commit: %s\n' "$subject"
		printf 'tag: %s, on the release commit\n' "$tag"
	else
		printf 'commit: none, %s already holds %s\n' "$file" "$version"
		printf 'tag: %s, on HEAD (%s)\n' "$tag" "$(git rev-parse --short HEAD)"
	fi
	printf 'dry run: nothing changed\n'
	exit 0
fi

if $bump; then
	if $chart; then
		rewrite "$chart_yaml" "s/^version:.*$/version: $version/"
		helm-docs --skip-version-footer --chart-search-root charts
		if $stable; then
			rewrite "$root_yaml" "s/^([[:space:]]+targetRevision:[[:space:]]+)[0-9][^[:space:]]*$/\\1$version/"
			rewrite "$readme" "s#(${chart_ref} --version )[^[:space:]]+#\\1$version#"
		fi

		stale=
		[ "$(chart_version)" = "$version" ] || stale="  $chart_yaml: version $(chart_version)"
		if $stable; then
			stale="$stale$(stale_references "$version")"
		fi
		files=("$chart_yaml" "$chart_readme" "$root_yaml" "$readme")
	else
		rewrite "$spec" "s/^(\| Version \| )[^ |]+( \|)$/\\1$version\\2/"
		rewrite "$chart_readme_tmpl" \
			-e "s/(It implements version )[0-9.]+( of the layout)/\\1$version\\2/" \
			-e "s#(/layout-spec/blob/v)[0-9.]+(/SPEC\\.md)#\\1$version\\2#"
		helm-docs --skip-version-footer --chart-search-root charts

		stale=
		[ "$(spec_version)" = "$version" ] || stale="  $spec: Version $(spec_version)"
		stale="$stale$(stale_spec_references "$version")"
		files=("$spec" "$chart_readme_tmpl" "$chart_readme")
	fi
	[ -z "$stale" ] || die "references left behind after the update:
$stale
Restore the tree with 'git checkout -- .' and fix the script."

	git add -- "${files[@]}"
	git commit --quiet -m "$subject"
	printf 'committed: %s\n' "$subject"
else
	printf '%s already holds %s: nothing to commit, tagging HEAD\n' "$file" "$version"
fi

if $chart; then
	git tag --annotate "$tag" -m "$chart_name $version"
else
	git tag --annotate "$tag" -m "spec $version"
fi
printf 'tagged: %s\n' "$tag"

reply=
if [ -t 0 ]; then
	printf 'push %s and %s to origin? this publishes the release. [y/N] ' "$branch" "$tag"
	read -r reply
else
	printf 'stdin is not a terminal: not pushing\n'
fi

case $reply in
y | Y | yes | YES)
	git push --atomic origin "$branch" "refs/tags/$tag"
	if $chart; then
		printf 'pushed: the chart workflow publishes %s:%s\n' "$chart_ref" "$version"
	else
		printf 'pushed: %s is released\n' "$tag"
	fi
	;;
*)
	printf 'not pushed; the commit and tag stay local. to publish:\n  git push --atomic origin %s refs/tags/%s\n' "$branch" "$tag"
	;;
esac
