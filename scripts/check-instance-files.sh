#!/usr/bin/env bash
# Checks which files the chart's instance generator selects, under both Argo CD
# file globbing modes, against a copy of the example seeded with nested app.yaml
# files that are not instances. Runs from the repository root.
set -euo pipefail

chart=charts/therealm-layout-argocd
example=examples/argocd

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Lists the files of repository $2 that pattern $3 selects in globbing mode $1.
select_files() {
	case "$1" in
	git)
		# Argo CD's default mode: the repo server runs this exact command.
		git -C "$2" ls-files --full-name -z -- "$3" | tr '\0' '\n'
		;;
	doublestar)
		# Argo CD's opt-in mode. For patterns made of literal segments and `*`,
		# doublestar's `*` stays within one segment, as in shell globbing.
		(
			cd "$2"
			shopt -s dotglob
			compgen -G "$3" || true
		)
		;;
	esac
}

# Prints "<include|exclude> <pattern>" for each globbing files entry.
instance_patterns() {
	helm template root "$chart" --namespace argocd \
		-f "$example/clusters/$1/cluster.yaml" \
		--set "cluster=$1" --set "repo.platform.path=$2" |
		awk '
			/^ *- exclude: true$/ { exclude = 1; next }
			/^ *(- )?path: .*\*/ {
				sub(/^ *(- )?path: /, "")
				print (exclude ? "exclude" : "include"), $0
			}
			{ exclude = 0 }
		'
}

seed() {
	local root="$1" instance env
	mkdir -p "$root"
	cp -R "$example/." "$root"
	for instance in "$root"/clusters/*/envs/*/apps/*/*/; do
		for f in docs/app.yaml docs/guide/app.yaml manifests/nested/app.yaml; do
			mkdir -p "$instance$(dirname "$f")"
			: >"$instance$f"
		done
	done
	for env in "$root"/clusters/*/envs/*/; do
		mkdir -p "${env}docs/apps/whoami/default"
		: >"${env}docs/apps/whoami/default/app.yaml"
	done
}

failed=0
for layout_root in "" platform; do
	repo="$work/repo-${layout_root:-root}"
	prefix="${layout_root:+$layout_root/}"
	mkdir -p "$repo"
	git -C "$repo" init -q
	(
		cd "$example"
		shopt -s nullglob
		printf '%s\n' clusters/*/envs/*/apps/*/*/app.yaml
	) | sed "s#^#$prefix#" | sort >"$work/expected-all"
	seed "$repo/$layout_root"
	git -C "$repo" add -A

	for cluster_dir in "$example"/clusters/*/; do
		cluster="$(basename "$cluster_dir")"
		label="cluster $cluster, layout root '${layout_root:-.}'"
		grep "^${prefix}clusters/$cluster/" "$work/expected-all" >"$work/expected" || true
		instance_patterns "$cluster" "$layout_root" >"$work/patterns"
		include="$(sed -n 's/^include //p' "$work/patterns")"
		if [ "$(grep -c '^include ' "$work/patterns")" != 1 ]; then
			echo "FAIL $label: expected one include pattern, got:" >&2
			cat "$work/patterns" >&2
			failed=1
			continue
		fi

		if [ "$(select_files git "$repo" "$include" | sort | comm -13 "$work/expected" - | wc -l)" -eq 0 ]; then
			echo "FAIL $label: the seeded files do not reach the include pattern" >&2
			failed=1
		fi

		for mode in git doublestar; do
			sed -n 's/^exclude //p' "$work/patterns" | while read -r exclude; do
				select_files "$mode" "$repo" "$exclude"
			done | sort -u >"$work/excluded"
			select_files "$mode" "$repo" "$include" | sort | comm -23 - "$work/excluded" >"$work/selected"
			if diff -u "$work/expected" "$work/selected" >"$work/diff"; then
				echo "ok   $label, $mode globbing: $(wc -l <"$work/selected" | tr -d ' ') instances"
			else
				echo "FAIL $label, $mode globbing:" >&2
				cat "$work/diff" >&2
				failed=1
			fi
		done
	done
done
exit "$failed"
