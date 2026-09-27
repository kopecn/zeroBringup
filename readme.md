# Zero Bringup

Zero Bringup has two independent entry points. A machine can be a developer
workstation, an Ansible-managed automation host, or both; neither bootstrap
runs or depends on the other.

## Developer workstation

The workstation bootstrap configures a fresh macOS or Ubuntu development
environment: prerequisites, Git, GitHub SSH authentication, and the personal
repository/tooling layout.

Canonical `dev` branch:

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/kopecn/zeroBringup/refs/heads/dev/zeroBringupHostWorkstation.sh)"
```

Released `prod` branch:

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/kopecn/zeroBringup/refs/heads/prod/zeroBringupHostWorkstation.sh)" zeroBringupHostWorkstation.sh --prod
```

`dev` is the default throughout the workstation chain. `--prod` switches both
the downloaded sub-scripts and every repository installed downstream. The
extra script-name argument supplies `$0`, which `bash -c` requires before flags.

## Automation host

The automation-host bootstrap independently enables an Ubuntu or macOS machine
for an initial password-based Ansible connection.

Canonical `dev` branch:

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/kopecn/zeroBringup/refs/heads/dev/zeroBringupAutomationHost.sh)"
```

Released `prod` branch:

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/kopecn/zeroBringup/refs/heads/prod/zeroBringupAutomationHost.sh)" zeroBringupAutomationHost.sh --prod
```

It first asks whether to proceed. Choosing yes always uses the current non-root
host username (`$SUDO_USER` when launched through `sudo`, otherwise `id -un`)
and an operating-system password prompt. No password can be supplied through a
zeroBringup option or environment variable, and no password is stored by these
scripts.

On Ubuntu, it:

- installs and starts `openssh-server`;
- adds the current user to the `sudo` group;
- invokes `passwd` to securely set and confirm that user's password;
- enables SSH password authentication; and
- permits the `OpenSSH` UFW profile when UFW is active.

On macOS, it:

- securely verifies the current user's existing login password with `dscl`;
- ensures the current user is in the `admin` group;
- enables SSH password authentication; and
- enables macOS Remote Login.

Recent macOS versions may require the terminal application to have Full Disk
Access before `systemsetup` can enable Remote Login. Network, router, or cloud
firewalls outside UFW/macOS still need to permit the reported SSH port.

Password access is intended only for first contact. The downstream playbook
should install its permanent SSH key, disable password authentication, and
remove `/etc/ssh/sshd_config.d/00-zero-bringup.conf` when bootstrap access is no
longer required.

## How the entry points compose

```mermaid
flowchart LR
    Host["New macOS or Ubuntu host"] --> Choice{"Choose either or both"}
    Choice --> Workstation["zeroBringupHostWorkstation.sh"]
    Choice --> Automation["zeroBringupAutomationHost.sh"]
    Workstation --> DevReady["Developer tools ready"]
    Automation --> Prompt{"Enable Ansible SSH access?"}
    Prompt -->|yes| Managed["Current user + sshd/Remote Login"]
    Prompt -->|no| Skip["No automation-host changes"]
```

## Layout

| Path | Runs on | Purpose |
| --- | --- | --- |
| `zeroBringupHostWorkstation.sh` | macOS, Ubuntu | Independent developer-workstation entry point |
| `zeroBringupAutomationHost.sh` | macOS, Ubuntu | Independent Ansible-host entry point |
| `zeroScripts/macOS/setupXcodeAndBrew.sh` | macOS | Install Xcode Command Line Tools and Homebrew |
| `zeroScripts/macOS/setupGit.sh` | macOS | Install and configure Git |
| `zeroScripts/ubuntu/setupGit.sh` | Ubuntu | Install and configure Git |
| `zeroScripts/macOS/setupHostSSH.sh` | macOS | Enable current-user SSH access and Remote Login |
| `zeroScripts/ubuntu/setupHostSSH.sh` | Ubuntu | Enable current-user SSH access and OpenSSH server |
| `zeroScripts/common/setupSSHandGithub.sh` | both | Configure outbound GitHub SSH authentication |
| `zeroScripts/common/pullBashTools.sh` | both | Clone and install personal repositories/tools |

For local testing, use the explicit Make targets:

```sh
make workstation-local
make automation-host-local
```
