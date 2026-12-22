#!/usr/bin/env bash
# Pushes a packaged Helm chart to an OCI registry, surviving ghcr.io's
# read-after-write race: helm push uploads the manifest by digest and tags it
# right away, and ghcr.io sometimes answers "not found" for the manifest it
# has just accepted. Pushing the same .tgz again finds everything uploaded
# and only sets the tag. Any other error fails at once.
#
# A rerun of the CI job does not help: it packages the chart again, which
# gives a new digest and the same race.
#
# Usage: scripts/helm-push.sh <chart.tgz> <oci://registry/path>
set -euo pipefail

usage="usage: scripts/helm-push.sh <chart.tgz> <oci://registry/path>"
chart="${1:?${usage}}"
remote="${2:?${usage}}"

log="$(mktemp)"
trap 'rm -f "${log}"' EXIT

# Five attempts; the seconds to wait after each failed one
for wait in 5 10 20 40 -; do
    if helm push "${chart}" "${remote}" 2>&1 | tee "${log}"; then
        exit 0
    fi

    if ! grep -q 'failed to perform "Tag" on destination: sha256:[0-9a-f]*: not found' "${log}"; then
        exit 1
    fi

    [[ "${wait}" != - ]] || break

    echo "helm-push: the registry does not serve the new manifest yet, pushing again in ${wait}s" >&2
    sleep "${wait}"
done

echo "helm-push: the registry still misses the manifest after five attempts" >&2
exit 1
