#!/usr/bin/env bash
#
# Tests install.sh as root in a throwaway container without systemd. systemctl
# is replaced by a stand-in that records its calls. The agent has to be built into
# agent/bin first; the commands are in docs/12-kurulum-ve-yayin.md.

# Conditions are passed to eval in single quotes.
# shellcheck disable=SC2016,SC2034,SC1003

set -uo pipefail

if [[ ! -e /.dockerenv || -d /run/systemd/system ]]; then
  echo 'This test changes users and system files. Run it in a new container.' >&2
  exit 1
fi

readonly REPO=/repo
readonly SRC=/tmp/src
readonly ENV_FILE=/etc/serverhelm/agent.env
readonly STATE=/var/lib/serverhelm
readonly BIN=/usr/local/bin/serverhelm-agent
readonly UNIT=/etc/systemd/system/serverhelm-agent.service
readonly TERMINAL_BIN=/usr/local/bin/serverhelm-terminal
readonly TERMINAL_UNIT=/etc/systemd/system/serverhelm-terminal.service
readonly TERMINAL_STATE=/var/lib/serverhelm-terminal
readonly CALLS=/tmp/systemctl.calls
readonly STUBS=/usr/local/sbin # the first directory on the PATH of install.sh
readonly URL=https://backend.example.test

failures=0
out='' code=0

# run calls install.sh and keeps its output and exit code.
run() {
  : >"$CALLS"
  out=$(bash "$SRC/install.sh" "$@" 2>&1)
  code=$?
}

check() {
  local name=$1
  shift
  if "$@" >/dev/null 2>&1; then
    echo "ok    $name"
  else
    echo "FAIL  $name"
    printf '      exit code %s, output:\n%s\n' "$code" "$out"
    failures=$((failures + 1))
  fi
}

exits() { [[ $code -eq $1 ]]; }
says() { [[ $out == *"$1"* ]]; }
refused() { exits "$1" && says "$2" && untouched; }
untouched() {
  [[ ! -e $BIN && ! -e /etc/serverhelm && ! -e $UNIT && ! -s $CALLS ]] &&
    ! compgen -G "$BIN*" >/dev/null && ! compgen -G "$TERMINAL_BIN*" >/dev/null && ! getent passwd serverhelm >/dev/null
}
is() { [[ $(stat -c '%U:%G %a' "$1") == "$2" ]]; }
calls() { [[ $(<"$CALLS") == "$1" ]]; }
env_is() { [[ $(<"$ENV_FILE") == "$1" ]]; }
in_docker_group() { [[ " $(id -nG serverhelm) " == *' docker '* ]]; }
no_leftovers() { ! compgen -G "$BIN.*" >/dev/null && ! compgen -G "$TERMINAL_BIN.*" >/dev/null && ! compgen -G "$ENV_FILE.*" >/dev/null && ! compgen -G "$UNIT.*" >/dev/null; }

stub() {
  printf '#!/bin/bash\n%s\n' "$2" >"$STUBS/$1"
  chmod 0755 "$STUBS/$1"
}

mkdir -p "$SRC" /etc/systemd/system
cp "$REPO/deploy/agent/install.sh" "$REPO/deploy/agent/serverhelm-agent.service" "$REPO"/agent/bin/serverhelm-{agent,terminal}-linux-* "$SRC"

echo '# Refused before any change'
run --url "$URL"
check 'no systemd' refused 1 'systemd ile çalışmıyor'
mkdir -p /run/systemd/system
run --url "$URL"
check 'no systemctl' refused 1 'systemd ile çalışmıyor'
# The service is active after "restart" and until "disable".
stub systemctl 'echo "$*" >>/tmp/systemctl.calls
case $1 in
  is-active) [[ -e /tmp/active ]] ;;
  restart) [[ ! -e /tmp/broken ]] && touch /tmp/active ;;
  disable) rm -f /tmp/active ;;
esac'

run --help
check 'help' eval 'exits 0 && says Kullanım'
run
check 'first install without --url' refused 2 'İlk kurulumda --url gerekir'
run --url
check '--url without a value' refused 2 '--url bir adres ister'
run --url ''
check '--url with an empty value' refused 2 '--url bir adres ister'
run --bogus
check 'unknown option' refused 2 'Bilinmeyen seçenek: --bogus'
run --url "$URL" --uninstall
check '--url with --uninstall' refused 2 'birlikte kullanılmaz'

bad_urls=(
  'http://backend.example.test' 'http://localhost.example.test' 'http://127.0.0.1:8080' 'http://localhost@example.test'
  'ftp://example.test' 'example.test' 'https://' 'https:///path' 'https://user:pw@example.test' 'https://example.test?a=b'
  'https://example.test#x' 'https://example.test:port' 'https://example.test/ x' $'https://example.test\nSTATE_DIR=/etc'
  "https://example.test/'" 'https://example.test/"' "https://example.test/\$(touch /tmp/pwned)" "https://example.test/\`id\`"
  'https://example.test;id' 'https://example.test/\' 'https://örnek.test'
)
for url in "${bad_urls[@]}"; do
  run --url "$url"
  check "address refused: ${url@Q}" refused 2 'Adres geçersiz'
