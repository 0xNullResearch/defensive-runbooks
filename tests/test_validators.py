from __future__ import annotations

import os
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class ValidatorTestCase(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary = tempfile.TemporaryDirectory()
        self.root = Path(self.temporary.name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.work = self.root / "work"
        self.work.mkdir()

    def tearDown(self) -> None:
        self.temporary.cleanup()

    def add_executable(self, name: str, contents: str) -> None:
        path = self.bin / name
        path.write_text(contents, encoding="utf-8")
        path.chmod(0o700)

    def environment(self, **values: str) -> dict[str, str]:
        environment = os.environ.copy()
        environment["PATH"] = f"{self.bin}:{environment['PATH']}"
        environment.update(values)
        return environment

    def install_sudo(self) -> None:
        self.add_executable(
            "sudo",
            "#!/usr/bin/env bash\nif [[ \"${1:-}\" == '-n' ]]; then shift; fi\nexec \"$@\"\n",
        )

    def install_docker(self) -> None:
        self.add_executable(
            "docker",
            """#!/usr/bin/env bash
set -u
if [[ "$*" == 'compose version' || "$*" == 'info' || "$*" == 'compose config --quiet' ]]; then
  exit 0
fi
if [[ "$*" == 'compose config' ]]; then
  printf 'services: {}\n'
  exit 0
fi
if [[ "$*" == 'compose ps -q traefik' ]]; then
  printf 'synthetic-container\n'
  exit 0
fi
if [[ "${1:-}" == 'inspect' ]]; then
  case "$*" in
    *State.Running*) printf 'true\n' ;;
    *ReadonlyRootfs*) printf 'true\n' ;;
    *HostConfig.Privileged*) printf 'false\n' ;;
    *CapDrop*) printf '["ALL"]\n' ;;
    *SecurityOpt*) printf 'no-new-privileges:%s\n' "${MOCK_NNP:-true}" ;;
    *Mounts*) printf '[]\n' ;;
    *) exit 2 ;;
  esac
  exit 0
fi
exit 2
""",
        )
        self.add_executable(
            "curl",
            "#!/usr/bin/env bash\nprintf '%s' \"${MOCK_HTTP_STATUS:-200}\"\n",
        )

    def install_vps_commands(self) -> None:
        self.install_sudo()
        self.add_executable(
            "sshd",
            """#!/usr/bin/env bash
if [[ "${1:-}" == '-t' ]]; then
  exit 0
fi
printf '%s\n' "$*" >> "${MOCK_SSHD_LOG}"
cat <<'CONFIG'
permitrootlogin no
passwordauthentication no
kbdinteractiveauthentication no
pubkeyauthentication yes
maxauthtries 4
allowusers ops
port 22
CONFIG
""",
        )
        self.add_executable(
            "ufw",
            "printf 'Status: active\n22/tcp ALLOW Anywhere\n'\n",
        )
        self.add_executable("fail2ban-client", "exit 0\n")
        self.add_executable("ss", "exit 0\n")
        self.add_executable(
            "systemctl",
            """#!/usr/bin/env bash
if [[ "${MOCK_MASKED_TIMER:-}" != '' && "$*" == *"${MOCK_MASKED_TIMER}"* ]]; then
  exit 1
fi
exit 0
""",
        )
        self.add_executable(
            "apt-config",
            """#!/usr/bin/env bash
cat <<CONFIG
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "${MOCK_UNATTENDED_INTERVAL:-1}";
CONFIG
""",
        )

    def run_validator(self, script: str, environment: dict[str, str]) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["bash", str(ROOT / "tools" / script), *([] if script == "validate_traefik.sh" else ["ops"])],
            cwd=self.work,
            env=environment,
            text=True,
            capture_output=True,
            check=False,
        )


class TraefikValidatorTests(ValidatorTestCase):
    def test_enabled_no_new_privileges_is_accepted(self) -> None:
        self.install_docker()

        result = self.run_validator("validate_traefik.sh", self.environment(MOCK_NNP="true"))

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("has no-new-privileges enabled", result.stdout)

    def test_redirect_is_not_accepted_as_backend_success(self) -> None:
        self.install_docker()

        result = self.run_validator(
            "validate_traefik.sh",
            self.environment(MOCK_HTTP_STATUS="301"),
        )

        self.assertEqual(result.returncode, 1)
        self.assertIn("returned HTTP 301", result.stderr)
        self.assertNotIn("route returns backend HTTP 200", result.stdout)

    def test_invalid_route_port_is_rejected(self) -> None:
        self.install_docker()

        result = self.run_validator("validate_traefik.sh", self.environment(ROUTE_PORT="0"))

        self.assertEqual(result.returncode, 2)
        self.assertIn("ROUTE_PORT must be an integer", result.stderr)

    def test_disabled_no_new_privileges_is_rejected(self) -> None:
        self.install_docker()

        result = self.run_validator("validate_traefik.sh", self.environment(MOCK_NNP="false"))

        self.assertEqual(result.returncode, 1)
        self.assertIn("does not have no-new-privileges enabled", result.stderr)


class VpsValidatorTests(ValidatorTestCase):
    def test_connection_specific_openssh_context_is_used(self) -> None:
        self.install_vps_commands()
        log = self.root / "sshd-args.log"

        self.run_validator(
            "validate_vps_hardening.sh",
            self.environment(MOCK_SSHD_LOG=str(log)),
        )

        self.assertIn("-C user=ops,host=localhost,addr=127.0.0.1", log.read_text())

    def test_zero_unattended_upgrade_interval_is_rejected(self) -> None:
        self.install_vps_commands()

        result = self.run_validator(
            "validate_vps_hardening.sh",
            self.environment(
                MOCK_SSHD_LOG=str(self.root / "sshd-args.log"),
                MOCK_UNATTENDED_INTERVAL="0",
            ),
        )

        self.assertEqual(result.returncode, 1)
        self.assertIn("APT::Periodic::Unattended-Upgrade is zero or missing", result.stderr)

    def test_masked_apt_timer_is_rejected(self) -> None:
        self.install_vps_commands()

        result = self.run_validator(
            "validate_vps_hardening.sh",
            self.environment(
                MOCK_SSHD_LOG=str(self.root / "sshd-args.log"),
                MOCK_MASKED_TIMER="apt-daily-upgrade.timer",
            ),
        )

        self.assertEqual(result.returncode, 1)
        self.assertIn("apt-daily-upgrade.timer is not enabled", result.stderr)


if __name__ == "__main__":
    unittest.main()
