# Security

Anarchy is designed so a lost laptop or an unattended agent session stays under control. Out of the box:

- **Security fixes ship with the image.** Fedora and Mink OS security updates land atomically on every `bootc` image rebuild and update via `anarchy update`.
- **Disk unlock and login stay native.** On LUKS-encrypted Mink OS installations, Anarchy renders a native dracut unlock prompt (`rouse`) directly from your active theme's colors and hands off cleanly to `greetd`.
- **Services and Docker stay locked down.** SSH logins are disabled by default, [the firewall](36-networking.md#the-firewall) blocks incoming connections, published container ports included, and your user account is not placed in the `docker` group automatically.

For fingerprint and FIDO2 hardware authentication, see [hardware authentication](38-hardware-authentication.md).

## Changing your passwords

On LUKS-encrypted drives provisioned alongside your login account, _Update > Password_ in the Anarchy menu (`Super + Space`) or `anarchy security password` updates your LUKS drive passphrase and login password together so they stay in sync. On unencrypted drives, it updates your login password only.

To change the passphrase of another encrypted drive, run `anarchy drive password` in a terminal.

## Starting up without typing a password

Both of these are in Settings, under _Login & Security > Starting Up_.

**Unlock the drive automatically** is there when your drive is encrypted and your computer has a TPM 2.0, a chip that can keep a key for the drive. From the next start, the chip unlocks the drive and the password isn't asked for. You can also set a PIN, which you then type instead of the password. From a terminal, it's `anarchy security tpm unlock`.

Your drive's password always keeps working. It's asked for whenever the chip won't give up its key, such as after you turn Secure Boot on or off, or when the drive is moved to another computer. If that keeps happening, use _Change…_ to set it up again.

- **A drive taken out of the computer stays locked**, with or without a PIN.
- **The whole computer is another matter.** Without a PIN, it unlocks for whoever turns it on. If Secure Boot is off as well, they can even read the drive from another system. Use a PIN on a laptop you carry around.
- **Too many wrong PINs** make the chip refuse for a while. Type the drive's password instead.

**Log in automatically** goes straight to your desktop instead of asking for your login password. The lock screen still asks for it. Saved passwords are kept in a separate store that isn't locked with your password, so some apps may ask you to sign in to them again, and the drive's encryption is what protects it. From a terminal, it's `anarchy security autologin`, and `anarchy security autologin --disable` turns it off.

With both on and no PIN, nothing is asked between the power button and your desktop.

## Passwordless sudo

Sometimes you want `sudo` to stop asking, most often when an AI agent is doing a long stretch of system work for you. _Sudo without a password_ in Settings, under _Login & Security_, turns that on, and it stays on, across reboots too, until you turn it off. A red warning icon sits beside the other indicators in the top bar the whole time. Click it, or run the command again, to turn passwordless sudo off. From a terminal, it's `anarchy security passwordless sudo`.

While it's on, any program running as you can run commands as `root` without asking, so only leave it on while you need it.

## SSH keys

Every computer with TPM 2.0 can create a machine-bound SSH key backed by that chip via `anarchy security ssh key`. Its private key material is sealed to the local TPM and cannot be copied off the machine.

Sign in with GitHub CLI (`gh auth login`) to reveal GitHub key helpers in Settings, under _Login & Security_:

1. **Publish SSH key to GitHub** (`anarchy security ssh publish`) creates the TPM key if absent and adds its public key to your GitHub account.
2. **SSH server** (`anarchy security sshd`) turns on `sshd` with key-only authentication (disabling password SSH logins), or turns it back off.
3. **Sync SSH keys from GitHub** (`anarchy security ssh sync`) keeps `~/.ssh/authorized_keys` synced to your GitHub account's keys (pinned by GitHub account ID).
4. **Revoke SSH key on GitHub** (`anarchy security ssh revoke`) opens GitHub so you can remove a retired or lost machine's key before re-syncing.

## SSH agent

On systems with TPM 2.0, Anarchy uses `ssh-tpm-agent` alongside standard OpenSSH keys added with `ssh-add`. You can manage TPM vs `gcr-ssh-agent` routing in the same place.

If you use 1Password's SSH agent (`IdentityAgent` in `~/.ssh/config`), `anarchy security ssh key` reports the override, and `~/.config/systemd/user/ssh-tpm-agent.service.d/` lets you compose them if desired.

## Sudoless Docker

By default, running containers with Docker requires `sudo` because membership in the `docker` group grants root-equivalent access over the host filesystem. If you explicitly want passwordless `docker`, turn on _Docker without sudo_ in Settings, under _Login & Security_ (`anarchy security sudoless docker`).

## Image signing and verification

CI signs every published Anarchy candidate digest with Cosign (legacy registry signature tags) using [`cosign.pub`](../../cosign.pub), and promotes only verified digests to `:latest` and dated tags.

Verify any Anarchy image tag or digest before switching:

```bash
cosign verify --key https://raw.githubusercontent.com/itzNOELdev/anarchy/main/cosign.pub ghcr.io/itznoeldev/anarchy:latest
```

Keep in mind that `/usr/share/containers/policy.json` defaults to `insecureAcceptAnything` for registries outside Red Hat. Therefore, `bootc switch` and `bootc upgrade` do not reject unsigned pulls automatically unless you run `cosign verify` beforehand (and switch to the verified `@sha256:...` digest) or add a `sigstoreSigned` rule for `ghcr.io/itznoeldev` in `/etc/containers/policy.json`.
