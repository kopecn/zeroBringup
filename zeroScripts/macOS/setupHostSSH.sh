#!/bin/bash
# =============================================================================
# Script Name  : setupHostSSH.sh (macOS)
# Description  : Optionally enables macOS Remote Login for an initial Ansible
#                connection using the current host user's existing password.
# Prerequisites: macOS with sudo access from the current non-root host user
# Side Effects : Adds the current user to the admin group; enables sshd password
#                authentication in /etc/ssh/sshd_config.d; enables Remote Login.
# =============================================================================
set -euo pipefail
IFS=$'\n\t'

# --- Positional contract (forwarded by zeroBringupAutomationHost.sh) ----------
# $1 = GitHub project/owner, $2 = GitHub user, $4 = install branch. Accepted
# for a uniform calling convention; only $3 (OS type) is consumed here.
# shellcheck disable=SC2034
GITHUB_PROJECT="${1:-kopecn}"
# shellcheck disable=SC2034
GITHUB_USER="${2:-kopecn}"
OS_TYPE="${3:-$(uname)}"
# shellcheck disable=SC2034
INSTALL_BRANCH="${4:-dev}"

SSHD_DROP_IN="/etc/ssh/sshd_config.d/00-zero-bringup.conf"

run_as_root() {
  if [[ "$EUID" -eq 0 ]]; then
    "$@"
  else
    sudo "$@"
  fi
}

if [[ "$OS_TYPE" != "Darwin" ]]; then
  echo "❌ This SSH host setup supports macOS only. Exiting."
  exit 1
fi

read -rp "Set up password-based SSH access for downstream Ansible? [y/N]: " ssh_setup_answer
if [[ ! "$ssh_setup_answer" =~ ^[Yy]$ ]]; then
  echo "ℹ️  SSH host setup skipped."
  exit 0
fi

bootstrap_user="${SUDO_USER:-$(id -un)}"
if [[ "$bootstrap_user" == "root" ]]; then
  echo "❌ Refusing to enable password-based SSH access for root."
  echo "   Run zeroBringupAutomationHost as the non-root user Ansible should use."
  exit 1
fi
if ! id "$bootstrap_user" &>/dev/null; then
  echo "❌ Current host user '$bootstrap_user' does not exist."
  exit 1
fi

echo "ℹ️  Ansible will connect as the current host user: $bootstrap_user"
echo "🔐 Confirm the existing login password for '$bootstrap_user'."
# Omitting the password makes dscl collect it securely; it never enters a shell
# variable, process argument, environment variable, or local file.
/usr/bin/dscl . -authonly "$bootstrap_user"

run_as_root /usr/sbin/dseditgroup -o edit -a "$bootstrap_user" -t user admin
echo "✅ Ensured '$bootstrap_user' has administrator privileges."

sshd_drop_in_tmp="$(mktemp)"
trap 'rm -f "${sshd_drop_in_tmp:-}"' EXIT
printf '%s\n' \
  '# Managed by zeroBringupAutomationHost for temporary Ansible access.' \
  'PasswordAuthentication yes' \
  'PermitEmptyPasswords no' > "$sshd_drop_in_tmp"

run_as_root /usr/bin/install -d -m 0755 /etc/ssh/sshd_config.d
run_as_root /usr/bin/install -m 0644 "$sshd_drop_in_tmp" "$SSHD_DROP_IN"

if ! run_as_root /usr/sbin/systemsetup -setremotelogin on; then
  echo "❌ Could not enable Remote Login. On recent macOS versions, grant your"
  echo "   terminal Full Disk Access, then rerun this bootstrap."
  exit 1
fi

run_as_root /usr/sbin/sshd -t
effective_password_auth=$(run_as_root /usr/sbin/sshd -T \
  -C "user=${bootstrap_user},host=$(hostname),addr=127.0.0.1" \
  | awk '$1 == "passwordauthentication" { print $2; exit }')
if [[ "$effective_password_auth" != "yes" ]]; then
  echo "❌ sshd still reports PasswordAuthentication=$effective_password_auth."
  echo "   Check earlier files and Match blocks in /etc/ssh/sshd_config."
  exit 1
fi

remote_login_status=$(run_as_root /usr/sbin/systemsetup -getremotelogin)
if [[ "$remote_login_status" != *"On"* ]]; then
  echo "❌ Remote Login did not report an enabled state: $remote_login_status"
  exit 1
fi

ssh_port=$(run_as_root /usr/sbin/sshd -T \
  -C "user=${bootstrap_user},host=$(hostname),addr=127.0.0.1" \
  | awk '$1 == "port" { print $2; exit }')
local_host_name=$(scutil --get LocalHostName 2>/dev/null || true)
if [[ -n "$local_host_name" ]]; then
  host_address="${local_host_name}.local"
else
  host_address="$(hostname)"
fi

echo "✅ SSH automation-host access is ready."
echo "   User: $bootstrap_user"
echo "   Host: $host_address"
echo "   Port: ${ssh_port:-22}"
echo "⚠️  After Ansible installs its permanent key, disable password auth and"
echo "   remove '$SSHD_DROP_IN' if it is no longer needed."
