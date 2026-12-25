# Security

Anarchy is designed so a lost laptop or an unattended agent session stays under control. Out of the box:

- **Security fixes ship with the image.** Fedora and Mink OS security updates land atomically on every `bootc` image rebuild and update via `anarchy update`.
- **Disk unlock and login stay native.** On LUKS-encrypted Mink OS installations, Anarchy renders a native dracut unlock prompt (`rouse`) directly from your active theme's colors and hands off cleanly to `greetd`.
- **Services and Docker stay locked down.** SSH logins are disabled by default, [the firewall](36-networking.md#the-firewall) blocks incoming connections, published container ports included, and your user account is not placed in the `docker` group automatically.

For fingerprint and FIDO2 hardware authentication, see [hardware authentication](38-hardware-authentication.md).

## Changing your passwords

On LUKS-encrypted drives provisioned alongside your login account, _Update > Password_ in the Anarchy menu (`Super + Space`) or `anarchy security password` updates your LUKS drive passphrase and login password together so they stay in sync. On unencrypted drives, it updates your login password only.

To change the passphrase of another encrypted drive, run `anarchy drive password` in a terminal.

## Passwordless sudo

When you want `sudo` to stop prompting temporarily — for example while an AI agent runs system maintenance — open _Setup > Security > Passwordless Sudo_. Choose **15 minutes**, **1 Hour**, **1 Day**, or **Permanently**. A warning indicator stays visible in the top bar while active; click it or run the menu entry again to turn access off.

From the terminal, pass minutes (`1` to `1440`) or `permanent`:

```bash
anarchy security passwordless sudo 30
```

Timed access expires automatically and clears on reboot. While enabled, any process running as your user can run commands as `root` without prompting, so only leave it on while needed.

## SSH keys

Every computer with TPM 2.0 can create a machine-bound SSH key backed by that chip via `anarchy security ssh key`. Its private key material is sealed to the local TPM and cannot be copied off the machine.

Sign in with GitHub CLI (`gh auth login`) to reveal GitHub key helpers under _Setup > Security > SSH_:

1. **Publish SSH Key to GitHub** (`anarchy security ssh publish`) creates the TPM key if absent and adds its public key to your GitHub account.
2. **Allow SSH Logins** (`anarchy security sshd`) turns on `sshd` with key-only authentication (disabling password SSH logins). **Stop SSH Logins** turns `sshd` back off.
3. **Sync SSH Keys from GitHub** (`anarchy security ssh sync`) keeps `~/.ssh/authorized_keys` synced to your GitHub account's keys (pinned by GitHub account ID).
4. **Revoke SSH Key on GitHub** (`anarchy security ssh revoke`) opens GitHub so you can remove a retired or lost machine's key before re-syncing.

## SSH agent

On systems with TPM 2.0, Anarchy uses `ssh-tpm-agent` alongside standard OpenSSH keys added with `ssh-add`. You can manage TPM vs `gcr-ssh-agent` routing under _Setup > Security > SSH_.

If you use 1Password's SSH agent (`IdentityAgent` in `~/.ssh/config`), `anarchy security ssh key` reports the override, and `~/.config/systemd/user/ssh-tpm-agent.service.d/` lets you compose them if desired.

## Sudoless Docker

By default, running containers with Docker requires `sudo` because membership in the `docker` group grants root-equivalent access over the host filesystem. If you explicitly want passwordless `docker`, toggle _Setup > Security > Sudoless Docker_ (`anarchy security sudoless docker`).

## Image signing and verification

CI signs every published Anarchy candidate digest with Cosign (legacy registry signature tags) using [`cosign.pub`](../../cosign.pub), and promotes only verified digests to `:latest` and dated tags.

Verify any Anarchy image tag or digest before switching:

```bash
cosign verify --key https://raw.githubusercontent.com/itzNOELdev/anarchy/main/cosign.pub ghcr.io/itznoeldev/anarchy:latest
```

Keep in mind that `/usr/share/containers/policy.json` defaults to `insecureAcceptAnything` for registries outside Red Hat. Therefore, `bootc switch` and `bootc upgrade` do not reject unsigned pulls automatically unless you run `cosign verify` beforehand (and switch to the verified `@sha256:...` digest) or add a `sigstoreSigned` rule for `ghcr.io/itznoeldev` in `/etc/containers/policy.json`.
