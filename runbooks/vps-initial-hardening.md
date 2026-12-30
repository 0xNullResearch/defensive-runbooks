# VPS initial hardening

| Field | Value |
| :--- | :--- |
| Target | Ubuntu 24.04 LTS, OpenSSH, UFW |
| Reviewed | 2026-12-30 |
| Execution status | Automated SSH/UFW/Fail2ban path validated on ephemeral Ubuntu 24.04; provider console and snapshot recovery untested |
| Required access | Sudo and provider console/recovery access |

## Objective and threat model

Reduce exposure to password brute force, root login, unnecessary inbound services, and missed security updates. This baseline does not protect against a compromised provider, malicious SSH keys, vulnerable applications, or an attacker already inside the system.

## 1. Preflight

1. Create a snapshot and confirm that provider-console access works.
2. Keep the current SSH session open until every validation step passes.
3. Replace `ops` and `203.0.113.10` with your own values. The IP shown here is documentation-only.
4. Check whether the cloud provider also has a network firewall; UFW alone cannot override it.

```bash
sudo apt update
sudo apt full-upgrade -y
sudo apt install -y openssh-server ufw fail2ban unattended-upgrades
```

## 2. Create a non-root administrator

```bash
sudo adduser ops
sudo usermod -aG sudo ops
sudo -iu ops
```

From your local machine, install only your **public** key. If `ssh-copy-id` is unavailable, create `~ops/.ssh/authorized_keys` manually with ownership `ops:ops`.

```bash
ssh-copy-id ops@203.0.113.10
ssh ops@203.0.113.10
sudo -v
```

Do not proceed until both key-based login and `sudo -v` succeed in a new session.

## 3. Harden SSH without losing access

Create `/etc/ssh/sshd_config.d/00-hardening.conf`. OpenSSH uses the first value it obtains for most directives, so this early drop-in prevents provider or cloud-init snippets such as `50-cloud-init.conf` from silently overriding the baseline:

```sshconfig
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
MaxAuthTries 4
LoginGraceTime 30
AllowUsers ops
```

Validate and reload:

```bash
sudo install -d -m 755 /run/sshd
sudo sshd -t
sudo systemctl reload ssh
```

Open a **second** terminal and verify:

```bash
ssh -v ops@203.0.113.10
```

Keep the original session open. Changing the SSH port is optional and primarily reduces log noise; it is not a substitute for key-only authentication.

## 4. Configure UFW before enabling it

If SSH remains on port 22:

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 22/tcp
sudo ufw --dry-run enable
sudo ufw enable
sudo ufw status verbose
```

For a custom SSH port, allow that exact TCP port instead. Add only application ports that must be public. Verify another new SSH connection before closing the recovery session.

## 5. Fail2ban and security updates

Create `/etc/fail2ban/jail.d/sshd.local`:

```ini
[sshd]
enabled = true
maxretry = 5
findtime = 10m
bantime = 1h
backend = systemd
```

Apply and inspect:

```bash
sudo fail2ban-client reload
sudo systemctl enable --now fail2ban
sudo fail2ban-client status sshd
sudo dpkg-reconfigure --priority=low unattended-upgrades
systemctl is-active fail2ban
systemctl is-enabled unattended-upgrades
```

Fail2ban reduces repeated attempts; it does not make password authentication safe and can lock out legitimate users behind shared IP addresses. Keep console access.

## Validation checklist

- [ ] New key-based session succeeds; password and root login fail.
- [ ] `sudo sshd -t` returns no errors.
- [ ] `sudo ufw status verbose` shows only required inbound ports.
- [ ] `sudo fail2ban-client status sshd` shows the jail active.
- [ ] `sudo ss -lntup` matches the intended exposed services.
- [ ] Automatic security updates are enabled.
- [ ] Snapshot and provider-console recovery remain available.

## Rollback

From the provider console, restore the snapshot when practical. To reverse only this SSH and firewall baseline:

```bash
sudo rm /etc/ssh/sshd_config.d/00-hardening.conf
sudo sshd -t
sudo systemctl reload ssh
sudo ufw disable
```

Do not disable the firewall remotely unless you have a verified alternate connection. Record the actual test date, OS build, validation output, and deviations in the [lab report](../templates/lab-report.md).
