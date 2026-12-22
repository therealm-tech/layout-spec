#!/usr/bin/env bash
# Renders the chart's templatePatch for sample instances, through Helm's `tpl`,
# which runs the same Go templates and sprig functions as Argo CD's
# ApplicationSet controller, and checks the sources it yields. Runs from the
# repository root.
set -euo pipefail

chart=charts/therealm-layout-argocd

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/patch/templates" "$work/fixed/templates"
cat >"$work/patch/Chart.yaml" <<'EOF'
apiVersion: v2
name: patch
version: 0.0.0
EOF
# Helm drops null values from a values file: the parameters are read as JSON,
# so that a level setting a key to null reaches the patch as Argo CD passes it.
echo '{{ tpl (.Files.Get "patch.tmpl") (.Files.Get "params.json" | fromJson) }}' \
	>"$work/patch/templates/patch.yaml"

render_patch() {
	local out="$1"
	shift
	helm template root "$chart" --namespace argocd "$@" \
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
			>"$out"
}

render_patch "$work/patch/patch.tmpl"
grep -q 'fromJsonArray' "$work/patch/patch.tmpl" ||
	{
		echo "FAIL the sync options declaration of the patch has changed: adapt this script" >&2
		exit 1
	}

# shellcheck disable=SC2016 # $catalog and $platform are Argo CD ref names, not shell.
helm_values='      helm:
        releaseName: "a1"
        ignoreMissingValueFiles: true
        valueFiles:
          - "$catalog/layout/apps/a1/values.yaml"
          - "$platform/envs/e1/apps/a1/values.yaml"
          - "$platform/clusters/c1/apps/a1/values.yaml"
          - "$platform/clusters/c1/envs/e1/apps/a1/i1/values.yaml"
    - repoURL: "https://git.example.com/catalog.git"
      targetRevision: "v1"
      ref: catalog
    - repoURL: "https://git.example.com/platform.git"
      targetRevision: "main"
      ref: platform'
catalog_chart='    - repoURL: "https://git.example.com/catalog.git"
      targetRevision: "v1"
      path: "layout/apps/a1/charts/a1"'"
$helm_values"
registry_chart='    - repoURL: "ghcr.io/example/charts"
      targetRevision: "1.0.0"
      chart: "a1"'"
$helm_values"
catalog_manifests='    - repoURL: "https://git.example.com/catalog.git"
      targetRevision: "v1"
      path: "layout/apps/a1/manifests"'
catalog_jsonnet='    - repoURL: "https://git.example.com/catalog.git"
      targetRevision: "v1"
      path: "layout/apps/a1/jsonnet"
      directory:
        jsonnet:
          libs:
            - "layout/lib"'
git_path='    - repoURL: "https://git.example.com/a1.git"
      targetRevision: "main"
      path: "deploy"'
extra_manifests='    - repoURL: "https://git.example.com/catalog.git"
      targetRevision: "v1"
      path: "layout/apps/a1"
      directory:
        recurse: true
        include: "extra-manifests/*.yaml"'
kustomize_extra_manifests='    - repoURL: "https://git.example.com/catalog.git"
      targetRevision: "v1"
      path: "layout/apps/a1/extra-manifests"'
# The parameters the generator of apps/a1/extra-manifests/kustomization.yaml
# yields: its path, and the file's own keys at the top level.
kustomization_params='"extraManifestsKustomizationFile":{"path":{"path":"layout/apps/a1/extra-manifests","basename":"extra-manifests","filename":"kustomization.yaml","basenameNormalized":"extra-manifests","filenameNormalized":"kustomization.yaml","segments":["layout","apps","a1","extra-manifests"]}},"apiVersion":"kustomize.config.k8s.io/v1beta1","kind":"Kustomization","resources":["network-policy.yaml"],"configMapGenerator":[{"name":"a1-files","files":["files/a1.py"]}],'
instance_manifests='    - repoURL: "https://git.example.com/platform.git"
      targetRevision: "main"
      path: "clusters/c1/envs/e1/apps/a1/i1"
      directory:
        recurse: true
        include: "manifests/*.yaml"'

