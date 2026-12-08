#!/bin/bash
# One-time setup for TestFlight builds. Run it from a checkout of your own copy
# of the repository, with the GitHub CLI signed in:
#
#   scripts/signing-setup.sh AuthKey_XXXX.p8 KEY_ID ISSUER_ID TEAM_ID BUNDLE_ID
#
# It makes one Apple distribution certificate with your App Store Connect API
# key and stores it, with the key and ids, as secrets of the repository's
# "testflight" environment. Nothing is written into the repository, and the
# certificate's private key is deleted from this machine when the script ends.
set -euo pipefail

if [ $# -ne 5 ]; then
  sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
  exit 1
fi
p8="$1"; key_id="$2"; issuer="$3"; team="$4"; bundle="$5"
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

repo="$(gh repo view --json nameWithOwner -q .nameWithOwner)"
gh api -X PUT "repos/$repo/environments/testflight" >/dev/null

if gh secret list --env testflight | grep -q '^DIST_CERT_KEY'; then
  echo "A distribution certificate is already stored; keeping it."
else
  KEY_ID="$key_id" ISSUER="$issuer" KEY_P8="$(cat "$p8")" "$root/scripts/asc.rb" certificate "$work"
  gh secret set DIST_CERT_KEY --env testflight < "$work/key.pem"
  gh secret set DIST_CERT_CER --env testflight < "$work/cert.cer.b64"
  gh secret set DIST_CERT_ID --env testflight < "$work/cert.id"
fi
gh secret set ASC_KEY_P8 --env testflight < "$p8"
gh secret set ASC_KEY_ID --env testflight --body "$key_id"
gh secret set ASC_ISSUER_ID --env testflight --body "$issuer"
gh secret set APPLE_TEAM_ID --env testflight --body "$team"
gh secret set APPLE_BUNDLE_ID --env testflight --body "$bundle"
echo "Secrets stored for $repo. Next: run the testflight workflow with \"register\" ticked."
