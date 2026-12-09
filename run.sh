#!/usr/bin/env bash
# SpotX-Bash x aimods launcher.
#
#   bash <(curl -sSL https://raw.githubusercontent.com/AMStore-na/spotx-bashxaimods-run/main/run.sh) [flags]
#   curl -sSL https://raw.githubusercontent.com/AMStore-na/spotx-bashxaimods-run/main/run.sh | bash -s -- [flags]
#
# Downloads the latest SpotX-Bash x aimods build, checks its signature against the public key
# below, then runs it with the given flags (the same flags as SpotX-Bash).
# If the signature does not match, nothing is run.
# Everything is inside main(), called on the last line: an interrupted download runs nothing.

main() {
  local base="${SPOTX_AIMODS_BASE:-https://raw.githubusercontent.com/AMStore-na/spotx-bashxaimods-run/refs/heads/dist}"
  local signer='spotx-aimods'
  local pubkey='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIO99ZpToJoKvw3pBgcwISC8nz/SBTYjZrPtuZMNP+Ptq'
  local red='\033[0;31m' clr='\033[0m' tmp build rc

  fail() { printf "\n${red}Error:${clr} %s\n\n" "$1" >&2; exit 1; }

  [[ "${base}${pubkey}" != *REPLACE-WITH* ]] || fail "This launcher is not configured yet (server URL and signing key)."
  command -v curl >/dev/null || fail "curl is required. Install it with your package manager, then try again."
  command -v ssh-keygen >/dev/null ||
    fail "ssh-keygen is required to verify the download (package 'openssh-client' or 'openssh'). Install it, then try again."

  tmp=$(mktemp -d "${TMPDIR:-/tmp}/spotx-aimods.XXXXXXXX") || fail "Could not create a temporary folder."
  trap 'rm -rf "${tmp}"' EXIT

  curl -fsSL --retry 3 --max-time 30 "${base}/version.json" -o "${tmp}/version.json" ||
    fail "Could not reach the update server. Check your connection and try again."
  build=$(sed -n 's/.*"build":"\([0-9a-f]\{12\}\)".*/\1/p' "${tmp}/version.json")
  [[ "${build}" =~ ^[0-9a-f]{12}$ ]] || fail "Unexpected answer from the update server."
  curl -fsSL --retry 3 --max-time 120 "${base}/builds/${build}/spotx.sh" -o "${tmp}/spotx.sh" &&
    curl -fsSL --retry 3 --max-time 30 "${base}/builds/${build}/spotx.sh.sig" -o "${tmp}/spotx.sh.sig" ||
    fail "Download failed. Try again in a moment."

  printf '%s namespaces="%s" %s\n' "${signer}" "${signer}" "${pubkey}" > "${tmp}/allowed_signers"
  ssh-keygen -Y verify -f "${tmp}/allowed_signers" -I "${signer}" -n "${signer}" -s "${tmp}/spotx.sh.sig" \
    < "${tmp}/spotx.sh" >/dev/null 2>&1 || fail "Signature check failed: the downloaded script was NOT run."
  bash -n "${tmp}/spotx.sh" 2>/dev/null || fail "The downloaded script is not valid: it was NOT run."

  bash "${tmp}/spotx.sh" "$@"
  rc=$?
  exit "${rc}"
}

main "$@"
