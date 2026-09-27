#!/bin/bash
# =============================================================================
# Script Name  : setupHostSSH.sh (ubuntu)
# Description  : Optionally prepares an Ubuntu host for a first Ansible
#                connection over SSH using the invoking user's username and a
#                password collected from a hidden interactive prompt.
# Prerequisites: Ubuntu with sudo access and internet access for apt
# Side Effects : Installs openssh-server; sets the invoking user's password and
#                adds that user to the sudo group; enables password auth in
#                /etc/ssh/sshd_config.d/00-zero-bringup.conf; enables and
#                restarts ssh; permits the OpenSSH profile when UFW is active.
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
OS_TYPE="${3:-$( . /etc/os-release 2>/dev/null && echo "${ID:-$(uname)}" )}"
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

if [[ "$OS_TYPE" != "ubuntu" ]]; then
  echo "❌ This SSH host setup currently supports Ubuntu only. Exiting."
  exit 1
fi

read -rp "Set up password-based SSH access for downstream Ansible? [y/N]: " ssh_setup_answer

if [[ ! "$ssh_setup_answer" =~ ^[Yy]$ ]]; then
  echo "ℹ️  SSH host setup skipped."
  exit 0
fi

bootstrap_user="${SUDO_USER:-$(id -un)}"

# Password login as root would also require weakening PermitRootLogin. Require
# the bootstrap to be launched from the account Ansible should use instead.
if [[ "$bootstrap_user" == "root" ]]; then
  echo "❌ Refusing to enable password-based SSH access for root."
  echo "   Run zeroBringupAutomationHost as the non-root user Ansible should use."
  exit 1
fi

echo "ℹ️  Ansible will connect as the current host user: $bootstrap_user"

echo "🔧 Installing and enabling the OpenSSH server..."
run_as_root apt-get update
run_as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y openssh-server

if ! id "$bootstrap_user" &>/dev/null; then
  echo "❌ Current host user '$bootstrap_user' does not exist in the account database."
  exit 1
fi

run_as_root usermod --append --groups sudo "$bootstrap_user"
echo "🔐 Set the temporary SSH password for '$bootstrap_user'."
run_as_root passwd "$bootstrap_user"
echo "✅ Set the password and sudo-group membership for '$bootstrap_user'."

# Ubuntu's sshd_config includes this directory near the start of the main
# config. The 00 prefix makes this setting precede cloud-image drop-ins such as
# 60-cloudimg-settings.conf, since sshd uses the first value it encounters.
sshd_drop_in_tmp="$(mktemp)"
trap 'rm -f "${sshd_drop_in_tmp:-}"' EXIT
printf '%s\n' \
  '# Managed by zeroBringupAutomationHost for temporary Ansible access.' \
  'PasswordAuthentication yes' \
  'PermitEmptyPasswords no' > "$sshd_drop_in_tmp"

run_as_root install -d -m 0755 /etc/ssh/sshd_config.d
run_as_root install -m 0644 "$sshd_drop_in_tmp" "$SSHD_DROP_IN"

SSHD_BIN="$(command -v sshd 2>/dev/null || true)"
if [[ -z "$SSHD_BIN" && -x /usr/sbin/sshd ]]; then
  SSHD_BIN="/usr/sbin/sshd"
fi
if [[ -z "$SSHD_BIN" ]]; then
  echo "❌ openssh-server was installed, but sshd could not be found."
  exit 1
fi
run_as_root "$SSHD_BIN" -t

effective_password_auth=$(run_as_root "$SSHD_BIN" -T \
  -C "user=${bootstrap_user},host=$(hostname),addr=127.0.0.1" \
  | awk '$1 == "passwordauthentication" { print $2; exit }')
if [[ "$effective_password_auth" != "yes" ]]; then
  echo "❌ sshd still reports PasswordAuthentication=$effective_password_auth."
  echo "   Check earlier Include files and Match blocks in /etc/ssh/sshd_config."
  exit 1
fi

run_as_root systemctl enable --now ssh
run_as_root systemctl restart ssh

if command -v ufw &>/dev/null && run_as_root ufw status | grep -q '^Status: active'; then
  run_as_root ufw allow OpenSSH
  echo "✅ Allowed the OpenSSH profile through active UFW."
fi

ssh_port=$(run_as_root "$SSHD_BIN" -T \
  -C "user=${bootstrap_user},host=$(hostname),addr=127.0.0.1" \
  | awk '$1 == "port" { print $2; exit }')
host_addresses=$(hostname -I 2>/dev/null || true)
host_addresses="${host_addresses:-$(hostname)}"

echo "✅ SSH bootstrap access is ready."
echo "   User:      $bootstrap_user"
echo "   Port:      ${ssh_port:-22}"
echo "   Addresses: $host_addresses"
echo "⚠️  After Ansible installs its permanent key/account, disable password"
echo "   authentication and remove '$SSHD_DROP_IN' if it is no longer needed."
