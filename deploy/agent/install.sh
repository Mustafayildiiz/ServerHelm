#!/usr/bin/env bash
#
# Installs, updates or removes the ServerHelm agent on a Linux server with
# systemd. The steps are described in docs/12-kurulum-ve-yayin.md.
#
# Everything is checked before the first change, and running the script again is
# safe: the agent token and the settings of the owner are kept.

set -euo pipefail
umask 022
# Fixed, so that character ranges and messages do not depend on the machine.
export LC_ALL=C
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

readonly SERVICE=serverhelm-agent
readonly SERVICE_USER=serverhelm
readonly BIN=/usr/local/bin/serverhelm-agent
readonly CONFIG_DIR=/etc/serverhelm
readonly CONFIG_FILE=$CONFIG_DIR/agent.env
readonly DEFAULT_STATE_DIR=/var/lib/serverhelm
readonly TOKEN_NAME=agent.token
readonly UNIT=/etc/systemd/system/$SERVICE.service

# The terminal program is installed, but only "serverhelm-agent terminal enable" gives it
# a service (docs/20-terminal.md).
readonly TERMINAL=serverhelm-terminal
readonly TERMINAL_BIN=/usr/local/bin/$TERMINAL
readonly TERMINAL_UNIT=/etc/systemd/system/$TERMINAL.service
readonly TERMINAL_STATE_DIR=/var/lib/$TERMINAL
readonly TERMINAL_TOKEN_NAME=terminal.token

SOURCE_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
readonly SOURCE_DIR
readonly SOURCE_UNIT=$SOURCE_DIR/$SERVICE.service

temp_file=
trap '[[ -z $temp_file ]] || rm -f -- "$temp_file"' EXIT

usage() {
  cat <<'USAGE'
Kullanım: sudo bash install.sh --url ADRES
          sudo bash install.sh
          sudo bash install.sh --uninstall

  --url ADRES   Backend adresi. https:// ile başlar; http:// yalnızca localhost
                için kabul edilir. İlk kurulumda zorunludur
  --uninstall   Ajanı, ayarlarını ve anahtarını kaldırır
  --help        Bu metni yazar

Tekrar çalıştırmak ajanı günceller; anahtar ve diğer ayarlar korunur.
Terminal kurulur ama açılmaz: sudo serverhelm-agent terminal enable
USAGE
}

fail() {
  printf '✗ %s\n' "$*" >&2
  exit 1
}

fail_usage() {
  printf '✗ %s\n\n' "$*" >&2
  usage >&2
  exit 2
}

warn() {
  printf '! %s\n' "$*" >&2
}

