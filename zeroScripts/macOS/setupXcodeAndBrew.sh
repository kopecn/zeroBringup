#!/bin/bash
# =============================================================================
# Script Name  : setupXcodeAndBrew.sh (macOS)
# Description  : Ensures the Xcode Command Line Tools (CLT) and Homebrew are
#                installed, then installs the latest full Xcode via `xcodes` —
#                the prerequisites every later macOS setup script depends on.
#                Idempotent: skips whatever is already present.
# Prerequisites: macOS (Darwin); internet access; an administrator account
#                (the CLT and Homebrew installers prompt for the login password;
#                `xcodes` prompts for an Apple ID to download Xcode)
# Side Effects : Installs the Command Line Tools via `xcode-select --install`;
#                installs Homebrew via its official install script; appends the
#                `brew shellenv` line to ~/.zprofile on Apple Silicon so brew is
#                on PATH in future shells; installs `xcodes` via Homebrew; installs
#                the latest Xcode to /Applications and selects it with
#                `sudo xcode-select -s`.
# =============================================================================
set -euo pipefail
IFS=$'\n\t'

# --- Positional contract (forwarded by zeroBringupHostWorkstation.sh) ---------
# $1 = GitHub project/owner, $2 = GitHub user, $4 = install branch. Accepted
# for a uniform calling convention; only $3 (OS type) is consumed, as the
# sanity guard below.
# shellcheck disable=SC2034
GITHUB_PROJECT="${1:-kopecn}"
# shellcheck disable=SC2034
GITHUB_USER="${2:-kopecn}"
OS_TYPE="${3:-$(uname)}"
# shellcheck disable=SC2034
INSTALL_BRANCH="${4:-dev}"

# Sanity guard: macOS-only.
if [[ "$OS_TYPE" != "Darwin" ]]; then
  echo "❌ This script is macOS-only (Xcode CLT + Homebrew). Exiting."
  exit 1
fi

# -----------------------------------------------------------------------------
# ensure_command_line_tools
#   Ensures the Xcode Command Line Tools are installed. `xcode-select -p`
#   succeeds only when an active developer directory is set, so it doubles as
#   the presence check. If missing, triggers the GUI installer and waits for
#   the user to complete it (the installer runs asynchronously in its own
#   window and cannot be driven headlessly).
# -----------------------------------------------------------------------------
ensure_command_line_tools() {
  if xcode-select -p &>/dev/null; then
    echo "ℹ️  Command Line Tools already installed at: $(xcode-select -p)"
    return 0
  fi

  echo "🔧 Installing Xcode Command Line Tools..."
  echo "   A system dialog will open — click \"Install\" and accept the license."
  xcode-select --install || true

  # Block until the CLT are actually present. The installer is async, so poll.
  until xcode-select -p &>/dev/null; do
    read -rp "⏳ Press ENTER once the Command Line Tools install has finished..."
  done
  echo "✅ Command Line Tools installed at: $(xcode-select -p)"
}

# -----------------------------------------------------------------------------
# ensure_homebrew
#   Installs Homebrew if `brew` is not already on PATH, then loads its shell
#   environment for the current session. On Apple Silicon brew lives at
#   /opt/homebrew; on Intel at /usr/local. Persists the shellenv line to
#   ~/.zprofile so future shells find brew without re-running this script.
# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
# persist_shellenv <brew_bin>
#   Append the `brew shellenv` line to ~/.zprofile so future login shells find
#   brew. Idempotent. Runs whether brew was installed just now or already
#   present — an existing install with no ~/.zprofile entry is exactly how a
#   machine ends up with brew on disk but off PATH.
# -----------------------------------------------------------------------------
persist_shellenv() {
  local brew_bin="$1"
  local shellenv_line="eval \"\$(${brew_bin} shellenv)\""

  if ! grep -Fxq "$shellenv_line" "$HOME/.zprofile" 2>/dev/null; then
    echo "$shellenv_line" >> "$HOME/.zprofile"
    echo "✅ Added Homebrew to PATH in ~/.zprofile"
  fi
}

ensure_homebrew() {
  # Brew may be installed but absent from PATH: this runs as a non-login,
  # non-interactive shell, so the ~/.zprofile line below is not in effect.
  # Resolve the known install locations before concluding it is missing —
  # otherwise a machine that already has Homebrew re-runs the installer.
  if ! command -v brew &>/dev/null; then
    local candidate
    for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
      if [[ -x "$candidate" ]]; then
        eval "$("$candidate" shellenv)"
        break
      fi
    done
  fi

  if command -v brew &>/dev/null; then
    echo "ℹ️  Homebrew already installed at: $(command -v brew)"
    persist_shellenv "$(command -v brew)"
    return 0
  fi

  echo "🍺 Installing Homebrew..."
  # Official installer; also installs the CLT itself if still missing.
  NONINTERACTIVE=1 /bin/bash -c \
    "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

  # Locate the freshly installed brew (PATH is not yet updated this session).
  local brew_bin=""
  if [[ -x /opt/homebrew/bin/brew ]]; then
    brew_bin="/opt/homebrew/bin/brew"       # Apple Silicon
  elif [[ -x /usr/local/bin/brew ]]; then
    brew_bin="/usr/local/bin/brew"          # Intel
  else
    echo "❌ Homebrew install did not produce a brew binary. Exiting."
    exit 1
  fi

  # Load brew into this session and persist for future zsh login shells.
  eval "$("$brew_bin" shellenv)"
  persist_shellenv "$brew_bin"

  echo "✅ Homebrew installed: $(brew --version | head -n1)"
}

# -----------------------------------------------------------------------------
# ensure_xcode
#   Installs the latest full Xcode with `xcodes` (third-party; installed via
#   Homebrew), selects it as the active developer directory, and prints the
#   Swift version as a check. Requires Homebrew, so it runs after
#   ensure_homebrew. `xcodes install --latest` skips a version that is already
#   installed.
# -----------------------------------------------------------------------------
ensure_xcode() {
  if ! command -v xcodes &>/dev/null; then
    echo "🔧 Installing xcodes..."
    brew install xcodes
  fi

  echo "🔧 Installing the latest Xcode..."
  xcodes install --latest

  echo "🔧 Selecting /Applications/Xcode.app as the active developer directory..."
  sudo xcode-select -s /Applications/Xcode.app

  echo "✅ Xcode ready: $(swift --version 2>&1 | head -n1)"
}

echo "🚀 Bootstrapping macOS prerequisites (Command Line Tools + Homebrew + Xcode)..."
ensure_command_line_tools
ensure_homebrew
ensure_xcode
echo "✅ macOS prerequisites ready."