done
check 'nothing was executed' test ! -e /tmp/pwned

out=$(setpriv --reuid 1000 --regid 1000 --clear-groups bash "$SRC/install.sh" --url "$URL" 2>&1)
code=$?
check 'not root' refused 1 'Komutu sudo ile çalıştır'

stub uname '[[ $1 == -s ]] && echo Linux || echo armv7l'
run --url "$URL"
check 'other processor' refused 1 'Desteklenmeyen işlemci: armv7l'
rm "$STUBS/uname"

mv "$SRC"/serverhelm-agent-linux-amd64 /tmp/amd64
run --url "$URL"
check 'binary is missing' refused 1 'Ajan dosyası bulunamadı'
echo 'not a program' >"$SRC/serverhelm-agent-linux-amd64"
run --url "$URL"
check 'binary does not run' eval 'refused 1 "bu makinede çalışmıyor" && no_leftovers'
cp "$SRC"/serverhelm-agent-linux-arm64 "$SRC/serverhelm-agent-linux-amd64"
if ! /tmp/src/serverhelm-agent-linux-arm64 version >/dev/null 2>&1; then
  run --url "$URL"
  check 'binary for another processor' refused 1 'bu makinede çalışmıyor'
fi
mv /tmp/amd64 "$SRC/serverhelm-agent-linux-amd64"
mv "$SRC"/serverhelm-terminal-linux-amd64 /tmp/amd64
run --url "$URL"
check 'terminal is missing' refused 1 'Terminal dosyası bulunamadı'
echo 'not a program' >"$SRC/serverhelm-terminal-linux-amd64"
run --url "$URL"
check 'terminal does not run' eval 'refused 1 "bu makinede çalışmıyor" && no_leftovers'
mv /tmp/amd64 "$SRC/serverhelm-terminal-linux-amd64"

useradd --shell /bin/bash serverhelm
run --url "$URL"
check 'login user with the same name' eval 'exits 1 && says "oturum kullanıcısı zaten var" && [[ ! -e $BIN ]]'
userdel serverhelm

mkdir "$STATE"
echo x >"$STATE/other"
run --url "$URL"
check 'state directory with other files' refused 1 'STATE_DIR başka dosyalar içeriyor'
rm -r "$STATE"

echo '# First install, without Docker'
run --url "$URL"
check 'succeeds' eval 'exits 0 && says "Ajan kuruldu: serverhelm-agent" && says "sudo serverhelm-agent pair"'
check 'warns about Docker' says '"docker" grubu yok'
check 'does not create the group docker' eval '! getent group docker'
check 'binary' is "$BIN" 'root:root 755'
check 'terminal is installed, but not enabled' eval 'is "$TERMINAL_BIN" "root:root 755" && [[ ! -e $TERMINAL_UNIT && ! -e $TERMINAL_STATE ]]'
check 'user has no shell and no home' eval '[[ $(getent passwd serverhelm | cut -d: -f6,7) == /nonexistent:/usr/sbin/nologin ]]'
check 'user is a system user' eval '(($(id -u serverhelm) < 1000))'
check 'agent.env' is "$ENV_FILE" 'root:serverhelm 640'
check 'agent.env holds the address' grep -qx "SERVERHELM_URL=$URL" "$ENV_FILE"
check 'state directory' is "$STATE" 'serverhelm:serverhelm 700'
check 'unit is the file from the repository' cmp -s "$UNIT" "$SRC/serverhelm-agent.service"
check 'unit mode' is "$UNIT" 'root:root 644'
check 'service calls' calls $'daemon-reload\nenable --quiet serverhelm-agent\nis-active --quiet serverhelm-agent\nrestart serverhelm-agent\nis-active --quiet serverhelm-agent'
check 'no temporary files' no_leftovers
runuser -u serverhelm -- "$BIN" status >/tmp/status 2>&1
check 'service user can read the settings and the state' grep -q 'Eşleşme: *yok' /tmp/status

