# Sharing a Computer

Everyone who uses the computer can have an account of their own, with their own password, files, theme, wallpaper and app settings. Nobody can open anybody else's files.

## Adding somebody

Open Settings, go to _Users_ and choose _Add_. Type their name, a username (Reynard suggests one) and a password they can change later. You need an administrator's password for this.

An **administrator** can change the system, install apps for everyone and manage the other accounts. A **standard** account can do everything else. When it tries something that is an administrator's, such as renaming the computer, an administrator can type their password to allow it. Reynard always keeps at least one administrator.

Click somebody in the list to change their name, make them an administrator, give them a new password if they forgot theirs, or delete their account. When you delete an account, you choose whether to keep its files. Kept files move to `/home/<username>.deleted`, which only administrators can open.

From the terminal, `reynard user` does the same: `reynard user add ann --name "Ann Lee"`.

## Choosing what somebody may do

Somebody can be trusted with one thing, such as updating the system, without being made an administrator. In _Settings > Users_, _Standard Accounts_ sets what everybody who isn't an administrator may do. The same list on a person's own page is just for them, and counts instead of the defaults.

| | |
| --- | --- |
| **Allowed** | It happens, without an administrator's password |
| **Ask an administrator** | An administrator types their password each time. This is how everything starts, apart from the TPM |
| **Not allowed** | It's refused, password or not |

- **Update the system**, and **update firmware**
- **Shut down while others are signed in**, or restart
- **Install apps for everyone**, and remove them
- **Change the computer's settings**: its hostname, time zone, region and DNS
- **Manage devices and networks**: printers, the firewall, and Wi-Fi networks everybody uses
- **Switch the edition**
- **Use the TPM for an SSH key**. This is only ever allowed or not allowed, and off to begin with: whoever can use the chip can also erase it, along with the key that [unlocks the drive](49-security.md#starting-up-without-typing-a-password).

Changes count at once, and take an administrator's password. _Allowed_ is for somebody at the computer: over SSH it still asks. Anything else an administrator can do, such as `sudo`, can't be given away on its own.

From the terminal:

```bash
reynard user permissions bob
reynard user allow bob update
reynard user deny --default power
reynard user reset bob
```

## Switching between people

With more than one account, _Switch User_ appears in the _System_ menu and behind the power button on the lock screen. It locks your desktop and shows the login screen for the next person. Your apps keep running, and when you sign in again your desktop is as you left it.

Anybody can shut down or restart the computer while they're the only one signed in. When somebody else is, it takes an administrator, as the others would lose what they have open, unless you're [allowed to](#choosing-what-somebody-may-do).

Each open desktop uses memory. On a computer with 8 GB or less, it's better to log out when somebody else will be using it for a while.

[Tiny mode](50-troubleshooting.md#the-desktop-wont-start-or-the-machine-has-too-little-memory-for-it) has no lock screen, so there you log out instead, and the login screen lets anyone sign in.

## What is shared

- **Apps** an administrator installs are there for everyone, as one copy. A standard account can install apps too, but only for itself. Everyone has their own settings in an app, whoever installed it.
- **Updates** of the system are an administrator's, or of whoever they let. For anyone else, `reynard update` updates their own apps and tools.
- **Homebrew** has one copy of each tool for the whole computer, which administrators install.
- **Printers, Bluetooth devices** and the Wi-Fi networks an administrator joins belong to the computer.
- **Firmware** is an administrator's to update, or of whoever they let.
- **Faces and fingerprints** belong to one account each, and are deleted with it.

## With an encrypted drive

The drive has one password for the whole computer, asked for when it starts. Give it to everyone who should be able to turn the computer on, or let the computer [unlock the drive by itself](49-security.md#starting-up-without-typing-a-password).

Once there is a second account, changing your login password no longer changes the drive's. Change that one in Settings, under _Login & Security_, with _Disk encryption password_.
