#!/usr/bin/env bash
# Renders the chart's templatePatch for sample instances, through Helm's `tpl`,
# which runs the same Go templates and sprig functions as Argo CD's
# ApplicationSet controller, and checks the sources it yields. Runs from the
# repository root.
set -euo pipefail

chart=charts/therealm-layout-argocd

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/patch/templates"
cat >"$work/patch/Chart.yaml" <<'EOF'
apiVersion: v2
name: patch
version: 0.0.0
EOF
# Helm drops null values from a values file: the parameters are read as JSON,
# so that a level setting a key to null reaches the patch as Argo CD passes it.
echo '{{ tpl (.Files.Get "patch.tmpl") (.Files.Get "params.json" | fromJson) }}' \
	>"$work/patch/templates/patch.yaml"

helm template root "$chart" --namespace argocd \
	--set cluster=c1 \
	--set repo.catalog.url=https://git.example.com/catalog.git \
	--set repo.catalog.revision=v1 \
	--set repo.catalog.path=layout \
	--set repo.platform.url=https://git.example.com/platform.git \
	--set repo.platform.revision=main |
	awk '/^  templatePatch: \|$/ { p = 1; next } p { sub(/^    /, ""); print }' |
	# Argo CD's `fromJson` is sprig's, which decodes any JSON value; Helm
	# replaces it with one that decodes objects only, and errors on a list.
	sed 's/^\({{- .extraSyncOptions := .*\) | fromJson }}$/\1 | fromJsonArray }}/' \
		>"$work/patch/patch.tmpl"
grep -q 'fromJsonArray' "$work/patch/patch.tmpl" ||
	{
		echo "FAIL the sync options declaration of the patch has changed: adapt this script" >&2
		exit 1
	}

extra_manifests='    - repoURL: "https://git.example.com/catalog.git"
      targetRevision: "v1"
      path: "layout/apps/a1"
      directory:
        recurse: true
        include: "extra-manifests/*.yaml"'
instance_manifests='    - repoURL: "https://git.example.com/platform.git"
      targetRevision: "main"
      path: "clusters/c1/envs/e1/apps/a1/i1"
      directory:'

failed=0
# Renders the patch for the effective `app` mapping $2, as JSON, and checks that
# it holds the extra manifests source if and only if $1 is "yes".
check() {
	local want="$1" app="$2" out has
	printf '{"values":{"cluster":"c1","env":"e1","app":"a1","instance":"i1"},"instanceFile":{"path":{"path":"clusters/c1/envs/e1/apps/a1/i1"}},"app":%s}\n' \
		"$app" >"$work/patch/params.json"
	if ! out="$(helm template p "$work/patch" 2>&1)"; then
		printf 'FAIL %s: render failed\n%s\n' "$app" "$out" >&2
		failed=1
		return
	fi
	has=no
	[[ $out == *"$extra_manifests"* ]] && has=yes
	if [ "$has" != "$want" ]; then
		printf 'FAIL %s: extra manifests source %s, expected %s\n%s\n' "$app" "$has" "$want" "$out" >&2
		failed=1
	elif [[ $out != *"$instance_manifests"* ]]; then
		printf 'FAIL %s: no instance manifests source\n%s\n' "$app" "$out" >&2
		failed=1
	else
		echo "ok   $app: extra manifests source $has"
	fi
}

check yes '{"path":"apps/a1/charts/a1"}'
check yes '{"path":"apps/a1/manifests"}'
check yes '{"path":"apps/a1/jsonnet"}'
check yes '{"chart":"a1","url":"ghcr.io/example/charts","revision":"1.0.0"}'
check yes '{"path":"deploy","url":"https://git.example.com/a1.git","revision":"main"}'
check yes '{"path":"apps/a1/charts/a1","extraManifests":true}'
check yes '{"path":"apps/a1/charts/a1","extraManifests":null}'
check no '{"path":"apps/a1/charts/a1","extraManifests":false}'
check no '{"chart":"a1","url":"ghcr.io/example/charts","revision":"1.0.0","extraManifests":false}'
exit "$failed"
