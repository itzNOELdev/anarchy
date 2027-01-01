# What each user may do

Decided and built 2027-01-01. It comes before [local builds](2027-01-01-local-builds-design.md), which use it.

An administrator chooses what the others on this computer may do: one set of defaults for every standard account, and exceptions for one person. Administrators may do everything and have no list.

## The list

| Permission | Key | Default | Choices |
| --- | --- | --- | --- |
| Update the system | `update` | Ask an administrator | all three |
| Update firmware | `firmware` | Ask an administrator | all three |
| Shut down or restart while others are signed in | `power` | Ask an administrator | all three |
| Install apps for everyone | `apps` | Ask an administrator | all three |
| Change the hostname, time zone, region and DNS | `system` | Ask an administrator | all three |
| Printers, firewall, and Wi-Fi for everyone | `devices` | Ask an administrator | all three |
| Switch the edition (and the channel, with local builds) | `edition` | Ask an administrator | all three |
| Use the TPM for an SSH key | `tpm` | Not allowed | Allowed, Not allowed |

- **Allowed**: it just happens, when the person is at the screen. Over SSH it asks.
- **Ask an administrator**: one of them types their password.
- **Not allowed**: refused at once, with a line saying an administrator can change it.

A person's own setting wins over the default; without one they follow it, also when it changes later.

The TPM has no "ask", as a program opens the chip directly. Its row warns that whoever can use the chip can also erase it, with the key that unlocks the drive.

Never on the list, because each amounts to making somebody an administrator: `sudo`, Docker without `sudo`, adding packages to the image, an own Containerfile, Dev builds, `reynard dev try` and `link`, managing accounts, and this list. Somebody who needs those is made an administrator.

## Where it is set

- **Settings > Users > Standard accounts**: the defaults, one row per permission.
- **Settings > Users > a person**: the same rows, each starting at "Default" with what that currently means. Hidden for administrators.
- **Terminal**: `reynard user allow|ask|deny <person> <permission>`, `reynard user reset <person> [permission]`, and `reynard user permissions [person]`. `--default` in place of a person changes the defaults.

Everybody can read the list. Every change asks for an administrator's password, as the rest of Settings > Users does. Changes count at once, without signing out.

## How it works

- `/etc/reynard/permissions.json` holds only what differs from our defaults: `{"default": {"update": "allow"}, "users": {"bob": {"power": "deny"}}}`. Root owns it.
- The root half of `reynard-user` checks the names and values, saves the file, and writes the same list to `/etc/polkit-1/rules.d/10-reynard-permissions.rules`, as only polkit can read that folder. polkit reloads by itself. Nothing runs in the background.
- What each permission covers stays in the image's `49-reynard.rules`, so an update can correct it. It answers `YES`, `AUTH_ADMIN` or `NO`, never for administrators, and takes the list afresh at each load, as polkit would otherwise keep the old one after the file is gone or broken.
- The image update, the edition switch, DNS and the firewall are allowed by their exact commands, arguments included. The region's two files got a root helper of their own, `reynard-region-root`. What amounts to root, such as unsigned firmware or a custom DNS server, can be refused but never given away.
- The TPM: udev and `reynard-user` put whoever is allowed on the chip's access list, which takes effect at once, where a group would need a new login.
- Deleting an account deletes its exceptions, so the next person with that name doesn't inherit them. Making somebody an administrator keeps them for if that is undone.
- Commands read the same answer first, so a refusal comes before any other question.
- With `update` allowed, `reynard update` updates the image for that person too, and the bar tells them about updates.

If the file can't be read or has something unknown in it, the built-in defaults apply, never more.

## Checks

- Rule tests for every permission, each of the three choices, default against exception, an administrator, somebody over SSH, and a damaged file.
- The helpers refuse any argument outside what they are for.
- In a VM as Ann and Bob: each permission in each choice, a change while Bob is signed in, deleting and re-adding Bob, and an image update that keeps the list.
- Settings at 1280x720 at 2x, and pictures for the user before it is committed.
- The manual's "Sharing a Computer" explains it.