echo '# Second run'
printf 'shagt_test\n' >"$STATE/agent.token" # as an earlier user would have left it
chmod 0600 "$STATE/agent.token"
printf '# my note\nexport SERVERHELM_URL="%s"\r\nDISK_PATH=/home\nSERVERHELM_URL=%s\nOTHER=a=b $x' "$URL" "$URL" >"$ENV_FILE"
before=$(<"$ENV_FILE")
groupadd docker
run
check 'succeeds without --url' eval 'exits 0 && says "Ajan güncellendi" && says "Servis yeniden başlatılıyor"'
check 'does not ask to pair again' eval '! says pair'
check 'agent.env is unchanged' env_is "$before"
check 'agent.env mode is repaired' is "$ENV_FILE" 'root:serverhelm 640'
check 'token is unchanged' eval '[[ $(<$STATE/agent.token) == shagt_test ]]'
check 'token belongs to the service user' is "$STATE/agent.token" 'serverhelm:serverhelm 600'
check 'user joined the group docker' in_docker_group
printf '[Service]\nUser=somebody\n' >"$TERMINAL_UNIT" # as "terminal enable" leaves it
run
check 'an enabled terminal is kept and restarted' eval 'exits 0 && grep -qx "restart serverhelm-terminal" "$CALLS" && grep -qx User=somebody "$TERMINAL_UNIT"'
rm "$TERMINAL_UNIT"
run --url https://new.example.test:8443/base
check 'new address: warns about the token' eval 'exits 0 && says "Adres değişti, anahtar korundu"'
check 'new address: only that line changes' env_is $'# my note\nSERVERHELM_URL=https://new.example.test:8443/base\nDISK_PATH=/home\nOTHER=a=b $x'
check 'new address: token is unchanged' eval '[[ $(<$STATE/agent.token) == shagt_test ]]'
runuser -u serverhelm -- "$BIN" status >/tmp/status 2>&1
check 'service user can read the token' grep -q 'Eşleşme: *var' /tmp/status

echo '# Accepted addresses are accepted by the agent, too'
for url in https://a.b https://a.b/ https://a-b.c:443/x_y/~z.. http://localhost http://localhost:8080 http://localhost:8080/x https://localhost https://10.0.0.1:1; do
  run --url "$url"
  check "install: $url" exits 0
  runuser -u serverhelm -- timeout 20 "$BIN" status >/tmp/status 2>&1
  code=$?
  out=$(</tmp/status)
  check "agent:   $url" eval '! exits 2 && says "$url"'
done

echo '# Failing service'
touch /tmp/broken
run
check 'reports a failed start' eval 'exits 1 && says "servis çalışmıyor" && says journalctl'
rm /tmp/broken

echo '# Own STATE_DIR'
for dir in / relative /a/../etc '/a b' '/a%n' '/a;id' /a//b; do
  printf "SERVERHELM_URL=%s\nSTATE_DIR='%s'\n" "$URL" "$dir" >"$ENV_FILE"
  run
  check "refused: '$dir'" eval 'exits 1 && says "STATE_DIR geçersiz" && [[ ! -s $CALLS ]]'
done
for dir in /etc /srv/data; do
  mkdir -p /srv/data && touch /srv/data/file
  owner=$(stat -c '%U:%G %a' "$dir")
  printf 'SERVERHELM_URL=%s\nSTATE_DIR=%s\n' "$URL" "$dir" >"$ENV_FILE"
  run
  check "in use: $dir" eval 'exits 1 && says "başka dosyalar içeriyor" && is "$dir" "$owner"'
done
printf 'SERVERHELM_URL=%s\nSTATE_DIR=/srv/agent/state/\n' "$URL" >"$ENV_FILE"
run
check 'used' eval 'exits 0 && is /srv/agent/state "serverhelm:serverhelm 700"'
check 'written into the unit' grep -qx 'ReadWritePaths=-/srv/agent/state' "$UNIT"
check 'nothing else in the unit changes' eval '[[ $(diff "$UNIT" "$SRC/serverhelm-agent.service" | grep -c "^[<>]") -eq 2 ]]'
printf 'shagt_test\n' >/srv/agent/state/agent.token
run --uninstall
check 'uninstall removes the token there' eval 'exits 0 && [[ ! -e /srv/agent/state && -e /srv/data/file && ! -e $BIN ]]'

echo '# Uninstall'
run --url "$URL"
touch "$STATE/.agent.token-123"
run --uninstall
check 'succeeds' eval 'exits 0 && says "Ajan kaldırıldı" && says "anahtarını oradan iptal et"'
check 'stops the service' calls $'disable --now --quiet serverhelm-agent\ndaemon-reload\nreset-failed serverhelm-agent'
check 'removes everything' eval '[[ ! -e $BIN && ! -e /etc/serverhelm && ! -e $STATE && ! -e $UNIT ]]'
check 'removes the user' eval '! getent passwd serverhelm && ! getent group serverhelm'
check 'keeps the group docker' getent group docker
run --url "$URL"
mkdir -m 0700 "$TERMINAL_STATE"
touch "$TERMINAL_UNIT" "$TERMINAL_STATE/terminal.token"
run --uninstall
check 'removes an enabled terminal' eval 'exits 0 && grep -qx "disable --now --quiet serverhelm-terminal" "$CALLS" && [[ ! -e $TERMINAL_UNIT && ! -e $TERMINAL_STATE && ! -e $TERMINAL_BIN ]]'
run --uninstall
check 'can be repeated' eval 'exits 0 && calls ""'

run --url "$URL"
echo x >"$STATE/mine"
echo x >/etc/serverhelm/mine
run --uninstall
check 'keeps other files' eval 'exits 0 && says "bırakıldı: $STATE" && [[ -e $STATE/mine && -e /etc/serverhelm/mine && ! -e $ENV_FILE ]]'

echo
if ((failures > 0)); then
  echo "$failures checks failed"
  exit 1
fi
echo 'all checks passed'
