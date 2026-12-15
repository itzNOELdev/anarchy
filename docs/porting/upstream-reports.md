# Upstream reports

Problems found while porting that belong to Fedora, Mink or another upstream, with what to file. Anarchy carries no workaround for them; the VM session test stays red on the SELinux ones until the fix arrives.

## Fedora: systemd-hostnamed denials on every boot

Every Anarchy image, and an unmodified Fedora 45 bootc image (`quay.io/fedora/fedora-bootc:latest`, `selinux-policy-targeted-45.28-1.fc45`, `systemd-262.2-1.fc45`), logs two enforcing denials for `systemd-hostnamed` at boot:

```
avc: denied { read } for comm="systemd-hostnam" name="dbus" dev="tmpfs" scontext=system_u:system_r:systemd_hostnamed_t:s0 tcontext=system_u:object_r:system_dbusd_var_run_t:s0 tclass=dir permissive=0
avc: denied { unlink } for comm="systemd-hostnam" name="default-hostname" dev="tmpfs" scontext=system_u:system_r:systemd_hostnamed_t:s0 tcontext=system_u:object_r:init_var_run_t:s0 tclass=file permissive=0
```

The policy labels a `default-hostname` that `init_t` creates in `/run/systemd` as `hostname_etc_t` (`type_transition init_t init_var_run_t:file hostname_etc_t default-hostname`), so the `init_var_run_t` label means the file was created before the policy was loaded, in the initramfs. [fedora-selinux/selinux-policy#3527](https://github.com/fedora-selinux/selinux-policy/pull/3527) ("systemd v262: systemd-hostnamed fix", in 45.29 and later) relies on a systemd-side patch to label the file; `selinux-policy-targeted-45.32-1.fc45` from updates-testing still allows neither access (`sesearch -A -s systemd_hostnamed_t -t init_var_run_t -c file -p unlink` and `-t system_dbusd_var_run_t -c dir -p read` are both empty).

File at [fedora-selinux/selinux-policy](https://github.com/fedora-selinux/selinux-policy/issues) with the two records, the versions above and the reproducer: install `quay.io/fedora/fedora-bootc:latest` with bootc-image-builder, boot it, and run `ausearch -m AVC --start boot`.

## Fedora bootc: bootupd reads unlabeled install files

`bootupctl` reads `/boot/bootupd-state.json` (`unlabeled_t`) and `/sysroot/.bootc-aleph.json` (`default_t`), files the installer wrote without labels. `bootupd_t` is a permissive domain, so the denials are logged with `permissive=1` and nothing fails. File at [coreos/bootupd](https://github.com/coreos/bootupd/issues) (or bootc, which writes the aleph file) only if Fedora makes the domain enforcing.

## Mink: sudoers drop-in mode (fixed)

`system_files/mx/etc/sudoers.d/70-path-fix` shipped as 0644, so `visudo -c` failed on every image, though sudo still applied the rule. Fixed in ferret-linux/mink-os 859c750, which installs the drop-ins as 0440 and fails the build when `visudo -c` does. Anarchy's build still checks only its own drop-ins (`visudo -c -q -f`) and can check the whole configuration once its base includes that commit.
