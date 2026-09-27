#!/bin/bash
# =============================================================================
# Script Name  : zeroBringupAutomationHost.sh
# Description  : Independently prepares an Ubuntu or macOS host for an initial
#                password-based Ansible connection. This does not run the
#                developer-workstation bootstrap.
# Usage        : bash -c "$(curl -fsSL https://raw.githubusercontent.com/kopecn/zeroBringup/refs/heads/dev/zeroBringupAutomationHost.sh)"
# Prerequisites: Ubuntu or macOS; internet access to reach GitHub (not required
#                with --local); sudo access from the current non-root host user
# Flags        : --local  Source the setup script from sibling zeroScripts/
#                         instead of fetching it (used for local testing).
#                --prod   Fetch the setup script from the released prod branch
#                         instead of the canonical dev branch.
# Side Effects : On user confirmation, delegates SSH configuration to the
#                matching zeroScripts/<os>/setupHostSSH.sh.
# =============================================================================
set -euo pipefail
IFS=$'\n\t'

DEFAULT_GITHUB_PROJECT="kopecn"
DEFAULT_GITHUB_USER="kopecn"
DEFAULT_LAUNCH_REPO="zeroBringup"
DEFAULT_LAUNCH_SCRIPT="zeroScripts"
DEFAULT_BRANCH="dev"
PROD_BRANCH="prod"

USE_LOCAL=0
INSTALL_BRANCH="$DEFAULT_BRANCH"
for arg in "$@"; do
    case "$arg" in
        --local) USE_LOCAL=1 ;;
        --prod) INSTALL_BRANCH="$PROD_BRANCH" ;;
        *) echo "❌ Unknown argument: $arg (supported: --local, --prod)"; exit 1 ;;
    esac
done

echo "🌿 Branch: $INSTALL_BRANCH"

case "$(uname)" in
    Darwin)
        OS_TYPE="Darwin"
        SETUP_SCRIPT="macOS/setupHostSSH.sh"
        ;;
    Linux)
        # shellcheck source=/dev/null
        [[ -f /etc/os-release ]] && . /etc/os-release
        if [[ "${ID:-}" != "ubuntu" ]]; then
            echo "❌ Automation-host setup supports Ubuntu and macOS only."
            exit 1
        fi
        OS_TYPE="ubuntu"
        SETUP_SCRIPT="ubuntu/setupHostSSH.sh"
        ;;
    *)
        echo "❌ Automation-host setup supports Ubuntu and macOS only."
        exit 1
        ;;
esac

if [[ "$USE_LOCAL" -eq 1 ]]; then
    LOCAL_SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/${DEFAULT_LAUNCH_SCRIPT}"
    script_source="${LOCAL_SCRIPTS_DIR}/${SETUP_SCRIPT}"
    echo "🧪 LOCAL mode: sourcing $script_source"
    if [[ ! -f "$script_source" ]]; then
        echo "❌ Local script not found: $script_source"
        exit 1
    fi
    script_body="$(cat "$script_source")"
else
    script_url="https://raw.githubusercontent.com/${DEFAULT_GITHUB_PROJECT}/${DEFAULT_LAUNCH_REPO}/refs/heads/${INSTALL_BRANCH}/${DEFAULT_LAUNCH_SCRIPT}/${SETUP_SCRIPT}"
    if ! script_body="$(curl -fsSL "$script_url")"; then
        echo "❌ Failed to download $SETUP_SCRIPT from $script_url"
        exit 1
    fi
fi

echo "▶️ Running $SETUP_SCRIPT ..."
if ! /bin/bash -c "$script_body" "$SETUP_SCRIPT" \
    "$DEFAULT_GITHUB_PROJECT" "$DEFAULT_GITHUB_USER" "$OS_TYPE" "$INSTALL_BRANCH"; then
    echo "❌ Error running $SETUP_SCRIPT"
    exit 1
fi

echo "✅ Automation-host bootstrap completed successfully."
