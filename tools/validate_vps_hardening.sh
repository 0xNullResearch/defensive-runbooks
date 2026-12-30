#!/usr/bin/env bash
# Read-only checks for an already hardened disposable Ubuntu 24.04 lab.
set -uo pipefail

EXPECTED_ADMIN="${1:-ops}"
FAILURES=0
SUDO=()

if (( EUID != 0 )); then
  if sudo -n true 2>/dev/null; then
    SUDO=(sudo -n)
  else
    printf 'FAIL: root or non-interactive sudo access is required\n' >&2
    exit 2
  fi
fi

pass() {
  printf 'PASS: %s\n' "$1"
}

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  FAILURES=$((FAILURES + 1))
}

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    printf 'FAIL: required command is unavailable: %s\n' "$1" >&2
    exit 2
  fi
}

for command in awk grep sshd systemctl ufw fail2ban-client ss apt-config; do
  require_command "$command"
done

if [[ ! -r /etc/os-release ]]; then
  printf 'FAIL: /etc/os-release is unavailable\n' >&2
  exit 2
fi
OS_ID=$(awk -F= '$1 == "ID" {gsub(/"/, "", $2); print $2}' /etc/os-release)
OS_VERSION=$(awk -F= '$1 == "VERSION_ID" {gsub(/"/, "", $2); print $2}' /etc/os-release)
if [[ "$OS_ID" == "ubuntu" && "$OS_VERSION" == "24.04" ]]; then
  pass 'Ubuntu 24.04 LTS confirmed'
else
  fail "expected Ubuntu 24.04 LTS, observed ${OS_ID:-unknown} ${OS_VERSION:-unknown}"
fi

if "${SUDO[@]}" sshd -t 2>/dev/null; then
  pass 'OpenSSH configuration syntax is valid'
else
  fail 'sshd -t reported a configuration error'
fi

SSHD_EFFECTIVE=$("${SUDO[@]}" sshd -T \
  -C "user=${EXPECTED_ADMIN},host=localhost,addr=127.0.0.1" 2>/dev/null) || {
  printf 'FAIL: unable to read connection-specific OpenSSH configuration\n' >&2
  exit 2
}
sshd_value() {
  awk -v key="$1" '$1 == key {print $2; exit}' <<<"$SSHD_EFFECTIVE"
}

[[ "$(sshd_value permitrootlogin)" == 'no' ]] \
  && pass 'root SSH login is disabled' \
  || fail 'PermitRootLogin is not no'
[[ "$(sshd_value passwordauthentication)" == 'no' ]] \
  && pass 'SSH password authentication is disabled' \
  || fail 'PasswordAuthentication is not no'
[[ "$(sshd_value kbdinteractiveauthentication)" == 'no' ]] \
  && pass 'keyboard-interactive SSH authentication is disabled' \
  || fail 'KbdInteractiveAuthentication is not no'
[[ "$(sshd_value pubkeyauthentication)" == 'yes' ]] \
  && pass 'SSH public-key authentication is enabled' \
  || fail 'PubkeyAuthentication is not yes'

MAX_AUTH_TRIES=$(sshd_value maxauthtries)
if [[ "$MAX_AUTH_TRIES" =~ ^[0-9]+$ ]] && (( MAX_AUTH_TRIES <= 4 )); then
  pass 'MaxAuthTries is at most 4'
else
  fail 'MaxAuthTries is greater than 4 or invalid'
fi

if awk -v admin="$EXPECTED_ADMIN" '
  $1 == "allowusers" {
    for (i = 2; i <= NF; i++) if ($i == admin) found = 1
  }
  END {exit found ? 0 : 1}
' <<<"$SSHD_EFFECTIVE"; then
  pass "AllowUsers contains ${EXPECTED_ADMIN}"
else
  fail "AllowUsers does not contain ${EXPECTED_ADMIN}"
fi

SSH_PORT=$(sshd_value port)
UFW_STATUS=$("${SUDO[@]}" ufw status 2>/dev/null) || {
  printf 'FAIL: unable to read UFW status\n' >&2
  exit 2
}
grep -q '^Status: active' <<<"$UFW_STATUS" \
  && pass 'UFW is active' \
  || fail 'UFW is not active'
if [[ "$SSH_PORT" =~ ^[0-9]+$ ]] \
  && grep -E "^${SSH_PORT}/tcp[[:space:]]+ALLOW[[:space:]]" <<<"$UFW_STATUS" >/dev/null; then
  pass "UFW allows the effective SSH TCP port ${SSH_PORT}"
else
  fail "UFW does not explicitly allow effective SSH TCP port ${SSH_PORT:-unknown}"
fi

systemctl is-active --quiet fail2ban \
  && pass 'Fail2ban is active' \
  || fail 'Fail2ban is not active'
"${SUDO[@]}" fail2ban-client status sshd >/dev/null 2>&1 \
  && pass 'Fail2ban sshd jail is available' \
  || fail 'Fail2ban sshd jail is unavailable'
APT_PERIODIC=$(apt-config dump 2>/dev/null) || {
  printf 'FAIL: unable to read APT periodic configuration\n' >&2
  exit 2
}
apt_periodic_value() {
  awk -v key="APT::Periodic::$1" '$1 == key {gsub(/[";]/, "", $2); print $2; exit}' \
    <<<"$APT_PERIODIC"
}
UPDATE_LISTS_INTERVAL=$(apt_periodic_value Update-Package-Lists)
UNATTENDED_INTERVAL=$(apt_periodic_value Unattended-Upgrade)
if [[ "$UPDATE_LISTS_INTERVAL" =~ ^[0-9]+$ ]] && (( UPDATE_LISTS_INTERVAL > 0 )); then
  pass 'APT package-list updates have a positive periodic interval'
else
  fail 'APT::Periodic::Update-Package-Lists is zero or missing'
fi
if [[ "$UNATTENDED_INTERVAL" =~ ^[0-9]+$ ]] && (( UNATTENDED_INTERVAL > 0 )); then
  pass 'unattended upgrades have a positive periodic interval'
else
  fail 'APT::Periodic::Unattended-Upgrade is zero or missing'
fi
for timer in apt-daily.timer apt-daily-upgrade.timer; do
  systemctl is-enabled --quiet "$timer" \
    && pass "$timer is enabled" \
    || fail "$timer is not enabled"
  systemctl is-active --quiet "$timer" \
    && pass "$timer is active" \
    || fail "$timer is not active"
done
"${SUDO[@]}" ss -lntup >/dev/null 2>&1 \
  && pass 'listening sockets can be inspected; review them manually against scope' \
  || fail 'unable to inspect listening sockets'

printf 'INFO: negative SSH login tests, provider-console recovery, snapshot restore, and rollback require manual evidence\n'
if (( FAILURES > 0 )); then
  printf 'RESULT: %d check(s) failed; do not mark the runbook lab-validated\n' "$FAILURES" >&2
  exit 1
fi
printf 'RESULT: automated checks passed; attach sanitized output and manual evidence to the lab report\n'
