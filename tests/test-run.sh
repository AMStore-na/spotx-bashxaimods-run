#!/usr/bin/env bash
# Tests for run.sh, with a throw-away signing key and a local "server" (file:// URLs).
# Usage: tests/test-run.sh
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/spotx-run-tests.XXXXXXXX") || exit 1
trap 'rm -rf "$work"' EXIT
pass=0; fail=0
ok() { pass=$((pass + 1)); printf '  ok    %s\n' "$1"; }
ko() { fail=$((fail + 1)); printf '  FAIL  %s\n' "$1"; printf '%s\n' "$2" | head -n 20 | sed 's/^/        | /'; }
expect() {
  local name=$1 out=$2 n bad=''
  shift 2
  for n in "$@"; do
    case "$n" in
      +*) [[ "$out" == *"${n:1}"* ]] || bad+="missing: ${n:1}"$'\n' ;;
      -*) [[ "$out" != *"${n:1}"* ]] || bad+="unexpected: ${n:1}"$'\n' ;;
    esac
  done
  if [[ -z "$bad" ]]; then ok "$name"; else ko "$name" "${bad}--- output:"$'\n'"$out"; fi
}

# Throw-away key, launcher configured with it, server with one signed build.
ssh-keygen -q -t ed25519 -N '' -C test -f "$work/key"
pub=$(cut -d ' ' -f 1,2 "$work/key.pub")
# (replaces the whole pubkey line, whatever key run.sh currently holds)
sed "s|^  local pubkey='.*'\$|  local pubkey='$pub'|" "$root/run.sh" > "$work/run.sh"
grep -qF "local pubkey='$pub'" "$work/run.sh" || { echo "test setup: pubkey line not found in run.sh"; exit 1; }
build=0123456789ab
srv="$work/server"; mkdir -p "$srv/builds/$build"
printf '#!/usr/bin/env bash\necho "fake spotx args: $*"\nexit 3\n' > "$srv/builds/$build/spotx.sh"
ssh-keygen -Y sign -q -f "$work/key" -n spotx-aimods "$srv/builds/$build/spotx.sh"
printf '{"build":"%s","sha256":"x"}\n' "$build" > "$srv/version.json"
launch() { SPOTX_AIMODS_BASE="file://$srv" bash "$work/run.sh" "$@" 2>&1; echo "exit=$?"; }

out=$(launch -v --nocolor)
expect "valid build runs with the given flags, exit code kept" "$out" "+fake spotx args: -v --nocolor" "+exit=3"
out=$(SPOTX_AIMODS_BASE="file://$srv" bash -c "cat '$work/run.sh' | bash -s -- -B --installmac" 2>&1)
expect "works through a pipe (curl | bash -s -- flags)" "$out" "+fake spotx args: -B --installmac"

cp "$srv/builds/$build/spotx.sh" "$work/orig.sh"
echo 'echo INJECTED' >> "$srv/builds/$build/spotx.sh"
out=$(launch)
expect "tampered script is refused" "$out" "+Signature check failed" "-INJECTED" "-fake spotx" "+exit=1"
cp "$work/orig.sh" "$srv/builds/$build/spotx.sh"

ssh-keygen -q -t ed25519 -N '' -C other -f "$work/other"
cp "$srv/builds/$build/spotx.sh.sig" "$work/orig.sig"
ssh-keygen -Y sign -q -f "$work/other" -n spotx-aimods "$work/orig.sh" && mv "$work/orig.sh.sig" "$srv/builds/$build/spotx.sh.sig"
out=$(launch)
expect "script signed with another key is refused" "$out" "+Signature check failed" "-fake spotx" "+exit=1"
cp "$work/orig.sig" "$srv/builds/$build/spotx.sh.sig"

cp "$srv/version.json" "$work/version.json"
printf '{"build":"../../etc"}\n' > "$srv/version.json"
out=$(launch)
expect "malformed build id is refused" "$out" "+Unexpected answer" "-fake spotx" "+exit=1"
cp "$work/version.json" "$srv/version.json"

mv "$srv/builds/$build/spotx.sh.sig" "$work/sig.bak"
out=$(launch)
expect "missing signature: download error, nothing runs" "$out" "+Download failed" "-fake spotx" "+exit=1"
mv "$work/sig.bak" "$srv/builds/$build/spotx.sh.sig"

out=$(SPOTX_AIMODS_BASE="file://$work/nowhere" bash "$work/run.sh" 2>&1; echo "exit=$?")
expect "server unreachable: clear error" "$out" "+Could not reach the update server" "+exit=1"

sed -e "s|^  local base=.*\$|  local base=\"\${SPOTX_AIMODS_BASE:-https://REPLACE-WITH-YOUR-SERVER/spotx}\"|" \
    -e "s|^  local pubkey='.*'\$|  local pubkey='REPLACE-WITH-THE-SIGNING-PUBLIC-KEY'|" "$root/run.sh" > "$work/unconfigured.sh"
out=$(bash "$work/unconfigured.sh" 2>&1; echo "exit=$?")
expect "unconfigured launcher refuses to run" "$out" "+not configured yet" "+exit=1"
out=$(grep -E "^  local (base|pubkey)=" "$root/run.sh")
if [[ "$out" == *REPLACE-WITH* ]]; then
  ok "run.sh still has placeholders (fill in the server URL and the signing key before publishing)"
else
  pubkey=$(sed -n "s/^  local pubkey='\(.*\)'\$/\1/p" "$root/run.sh")
  printf '%s\n' "$pubkey" | ssh-keygen -lf - >/dev/null 2>&1 && ok "run.sh is configured with a valid signing key" ||
    ko "run.sh is configured with a valid signing key" "$out"
fi

head -n "$(( $(grep -n '^main "\$@"$' "$work/run.sh" | cut -d: -f1) - 1 ))" "$work/run.sh" > "$work/truncated.sh"
out=$(SPOTX_AIMODS_BASE="file://$srv" bash "$work/truncated.sh" 2>&1; echo "exit=$?")
expect "interrupted download (no last line) runs nothing" "$out" "-fake spotx" "+exit=0"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
((fail == 0))
