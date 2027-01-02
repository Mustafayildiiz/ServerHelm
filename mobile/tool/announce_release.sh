#!/usr/bin/env bash
# Sends FCM_MESSAGE with the service account in FCM_SENDER_JSON (docs/12, Yeni sürüm
# bildirimi). The release is out already, so a failure is only a warning. Neither the key
# nor the access token may reach the log or the arguments of a program.
set -uo pipefail
umask 077

warn() {
  echo "::warning::The new version was not announced: $1"
  exit 0
}

if [ -z "${FCM_SENDER_JSON:-}" ]; then
  echo "::notice::The new version was not announced: FCM_SENDER_JSON is not set."
  exit 0
fi

work=$(mktemp -d) || warn "no temporary folder."
trap 'rm -rf "$work"' EXIT

# Reads one text of the JSON object on the standard input.
field() {
  python3 -c 'import json, sys; print(str.strip(json.load(sys.stdin)[sys.argv[1]]))' "$1" 2>/dev/null
}
key_field() { printf '%s' "$FCM_SENDER_JSON" | field "$1"; }
base64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }

email=$(key_field client_email) && project=$(key_field project_id) &&
  key_field private_key > "$work/key.pem" || warn "FCM_SENDER_JSON is not a key of a service account."

token_url=${TOKEN_URL:-https://oauth2.googleapis.com/token}
fcm_url=${FCM_URL:-https://fcm.googleapis.com}
now=$(date +%s)
scope=https://www.googleapis.com/auth/firebase.messaging
claims="{\"iss\":\"$email\",\"scope\":\"$scope\",\"aud\":\"$token_url\",\"iat\":$now,\"exp\":$((now + 600))}"
unsigned="$(printf '%s' '{"alg":"RS256","typ":"JWT"}' | base64url).$(printf '%s' "$claims" | base64url)"
signature=$(printf '%s' "$unsigned" | openssl dgst -sha256 -sign "$work/key.pem" 2>/dev/null | base64url) ||
  warn "the key could not sign."

printf 'grant_type=urn%%3Aietf%%3Aparams%%3Aoauth%%3Agrant-type%%3Ajwt-bearer&assertion=%s' \
  "$unsigned.$signature" > "$work/grant"
status=$(curl -sS --max-time 30 -o "$work/token.json" -w '%{http_code}' \
  --data "@$work/grant" "$token_url" 2>/dev/null)
[ "$status" = 200 ] || warn "Google answered $status to the key."
token=$(field access_token < "$work/token.json") || warn "Google gave no access token."
echo "::add-mask::$token"

printf 'Authorization: Bearer %s\n' "$token" > "$work/header"
printf '%s' "$FCM_MESSAGE" > "$work/message.json"
status=$(curl -sS --max-time 30 -o /dev/null -w '%{http_code}' \
  -H "@$work/header" -H 'Content-Type: application/json' \
  --data-binary "@$work/message.json" "$fcm_url/v1/projects/$project/messages:send" 2>/dev/null)
[ "$status" = 200 ] || warn "Firebase answered $status."
echo "The new version was announced."
