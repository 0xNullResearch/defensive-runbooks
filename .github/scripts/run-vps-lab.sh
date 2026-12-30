#!/usr/bin/env bash
# Execute the VPS runbook only on an ephemeral GitHub-hosted Ubuntu 24.04 runner.
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a
LAB_DIR=$(mktemp -d)
LAB_PASSWORD=$(openssl rand -base64 32)

cleanup() {
  sudo ufw disable >/dev/null 2>&1 || true
  sudo rm -f /etc/ssh/sshd_config.d/60-hardening.conf /etc/fail2ban/jail.d/sshd.local
  sudo sshd -t >/dev/null 2>&1 && sudo systemctl reload ssh >/dev/null 2>&1 || true
  sudo userdel -r ops >/dev/null 2>&1 || true
  rm -rf "$LAB_DIR"
}
trap cleanup EXIT

if [[ "$(id -u)" -eq 0 ]]; then
  printf 'Run this lab as the GitHub runner user with sudo, not as persistent root\n' >&2
  exit 2
fi
if [[ ! -r /etc/os-release ]] || ! grep -q '^VERSION_ID="24.04"' /etc/os-release; then
  printf 'The VPS lab requires Ubuntu 24.04\n' >&2
  exit 2
fi

sudo apt-get update
sudo apt-get full-upgrade -y
sudo apt-get install -y --no-install-recommends \
  openssh-server ufw fail2ban unattended-upgrades sshpass

sudo adduser --disabled-password --gecos '' ops
printf 'ops:%s\n' "$LAB_PASSWORD" | sudo chpasswd
sudo usermod -aG sudo ops
printf '%s\n' "$LAB_PASSWORD" | sudo -u ops sudo -S -v >/dev/null 2>&1
unset LAB_PASSWORD

ssh-keygen -q -t ed25519 -N '' -f "$LAB_DIR/id_ed25519"
sudo install -d -m 700 -o ops -g ops /home/ops/.ssh
sudo install -m 600 -o ops -g ops "$LAB_DIR/id_ed25519.pub" /home/ops/.ssh/authorized_keys

sudo tee /etc/ssh/sshd_config.d/60-hardening.conf >/dev/null <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
MaxAuthTries 4
LoginGraceTime 30
AllowUsers ops
EOF
sudo install -d -m 755 /run/sshd
sudo sshd -t
sudo systemctl enable --now ssh
sudo systemctl reload ssh

sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 22/tcp
sudo ufw --dry-run enable
sudo ufw --force enable

sudo tee /etc/fail2ban/jail.d/sshd.local >/dev/null <<'EOF'
[sshd]
enabled = true
maxretry = 5
findtime = 10m
bantime = 1h
backend = systemd
EOF
sudo systemctl enable --now fail2ban
sudo fail2ban-client reload
sudo fail2ban-client status sshd >/dev/null
sudo dpkg-reconfigure --priority=low unattended-upgrades
sudo systemctl enable --now apt-daily.timer apt-daily-upgrade.timer

bash tools/validate_vps_hardening.sh ops

SSH_OPTIONS=(
  -i "$LAB_DIR/id_ed25519"
  -o IdentitiesOnly=yes
  -o StrictHostKeyChecking=no
  -o UserKnownHostsFile=/dev/null
  -o ConnectTimeout=5
)
ssh "${SSH_OPTIONS[@]}" -o BatchMode=yes ops@127.0.0.1 true
printf 'PASS: new key-based administrator session succeeds\n'
if ssh "${SSH_OPTIONS[@]}" -o BatchMode=yes root@127.0.0.1 true; then
  printf 'FAIL: root SSH login unexpectedly succeeded\n' >&2
  exit 1
else
  printf 'PASS: root SSH login fails\n'
fi
if sshpass -p synthetic-invalid-password ssh \
  -o PreferredAuthentications=password \
  -o PubkeyAuthentication=no \
  -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null \
  -o ConnectTimeout=5 \
  ops@127.0.0.1 true; then
  printf 'FAIL: password SSH login unexpectedly succeeded\n' >&2
  exit 1
else
  printf 'PASS: password SSH login fails\n'
fi

sudo rm /etc/ssh/sshd_config.d/60-hardening.conf
sudo sshd -t
sudo systemctl reload ssh
sudo ufw disable
if [[ ! -e /etc/ssh/sshd_config.d/60-hardening.conf ]] \
  && sudo ufw status | grep -q '^Status: inactive'; then
  printf 'PASS: documented SSH and UFW rollback commands complete successfully\n'
else
  printf 'FAIL: rollback did not restore the expected lab state\n' >&2
  exit 1
fi
printf 'RESULT: ephemeral Ubuntu 24.04 VPS automation passed; provider console and snapshot recovery remain untested\n'