# valid_url accepts a subset of what the agent accepts (api.ParseURL). None of
# the characters has a meaning in agent.env.
valid_url() {
  local host='([A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?)'
  local rest='(:[0-9]{1,5})?(/[A-Za-z0-9._~/-]*)?'
  [[ $1 =~ ^https://$host$rest$ || $1 =~ ^http://localhost$rest$ ]]
}

trim() {
  local s=$1
  s=${s#"${s%%[![:space:]]*}"}
  s=${s%"${s##*[![:space:]]}"}
  printf '%s' "$s"
}

# setting_key prints the name that a line of agent.env sets, or nothing.
setting_key() {
  local line
  line=$(trim "$1")
  [[ $line != '#'* && $line == *=* ]] || return 0
  line=${line#export }
  trim "${line%%=*}"
}

# read_setting prints the value of a setting in agent.env, or nothing. It reads
# the file like the agent does (internal/config): the last line wins.
read_setting() {
  local wanted=$1 line value=''
  [[ -f $CONFIG_FILE ]] || return 0
  while IFS= read -r line || [[ -n $line ]]; do
    [[ $(setting_key "$line") == "$wanted" ]] || continue
    value=$(trim "${line#*=}")
    if [[ $value =~ ^\"(.*)\"$ || $value =~ ^\'(.*)\'$ ]]; then
      value=${BASH_REMATCH[1]}
    fi
  done <"$CONFIG_FILE"
  printf '%s' "$value"
}

require_root_and_systemd() {
  [[ $(uname -s) == Linux ]] || fail 'Ajan yalnızca Linux üzerinde kurulur.'
  [[ $EUID -eq 0 ]] || fail 'Yönetici yetkisi gerekiyor. Komutu sudo ile çalıştır.'
  # The same test as sd_booted(3).
  if [[ ! -d /run/systemd/system ]] || ! command -v systemctl >/dev/null; then
    fail 'Bu sistem systemd ile çalışmıyor; ajan kurulamaz.'
  fi
  local tool
  for tool in getent useradd usermod userdel; do
    command -v "$tool" >/dev/null || fail "Gerekli komut bulunamadı: $tool"
  done
}

# load_state_dir sets state_dir. A strict form is required, because the value
# ends up in the unit file and in commands that run as root.
load_state_dir() {
  state_dir=$(read_setting STATE_DIR)
  state_dir=${state_dir:-$DEFAULT_STATE_DIR}
  if [[ ! $state_dir =~ ^(/[A-Za-z0-9._-]+)+/?$ || $state_dir =~ (^|/)\.\.?(/|$) ]]; then
    fail "$CONFIG_FILE içindeki STATE_DIR geçersiz. Tam yol olmalı; yalnızca harf, rakam, nokta, tire ve alt çizgi içerebilir."
  fi
  state_dir=${state_dir%/}
}

# check_state_dir refuses a directory that belongs to something else, because
# its owner and mode are about to be changed.
check_state_dir() {
  [[ -e $state_dir ]] || return 0
  [[ -d $state_dir ]] || fail "STATE_DIR bir klasör değil: $state_dir"
  [[ $(stat -L -c %U -- "$state_dir") != "$SERVICE_USER" ]] || return 0
  local entry
  entry=$(find -H "$state_dir" -mindepth 1 -maxdepth 1 \
    ! -name "$TOKEN_NAME" ! -name ".$TOKEN_NAME-*" -print -quit)
  [[ -z $entry ]] ||
    fail "STATE_DIR başka dosyalar içeriyor: $state_dir. Ajan için boş veya henüz olmayan bir klasör seç."
}

is_service_account() {
  [[ $1 == */nologin || $1 == */false ]]
}

# check_user refuses an account that somebody logs in with. It would get access
# to Docker, and --uninstall would delete it.
check_user() {
  local entry
  entry=$(getent passwd "$SERVICE_USER") || return 0
  is_service_account "$entry" ||
    fail "\"$SERVICE_USER\" adlı bir oturum kullanıcısı zaten var; ajan bu adı kendi sistem kullanıcısı için kullanır."
}

find_binary() {
  local arch
  case $(uname -m) in
    x86_64 | amd64) arch=amd64 ;;
    aarch64 | arm64) arch=arm64 ;;
    *) fail "Desteklenmeyen işlemci: $(uname -m). Ajan amd64 ve arm64 için derlenir." ;;
  esac
  source_bin=$SOURCE_DIR/$SERVICE-linux-$arch
  source_terminal=$SOURCE_DIR/$TERMINAL-linux-$arch
  [[ -f $source_bin ]] || fail "Ajan dosyası bulunamadı: $source_bin"
  [[ -f $source_terminal ]] || fail "Terminal dosyası bulunamadı: $source_terminal"
  [[ -f $SOURCE_UNIT ]] || fail "Servis dosyası bulunamadı: $SOURCE_UNIT"
}

copy_binary() {
  temp_file=$(mktemp "$2.XXXXXX")
  cat -- "$1" >"$temp_file"
  chmod 0755 "$temp_file"
}

# test_binary fails if the file $1 does not run in the folder of $2.
test_binary() {
  copy_binary "$1" "$2"
  installed_version=$("$temp_file" version 2>/dev/null) ||
    fail "Dosya bu makinede çalışmıyor: $1"
  rm -f -- "$temp_file"
  temp_file=
}

# install_binary replaces $2 with $1. The rename also works while the old one is running.
install_binary() {
  copy_binary "$1" "$2"
  mv -f -- "$temp_file" "$2"
  temp_file=
}

create_user() {
  if ! getent passwd "$SERVICE_USER" >/dev/null; then
    local group=(--user-group)
    if getent group "$SERVICE_USER" >/dev/null; then
      group=(--gid "$SERVICE_USER")
    fi
    useradd --system "${group[@]}" --no-create-home --home-dir /nonexistent \
      --shell /usr/sbin/nologin --comment 'ServerHelm agent' "$SERVICE_USER"
  fi
  service_group=$(id -gn "$SERVICE_USER")
  if getent group docker >/dev/null; then
    usermod --append --groups docker "$SERVICE_USER"
  fi
}

# write_config changes SERVERHELM_URL and nothing else. The service user has to
# read the file, because the agent does not get the settings from systemd.
write_config() {
  install -d -m 0755 "$CONFIG_DIR"
  temp_file=$(mktemp "$CONFIG_FILE.XXXXXX")
  if [[ ! -f $CONFIG_FILE ]]; then
    cat >"$temp_file" <<CONFIG
# ServerHelm ajanının ayarları.
# Değişiklikten sonra: sudo systemctl restart $SERVICE
# STATE_DIR değişirse kurulum betiği yeniden çalıştırılır.
SERVERHELM_URL=$url
#STATE_DIR=$DEFAULT_STATE_DIR
#DISK_PATH=/
#DOCKER_HOST=unix:///var/run/docker.sock
CONFIG
  elif [[ -z $url || $url == "$current_url" ]]; then
    cat -- "$CONFIG_FILE" >"$temp_file"
  else
    replace_url >"$temp_file"
  fi
  chown "root:$service_group" "$temp_file"
  chmod 0640 "$temp_file"
  mv -f -- "$temp_file" "$CONFIG_FILE"
  temp_file=
}

# replace_url prints agent.env with the new address in place of the old one.
replace_url() {
  local line written=
  while IFS= read -r line || [[ -n $line ]]; do
    if [[ $(setting_key "$line") != SERVERHELM_URL ]]; then
      printf '%s\n' "$line"
    elif [[ -z $written ]]; then
      printf 'SERVERHELM_URL=%s\n' "$url"
      written=yes
    fi
  done <"$CONFIG_FILE"
  [[ -n $written ]] || printf 'SERVERHELM_URL=%s\n' "$url"
}

# prepare_state_dir never touches the content of the token. "pair" gives a new
# token to the owner of the directory; the one here may be older than the user.
prepare_state_dir() {
  [[ -d $state_dir ]] || mkdir -p -- "$state_dir"
  chown "$SERVICE_USER:$service_group" "$state_dir"
  chmod 0700 "$state_dir"
  if [[ -f $state_dir/$TOKEN_NAME ]]; then
    chown -h "$SERVICE_USER:$service_group" "$state_dir/$TOKEN_NAME"
  fi
}

install_unit() {
  local line
  temp_file=$(mktemp "$UNIT.XXXXXX")
  while IFS= read -r line; do
    [[ $line != ReadWritePaths=* ]] || line=ReadWritePaths=-$state_dir
    printf '%s\n' "$line"
  done <"$SOURCE_UNIT" >"$temp_file"
  chmod 0644 "$temp_file"
  mv -f -- "$temp_file" "$UNIT"
  temp_file=
}

start_service() {
  systemctl daemon-reload
  systemctl enable --quiet "$SERVICE"
  if systemctl is-active --quiet "$SERVICE"; then
    echo 'Servis yeniden başlatılıyor. Süren bir komut varsa bitmesi beklenir (en çok 90 sn)...'
  fi
  local started=yes
  systemctl restart "$SERVICE" || started=
  # Wrong settings end the agent right after the start.
  [[ -z $started ]] || sleep 2
  if [[ -z $started ]] || ! systemctl is-active --quiet "$SERVICE"; then
    fail "Dosyalar kuruldu ama servis çalışmıyor. Nedeni için: sudo journalctl -u $SERVICE -n 20"
  fi
}

# restart_terminal updates a terminal that the owner enabled. It never enables one.
restart_terminal() {
  [[ -e $TERMINAL_UNIT ]] || return 0
  echo 'Terminal servisi yeniden başlatılıyor. Açık terminaller kapanır...'
  systemctl restart "$TERMINAL" ||
    warn "Terminal servisi başlamadı. Nedeni için: sudo journalctl -u $TERMINAL -n 20"
}

install_agent() {
  require_root_and_systemd
  find_binary
  current_url=$(read_setting SERVERHELM_URL)
  [[ -n $url || -n $current_url ]] || fail_usage 'İlk kurulumda --url gerekir.'
  load_state_dir
  check_state_dir
  check_user

  local result=kuruldu
  [[ ! -e $BIN ]] || result=güncellendi

  # Both first, because a file that does not run here must not leave anything behind.
  test_binary "$source_terminal" "$TERMINAL_BIN"
  test_binary "$source_bin" "$BIN"
  install_binary "$source_terminal" "$TERMINAL_BIN"
  install_binary "$source_bin" "$BIN"
  create_user
  write_config
  prepare_state_dir
  install_unit
  start_service
  restart_terminal

  echo "✓ Ajan $result: $installed_version"
  if ! getent group docker >/dev/null; then
    warn '"docker" grubu yok: metrikler gönderilir, servisler görünmez. Docker kurulunca bu betiği yeniden çalıştır.'
  fi
  if [[ ! -f $state_dir/$TOKEN_NAME ]]; then
    printf '\nEşleştirmek için:\n  sudo serverhelm-agent pair\n'
  elif [[ -n $url && $url != "$current_url" ]]; then
    warn 'Adres değişti, anahtar korundu. Yeni adres başka bir backend ise yeniden eşleştir: sudo serverhelm-agent pair'
  fi
}

uninstall_agent() {
  require_root_and_systemd
  load_state_dir

  if [[ -e $TERMINAL_UNIT ]]; then
    systemctl disable --now --quiet "$TERMINAL"
    rm -f -- "$TERMINAL_UNIT"
    systemctl daemon-reload
    systemctl reset-failed "$TERMINAL" 2>/dev/null || true
  fi
  if [[ -e $UNIT ]]; then
    echo 'Servis durduruluyor. Süren bir komut varsa bitmesi beklenir (en çok 90 sn)...'
    systemctl disable --now --quiet "$SERVICE"
    rm -f -- "$UNIT"
    systemctl daemon-reload
    systemctl reset-failed "$SERVICE" 2>/dev/null || true
  fi
  # Single files only; a directory is never removed with its content.
  rm -f -- "$TERMINAL_BIN" "$TERMINAL_STATE_DIR/$TERMINAL_TOKEN_NAME" "$TERMINAL_STATE_DIR/.$TERMINAL_TOKEN_NAME-"*
  rm -f -- "$BIN" "$CONFIG_FILE" "$CONFIG_DIR/services" "${state_dir:?}/${TOKEN_NAME:?}" "${state_dir:?}/.${TOKEN_NAME:?}-"*

  local entry
  if entry=$(getent passwd "$SERVICE_USER") && is_service_account "$entry"; then
    userdel "$SERVICE_USER"
  fi
  local dir
  for dir in "$CONFIG_DIR" "$state_dir" "$TERMINAL_STATE_DIR"; do
    [[ -d $dir ]] || continue
    rmdir -- "$dir" 2>/dev/null || warn "Klasör boş olmadığı için bırakıldı: $dir"
  done

  echo '✓ Ajan kaldırıldı.'
  echo 'Sunucu mobilde duruyorsa ajan anahtarını oradan iptal et.'
}

main() {
  local uninstall=
  url=
  while (($# > 0)); do
    case $1 in
      --url)
        [[ -n ${2-} ]] || fail_usage '--url bir adres ister.'
        url=$2
        shift
        ;;
      --uninstall) uninstall=yes ;;
      -h | --help)
        usage
        exit 0
        ;;
      *) fail_usage "Bilinmeyen seçenek: $1" ;;
    esac
    shift
  done
  if [[ -n $url ]] && ! valid_url "$url"; then
    fail_usage 'Adres geçersiz. https:// ile başlamalı; http:// yalnızca localhost için kabul edilir.'
  fi

  if [[ -n $uninstall ]]; then
    [[ -z $url ]] || fail_usage '--url ile --uninstall birlikte kullanılmaz.'
    uninstall_agent
  else
    install_agent
  fi
}

main "$@"
