#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Assisted-by: Claude:claude-sonnet-5-5
#
# files/bump-version.sh <uv-version> <attestation-id>
#
# Operator helper, not used by the role at run time. Downloads a uv release, verifies every
# archive against its GitHub Artifact Attestation, and prints the values to review and paste into
# defaults/main.yml. It does not edit any file.
#
#   <uv-version>      release tag, e.g. 1.2.3
#   <attestation-id>  numeric ID from the attestation link on the release page
#                     (https://github.com/astral-sh/uv/attestations/<id>)
#
# Needs: curl, gh, sha256sum. gh runs the same way as in the role: no token and no stored login,
# so a pass here also proves the no-login path works from this machine.

set -euo pipefail

REPO="astral-sh/uv"
SIGNER_WORKFLOW="astral-sh/uv/.github/workflows/release.yml"
# ansible architecture -> release target triple. Keep in step with vars/main.yml.
ARCHES=("x86_64:x86_64-unknown-linux-gnu" "aarch64:aarch64-unknown-linux-gnu")

die() { echo "error: $*" >&2; exit 1; }

[[ $# -eq 2 ]] || die "usage: ${0##*/} <uv-version> <attestation-id>"
VERSION="$1"
ATT_ID="$2"
[[ "${VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "version must look like 1.2.3"
[[ "${ATT_ID}" =~ ^[0-9]+$ ]] || die "attestation id must be numeric"
for tool in curl gh sha256sum; do
    command -v "${tool}" >/dev/null 2>&1 || die "${tool} is required"
done

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
mkdir -p "${WORK}/gh" "${WORK}/cache"

fetch() { curl --fail --silent --show-error --location --proto '=https' --tlsv1.2 --output "$2" "$1"; }

# Same environment as tasks/verify-attestation.yml.
gh_clean() {
    env GH_TOKEN= GITHUB_TOKEN= GH_PROMPT_DISABLED=1 GH_NO_UPDATE_NOTIFIER=1 \
        GH_CONFIG_DIR="${WORK}/gh" XDG_CACHE_HOME="${WORK}/cache" \
        XDG_STATE_HOME="${WORK}/cache" XDG_DATA_HOME="${WORK}/cache" gh "$@"
}

BASE="https://github.com/${REPO}/releases/download/${VERSION}"
BUNDLE="${WORK}/attestation.sigstore.json"

echo "Downloading attestation ${ATT_ID}" >&2
fetch "https://github.com/${REPO}/attestations/${ATT_ID}/download" "${BUNDLE}"

declare -A SHA
for entry in "${ARCHES[@]}"; do
    arch="${entry%%:*}"
    triple="${entry#*:}"
    archive="uv-${triple}.tar.gz"

    echo "Downloading ${archive}" >&2
    fetch "${BASE}/${archive}" "${WORK}/${archive}"

    echo "Verifying attestation for ${archive}" >&2
    gh_clean attestation verify "${WORK}/${archive}" --bundle "${BUNDLE}" \
        --repo "${REPO}" --signer-workflow "${SIGNER_WORKFLOW}" >&2 \
        || die "attestation verification failed for ${archive}"

    SHA[${arch}]="$(sha256sum "${WORK}/${archive}" | awk '{print $1}')"

    # Cross-check against the checksum upstream publishes. Same origin as the archive, so this
    # only catches corruption. The attestation above is the authenticity check.
    if fetch "${BASE}/${archive}.sha256" "${WORK}/${archive}.sha256" 2>/dev/null; then
        published="$(awk '{print $1}' "${WORK}/${archive}.sha256")"
        [[ "${published}" == "${SHA[${arch}]}" ]] \
            || die "published .sha256 does not match the downloaded ${archive}"
    else
        echo "note: no ${archive}.sha256 published, skipped cross-check" >&2
    fi
done

echo >&2
echo "Verified. Review, then paste into defaults/main.yml:" >&2
echo >&2
printf 'uv_version: "%s"\n' "${VERSION}"
printf 'uv_attestation_id: "%s"\n' "${ATT_ID}"
echo 'uv_sha256:'
for entry in "${ARCHES[@]}"; do
    arch="${entry%%:*}"
    printf '  %s: "%s"\n' "${arch}" "${SHA[${arch}]}"
done