failed=0
# Renders the patch for the effective `app` mapping $1, as JSON, and checks that
# its sources are the app's source $2, the extra manifests as $3 says, then the
# instance manifests. $3 is "yes" or "no" for an app whose extra-manifests/
# holds no kustomization.yaml, "kustomize" or "kustomize-off" for one that does.
check() {
	local app="$1" want="$2" out params=''
	case "$3" in
	yes) want+=$'\n'"$extra_manifests" ;;
	kustomize)
		want+=$'\n'"$kustomize_extra_manifests"
		params="$kustomization_params"
		;;
	kustomize-off) params="$kustomization_params" ;;
	esac
	want+=$'\n'"$instance_manifests"
	printf '{%s"values":{"cluster":"c1","env":"e1","app":"a1","instance":"i1"},"instanceFile":{"path":{"path":"clusters/c1/envs/e1/apps/a1/i1"}},"app":%s}\n' \
		"$params" "$app" >"$work/patch/params.json"
	if ! out="$(helm template p "$work/patch" 2>&1)"; then
		printf 'FAIL %s: render failed\n%s\n' "$app" "$out" >&2
		failed=1
		return
	fi
	out="$(sed -n '/^  sources:$/,/^  [^ ]/{/^    /p;}' <<<"$out")"
	if [ "$out" = "$want" ]; then
		echo "ok   $app: extra manifests $3"
	else
		printf 'FAIL %s:\n' "$app" >&2
		diff -u <(echo "$want") <(echo "$out") >&2 || true
		failed=1
	fi
}

check '{"path":"apps/a1/charts/a1"}' "$catalog_chart" yes
check '{"path":"apps/a1/manifests"}' "$catalog_manifests" yes
check '{"path":"apps/a1/jsonnet"}' "$catalog_jsonnet" yes
check '{"chart":"a1","url":"ghcr.io/example/charts","revision":"1.0.0"}' "$registry_chart" yes
check '{"path":"deploy","url":"https://git.example.com/a1.git","revision":"main"}' "$git_path" yes
check '{"path":"apps/a1/charts/a1","extraManifests":true}' "$catalog_chart" yes
check '{"path":"apps/a1/charts/a1","extraManifests":null}' "$catalog_chart" yes
check '{"path":"apps/a1/charts/a1","extraManifests":false}' "$catalog_chart" no
check '{"chart":"a1","url":"ghcr.io/example/charts","revision":"1.0.0","extraManifests":false}' "$registry_chart" no
check '{"path":"apps/a1/charts/a1","sbom":{"images":{"ghcr.io/example/a1-worker":"v1"},"charts":{"c1":{"url":"https://charts.example.com","version":"1.0.0"}}}}' "$catalog_chart" yes
check '{"path":"apps/a1/charts/a1"}' "$catalog_chart" kustomize
check '{"path":"apps/a1/manifests"}' "$catalog_manifests" kustomize
check '{"chart":"a1","url":"ghcr.io/example/charts","revision":"1.0.0"}' "$registry_chart" kustomize
check '{"path":"apps/a1/charts/a1","extraManifests":null}' "$catalog_chart" kustomize
check '{"path":"apps/a1/charts/a1","extraManifests":false}' "$catalog_chart" kustomize-off
# With `application.project`, the patch refuses an instance naming another one.
cp "$work/patch/Chart.yaml" "$work/fixed/Chart.yaml"
cp "$work/patch/templates/patch.yaml" "$work/fixed/templates/patch.yaml"
render_patch "$work/fixed/patch.tmpl" --set application.project=p1
# Renders the patch with that project for the effective `argocd` mapping $1, and
# checks that it succeeds or fails as $2 says.
check_project() {
	local got=accepted
	printf '{"values":{"cluster":"c1","env":"e1","app":"a1","instance":"i1"},"instanceFile":{"path":{"path":"clusters/c1/envs/e1/apps/a1/i1"}},"app":{"path":"apps/a1/manifests"},"argocd":%s}\n' \
		"$1" >"$work/fixed/params.json"
	helm template p "$work/fixed" >/dev/null 2>&1 || got=refused
	if [ "$got" = "$2" ]; then
		echo "ok   argocd $1: $2"
	else
		echo "FAIL argocd $1: $got, want $2" >&2
		failed=1
	fi
}

check_project 'null' accepted
check_project '{"project":null}' accepted
check_project '{"project":"p1"}' accepted
check_project '{"project":"p2"}' refused
exit "$failed"
