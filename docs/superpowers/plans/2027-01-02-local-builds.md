# Reynard · Building the system locally

**Gemini implementation handoff · Phases 1–9 · 2 January 2027**

| Field | Value |
| --- | --- |
| Starting point | Anarchy `main` at `8d63c3824`. Check the actual HEAD before working. |
| Product decisions | [Building the system on your own computer](../specs/2027-01-01-local-builds-design.md) and [What each user may do](../specs/2027-01-01-user-permissions-design.md) |
| State | Planned. All checkboxes describe future work. Reading or editing this plan grants no permission to start. |
| First useful result | On Stable, add a Fedora package, reboot into the tested system with that package, keep it through an update and roll back safely. |
| Mandatory pauses | Prove local boot and rollback before Phase 3. Hand Part I to the owner after Phase 5. Obtain approval for Settings pictures before implementing the UI. |
| Release boundary | Work locally on `main`. No push, package pin, publication, host switch or host reboot as part of this assignment. |

## Start here

### Copy this into Gemini · Part I

> Implement Part I of `docs/superpowers/plans/2027-01-02-local-builds.md` in this checkout. Start by reading AGENTS.md, the entire plan and both linked designs. Follow the execution rules and evidence requirements in the plan. I authorize 0.1–0.5 and Phases 1–5 only, including C1–C4 wherever applicable. Start work now. A summary, proposed patch or test plan alone is incomplete.
>
> Work through every requirement in order. Implement every clause, wire it to the real caller, exercise it, inspect the results and record evidence against its ID. Keep going after each successful phase without asking me to continue. Resolve failures within scope. Never advance past a failed gate. Preserve my changes and stashes. Use disposable guests for system changes. Make atomic commits on main. Do not push, pin, publish, edit another repository, switch or reboot my host.
>
> Stop after 5.13 so I can try Part I. If genuinely blocked earlier, give me the exact failing command, observed error, attempted fixes, remaining IDs and smallest missing prerequisite. Never report partial work as complete.

### Copy this after trying Part I · Part II through pictures

> I have tried Part I and authorize Phases 6 and 7 and requirement 8.1 of `docs/superpowers/plans/2027-01-02-local-builds.md`. Read AGENTS.md, the whole plan, both designs and the previous evidence. Follow the same execution rules, verification requirements and release boundaries. Address my feedback and verify the dependencies, then implement the authorized scope without stopping between successful phases. Show me the actual Settings pictures with the states labeled. Stop before 8.2. My approval must identify the pictures I accepted.

If the shared runner needs a change in a separate checkout, identify that checkout and required change during 0.5. Obtain explicit scope for that repository before editing it. Reading a sibling repository does not authorize changing it.

### Copy this after approving the pictures · Finish

> I approve [identify the accepted pictures and any corrections]. Resume `docs/superpowers/plans/2027-01-02-local-builds.md` at 8.2. Read AGENTS.md, the entire plan, both designs and prior evidence. Implement the approved UI, verify it in isolation and complete all of Phase 9 under the same execution rules and release boundaries. Reconcile every requirement and matrix row against the final code. Report any gap explicitly. Leave release actions to me.

### Execution rules for every Gemini session

The owner's latest explicit scope controls. Merely reading these prompts never grants implementation, picture approval or publication authority. The linked design controls product behavior. **Plan default** fills an unspecified detail. Record deviations and their reasons. Never silently shrink the scope, rewrite a requirement to fit the code or mark a later owner's decision as already made.

1. **Establish the baseline.** Read the actual files, callers, test harnesses and current diff before changing them. Find the first incomplete ID in scope. If a feature already exists, demonstrate it against the same acceptance criteria. Preserve working behavior. Do not recreate a feature just to produce a commit.
2. **Break up each box.** In a private progress file outside the repository, copy the in-scope IDs and split every multi-part requirement into separately verifiable outcomes. Include applicable table rows, negative cases, shared contracts and exit tests. A box with one unverified clause stays open. Do this as you enter each phase and proceed directly to the work.
3. **Complete the real path.** Trace the public command or UI action through authorization, backend, persistent state and observable result. Exercise the installed entry point in the guest. A helper called directly cannot prove routing. A manually edited guest cannot prove that the built image ships the change. No placeholder success, TODO implementation, hardcoded fixture result or undocumented manual repair.
4. **Test what could break.** For each logic fix identify the regression, show why the base fails and test the fixed behavior. Use fixtures for isolated logic. Where the plan calls for DNF, a signature check, a reboot, rollback or a running UI, supply that actual evidence. Do not substitute a mock, dry run, syntax check or source search. Do not weaken tests, disable SELinux, loosen permissions or remove a negative case to get green output.
5. **Read the whole result.** Capture the real exit code and full log. Inspect skips, warnings and assertions for the expected scenario. The VM update case can exit zero after printing `skip`. For an expected refusal, prove the intended guard caused it and compare state before and after. A missing executable, network outage or unrelated authentication error proves nothing about that guard.
6. **Review before moving on.** Compare the diff with the original requirement line by line. Check the changed paths, staged diff and whitespace. Commit only coherent, verified changes. Link each result to its commit or tested tree. If a later edit changes a proven behavior, reopen the affected results and run the relevant checks on that change. Reuse still-valid evidence in accordance with AGENTS.md.
7. **Continue or stop precisely.** A phase passes only when every due outcome has evidence. Fix failures, investigate missing prerequisites and use supported alternatives within scope. Complete independent work in the current phase where the gate permits it. Long builds, low confidence and session boundaries are reasons to record progress. They do not excuse skipping checks. Never start a dependent phase while its prerequisite is open.
8. **Resume honestly.** At each commit and before a handoff, save the current HEAD, dirty paths, guest identity, log directory, completed outcomes and first remaining action. On resume check these against the actual checkout. If evidence is missing, report the gap. Never infer completion from a prior assistant's summary or a checked box alone.

### Evidence format

Use one persistent private directory per assignment outside the checkout. Keep raw logs and screenshots there, with a short index named `progress.md`. Give the owner its absolute path. Keep credentials and personal data out of it. Do not edit this tracked plan to simulate progress.

| ID and outcome | State | Tested revision and environment | Exact action and expected result | Observed result and evidence |
| --- | --- | --- | --- | --- |
| 1.4 unsigned fixture | OPEN | — | Actual pull refuses unsigned content before deployment | — |
| 1.4 wrong key | OPEN | — | Same repository under unrelated verification key is refused | — |
| 2.3 boot B | OPEN | — | Boot ID changes, B marker present, A retained | — |

Use **OPEN**, **PASS**, **FAIL**, **BLOCKED** or **SKIPPED**. Only PASS closes an outcome. For PASS include the command or UI steps, actual values, exit status where applicable, log path and relevant lines or screenshot. A single artifact can support multiple outcomes when the index identifies each observation. For BLOCKED include the exact dependency and recovery attempt. Never invent values or claim a command ran when you only wrote it down.

### What must be true before advancing

| Gate | Minimum evidence in addition to the numbered requirements |
| --- | --- |
| Entry → 1 | All 0.x checks, actual publication and permissions evidence. Missing releases block implementation. |
| 1 → 2 | Published success and two distinct signature refusals through effective guest policy. |
| 2 → 3 | A → B → A with changed boot IDs, deployment identities, settings comparison and both unrelated stores preserved. |
| 3 → 4 | Login and reboot results for both overrides, unlink and account isolation. |
| 4 → 5 | List transitions, transaction protection and persistence proven. The only deferred parts of 4.8 are the affirmative build path and enabling LockLayering. Carry them into 5.12 explicitly. |
| 5 → owner | Deferred 4.8 checks, every Part I route, applicable C1–C4 checks and Part I walkthrough. Stop here. |
| 6 → 7 | Both channel round trips, selection evidence and shared runner exercised by both consumers. |
| 7 → 8.1 | RPM comparison, recipe preservation, rejected foreign base and update recovery. |
| 8.1 → 8.2 | Picture references and the owner's explicit approval in the conversation. |
| 8.3 → 9 | Running UI evidence and a real backend action with the resulting status. |
| Final | All nine phases, shared contracts, permission table, twelve named matrix cases and manual verified. Any remaining gap means partial delivery. |

### Roadmap

| Part | Phase | Result to demonstrate |
| --- | --- | --- |
| I | [1 · Signature policy](#phase-1) | The actual pull accepts the published image and rejects both invalid cases. |
| I | [2 · Storage proof](#phase-2) | A VM builds, boots and rolls back, including its settings. |
| I | [3 · Desktop checkout](#phase-3) | Two administrators can independently try or link a checkout. |
| I | [4 · Package list](#phase-4) | Safe package changes survive cancellation and reject unsafe transactions. |
| I | [5 · Stable](#phase-5) | Build, update, change edition and recover on Stable. Stop for the owner. |
| II | [6 · Latest and Dev](#phase-6) | Rebuild only changed apps and boot the correct full image. |
| II | [7 · Custom image](#phase-7) | Convert the list once, update the custom image and switch back. |
| II | [8 · Settings](#phase-8) | Approve pictures, then verify General → Updates. |
| II | [9 · Acceptance and manual](#phase-9) | Produce a reproducible test record and a user walkthrough. |

## Before the first change

- [ ] **0.1 · Establish scope.** Confirm explicit implementation authorization. Run `git status --short --branch`, `git log -1 --oneline`, `git stash list` and `git remote -v`. Keep unrelated changes intact. No reset, stash pop, history rewrite or automatic branch change. All paths below start at the repository root.
- [ ] **0.2 · Check prerequisites.** Confirm the permissions implementation works in the target image, including `reynard-user`, `reynard/default/helpers/as-root.sh` and `reynard/default/polkit/49-reynard.rules`. Verify the first release at `ghcr.io/reynard-linux/reynard-{sx,gx,dx}[-nvidia]:latest` exists. Expand the six names explicitly in the check. Record release revision, digests and availability of signatures. If publication is missing, report that dependency. Never publish to unblock yourself.
- [ ] **0.3 · Read the relevant guides.** Use [command metadata](../../../reynard/agents/skills/command-metadata.md), [testing](../../../reynard/docs/testing.md) and the privilege escalation section of `reynard/default/agents/skills/reynard/SKILL.md`. Before visual work read [visual verification](../../../reynard/agents/skills/visual-verification.md). Read the shell, motion and acceptance guides when touching those areas.
- [ ] **0.4 · Prepare evidence.** Create the private evidence directory with `umask 077` and `mktemp -d "$HOME/reynard-local-builds.XXXXXXXX"` outside the checkout. Record the checkout, test image ID, guest version, SELinux mode, free space and tool versions. Give each run its own log. Keep credentials, private keys, user checkout contents and personal data out of reports.
- [ ] **0.5 · Trace actual callers.** Follow `reynard-update` through image, availability, edition, lock, stay-awake and restart helpers. Inspect `den/src/system.cpp`, `den/src/qml/GeneralUpdate.qml`, the image build workflow, `images/Containerfile`, `packaging/published` and `reynard/test/bootc-vm.d/update-test.sh`. Reconcile drift before applying these steps. Record which commands and tests already exist.

## Contracts shared by the phases

### What the user gets

| User action | Stable, default | Latest, built here | Dev |
| --- | --- | --- | --- |
| `reynard image build` | Newest verified release for edition and GPU | Newest main on the release's Fedora base | Current local working tree on the release's Fedora base |
| `reynard update` | Native upgrade when plain, rebuild when customized | Build when effective inputs change | Skip image work, continue other update steps |
| Package changes | Final layer on verified release | Final layer on completed local image | Final layer on completed local image |
| Desktop checkout override | Independent per user | Independent per user | Independent per user |

**Plan default · CLI.** Keep the design's commands exactly. Add `reynard image channel` to display current and pending choices, and `reynard image channel stable|latest|dev [checkout]` in Phase 6. Require the path only for Dev. Show target, changes, trust warning and reboot requirement before asking for confirmation. A confirmed switch builds and stages the target in one operation. A declined or failed switch leaves the prior choice active. Keep `reynard update image switch <sx|gx|dx>` for editions. Validate routing against `reynard/bin/reynard`.

### State and ownership

**Plan default · v1.** Use a single reader and writer for each format. The samples specify data, never shell input.

| Path | Contract |
| --- | --- |
| `/etc/reynard/channel` | JSON `{"version":1,"channel":"stable"}`. Latest uses `"latest"`. Dev uses `{"version":1,"channel":"dev","checkout":"/absolute/repo"}`. Missing file means Stable. |
| `/etc/reynard/image/packages.json` | `{"version":1,"add":[],"remove":[]}`. Sorted, unique, disjoint RPM names. Missing file means empty. |
| `/etc/reynard/image/Containerfile` | Active recipe. Reserve `Containerfile.off` for a saved inactive recipe. Refuse ambiguous pairs without overwriting either. |
| `/etc/reynard/source` | Latest's shallow copy. Replace only with a completed, validated snapshot. Never use this as Dev's working tree. |
| `/run/reynard/dev/<uid>`, `/etc/reynard/dev/<uid>` | One canonical desktop directory per file, temporary first. Missing both selects the installed tree. |
| `/usr/share/reynard/image/build.json` | Immutable local result metadata. Include schema, channel, edition, NVIDIA flag, upstream repository and release digest, Fedora digest, source revision and content fingerprint, customization mode and fingerprint. Exclude private paths and secrets. |

- [ ] **C1 · Validate at the privileged boundary.** Use installed, root-owned code with fixed executable paths and a clean environment. Resolve the original caller from trusted credentials. Validate action, argument count and data again there. Never run arbitrary user-selected scripts as a delegated update. Expose no general Podman, DNF, shell or bootc privilege through polkit.
- [ ] **C2 · Protect writes.** Keep control directories and files root-owned. Reject unexpected links, writable parents, malformed data, unsupported versions and duplicate or conflicting entries. Write validated temporary files in the destination directory, preserve required labels and modes, flush and rename atomically. Re-read under lock before committing. On corruption identify the file and recovery action, preserve its bytes and stop.
- [ ] **C3 · Separate requested, staged and running state.** List edits persist immediately after approval even if a subsequent build fails. The running system comes from the booted deployment. Show pending differences separately. Never report a staged image as booted. Preserve unrelated pending deployments and ask before replacing an existing Reynard stage. Verify rollback behavior in Phase 2 before choosing how to publish deployment settings.
- [ ] **C4 · Keep the CLI consistent.** Add `image` to `GROUP_DESCRIPTIONS` when the first public command lands. Keep internal helpers hidden. Supply metadata, examples, translated prompts, useful diagnostics on stderr and stable structured output for Settings. Use the repository's existing exit convention for availability checks. Distinguish cancellation, failure, unchanged and staged results in the backend.

### Permission tests at every entry point

| Operation | Administrator | Standard account |
| --- | --- | --- |
| Search, list, read public status | No elevation | No elevation |
| Update approved inputs | Existing update flow | Existing `update` policy |
| Stable ↔ Latest or edition switch | Authenticate | Existing `edition` policy |
| Edit list, create, edit or disable custom recipe | Authenticate | Administrator authenticates the exact change |
| Select or build Dev, try, link, unlink | Authenticate | Refuse |
| Explicit build outside update | Authenticate | Plan default requires administrator approval for Stable or Latest |

Exercise allow, ask and deny with separate users, including direct helper calls. Honor the current update flow when it directs a standard user to ask an administrator. A standard user cannot supply replacement inputs under update permission. Never open a root editor for a standard user. Show an administrator the exact proposed recipe before approving it. A transition out of Dev needs an administrator under the plan default.

## Part I · Packages on the tested system

<a id="phase-1"></a>
## Phase 1 · Verify the image that will be used

- [ ] **1.1 · Recover the draft safely.** At planning time the unfinished stash was `dedb54c93deb511186f4a26cedd1a55d1821dca1`. Inspect with `git stash show -p -u <verified-stash-ref>`. Match its description and content first. Reconcile the five files individually. If absent, implement from the design. Leave the stash intact.
- [ ] **1.2 · Install trust material.** Include `cosign.pub` through `.containerignore` and the image context. Install it under `/usr/share/pki/containers/reynard.pub`. Extend the vendor policy in `images/build_files/system-files.sh`. Scope signature enforcement to the Reynard registry namespace with repository identity matching. Ship the corresponding registries.d attachment configuration. Preserve Fedora defaults and unrelated transports.
- [ ] **1.3 · Prove enforcement.** Check effective configuration in fresh and upgraded guests, including precedence of local policy files. Exercise the real pull, native upgrade and switch paths. If any bypass policy, correct the path before proceeding. Resolve a moving tag to a digest and ensure the verified object is the object consumed. Never retry with verification disabled.
- [ ] **1.4 · Exit.** Extend `images/test/image.d/editions-test.sh` where appropriate. Show a successful published pull, rejection of an unsigned fixture and rejection with an unrelated key using isolated guest policy or registry fixtures. Keep the same policy scope and distinguish a signature refusal from network or missing-manifest errors. Verify unrelated pulls still work. Record digests, errors and absence of a new deployment on failure. Commit signature enforcement separately.

<a id="phase-2"></a>
## Phase 2 · Prove local boot, storage and rollback

**Hard gate.** Use a booted disposable VM. A container lint or a successful switch command alone cannot close this phase.

- [ ] **2.1 · Establish A.** Use `reynard/test/bootc-vm` and the SSH, reboot and wait pattern in `bootc-vm.d/update-test.sh`. Add a focused guest case for the local round trip if needed. Record A's boot ID, deployment checksum and serial, origin, kernel, settings and rollback entry. Seed an unrelated Podman image in both ordinary root and user stores.
- [ ] **2.2 · Build B inside the guest.** Use isolated rootful Podman graph and run roots reserved for Reynard. Derive B from verified A, add a unique marker under `/usr`, lint and tag it under `localhost/reynard-build/`. Record the exact store configuration, image ID and commands. Keep ordinary stores untouched.
- [ ] **2.3 · Switch.** In the guest only, run `bootc switch --transport containers-storage <B-ref>` with the chosen storage configuration. Verify staged B and still-running A. Reboot, wait for a different boot ID, verify B's marker, desktop session, kernel and previous entry. If bootc cannot consume the private store, capture the error and repeat using ordinary root storage with dedicated names. Adopt only a proven choice.
- [ ] **2.4 · Test the settings claim.** Make distinct A and B versions of the package list, channel and a small source marker. Test changes made before staging and after staging. Roll back, reboot and compare the actual bytes with A. Editing live `/etc` may also change the deployment one returns to. If so, keep approved drafts separate from the last applied snapshot and restore the matching settings by deployment identity. Prove that recovery preserves unrelated user edits and survives interrupted staging.
- [ ] **2.5 · Exit.** Boot A again, verify the marker is gone, both unrelated images survive and the prior settings are usable. Repeat a build with cache reuse and scoped cleanup. Record the selected storage path, bootc invocation, SELinux labels, settings strategy and recovery sequence in repository developer docs. Commit the reproducible proof. Stop if neither store or rollback strategy works.

<a id="phase-3"></a>
## Phase 3 · Run the desktop from a checkout

- [ ] **3.1 · Inventory the old link.** Search for `/etc/reynard.conf`, `reynard-dev-path`, `REYNARD_PATH` and `--no-reboot`. Include `reynard-dev-{link,status,unlink}`, `default/shell/common/env-bootstrap`, `reynard-shell`, `reynard-agent-account-dispatch`, tests and developer docs. Keep existing callers working through the migration.
- [ ] **3.2 · Validate paths.** Accept a repository root containing `reynard/` or the existing desktop directory for try/link. Canonicalize once, reject control characters and unsafe redirects, verify expected files. Require administrator ownership of the checkout and trusted ancestors up to root, with no write access by other accounts including ACLs. Check nested inputs and revalidate before use. Explicitly test paths containing spaces.
- [ ] **3.3 · Share one resolver.** Authenticate the calling administrator, write only their UID's pointer and apply it at next login. Resolve try → link → installed. For an unsafe or missing target fall back safely and explain in status. Show active session path, both saved choices and next login result. Unlink removes both for this UID and is safe twice. Refresh account-specific agent links consistently.
- [ ] **3.4 · Retire global state.** Read legacy data without sourcing it. Offer the owning administrator an explicit per-account migration. Preserve a backup and explain ambiguous ownership. Test sudo command resolution under the actual policy. Remove the generated global sudoers rule only after proving equivalent administrator behavior or implementing a scoped alternative. Never grant another user or a service the checkout's PATH.
- [ ] **3.5 · Exit.** Extend `dev-link-test.sh`, `dev-env-path-test.sh` and affected account-dispatch tests. In the guest link A, try B, log out and in, reboot to A, unlink and log in to installed files. Check a second administrator, standard account, greeter and system service throughout. Confirm no checkout mutation. Add the persistent-link reminder to the update result. Commit.

<a id="phase-4"></a>
## Phase 4 · Manage a safe package list

- [ ] **4.1 · Define the base inventory.** Capture the finished base's RPM names, versions, architectures, kernel and required modules before customization. Use that inventory even when the running image already has additions or removals. Keep one source for the removal policy and generate DNF protection from it.
- [ ] **4.2 · Implement search and list.** `reynard image search <words...>` uses DNF against the installed Fedora repositories. Show name, summary and availability. Distinguish no match from unavailable metadata. Point users to `reynard software`, Flathub or custom recipes for other sources. `reynard image list` separates additions and removals, marks pending edits and explains inactive lists in custom mode. Neither command needs root.
- [ ] **4.3 · Implement batch edits.** Accept exact package names only. Reject options, paths, URLs, globs, groups, kernel replacements and malformed input. Resolve names against the target architecture and base. Deduplicate before computing a single proposed diff. Show any omission explicitly and require approval of the final diff. Authenticate once for that diff. On concurrent modification recompute and ask again.
- [ ] **4.4 · Apply this transition table.** Use original base membership, independent of the currently booted layer. A repeat operation is a no-op. Never place one name in both arrays.

| Starting state | `add P` | `remove P` |
| --- | --- | --- |
| In base, unchanged | Already included | Add to remove if permitted |
| In base, marked removed | Clear removal | Already removed |
| Outside base, unchanged | Resolve and add | Explain that it is absent or dependency-only |
| User addition | Already added | Clear addition even if the package vanished upstream |

- [ ] **4.5 · Enforce the exact exceptions.** Start with `helium-drm`, `ghostty`, `kitty`, `imv`, `mpv`, `papers`, `kde-partitionmanager`, `stash`, `albino` and extra input methods. Verify RPM ownership from the built image. For extra input methods start with `fcitx5-chewing`, `fcitx5-chinese-addons`, `fcitx5-hangul`, `fcitx5-mozc` and `fcitx5-table-extra`. Keep the framework and GTK/Qt integrations protected. Foot stays protected under the current list. Independently require at least one of Ghostty, Kitty or Foot in the final system.
- [ ] **4.6 · Check the whole DNF transaction.** Resolve additions and removals together against the target base with version locks intact. Reject implicit loss of any unrequested base package, replacement of locked versions or a changed kernel. For a refused removal show the requested package and affected dependents, including the Hyprland case. Repeat on the actual build target and compare the final inventory. Never silently accept a different transaction on update.
- [ ] **4.7 · Handle missing packages.** At edit and update time offer to omit a missing addition or explain custom mode. Omitting a saved item is itself an authenticated list edit. Unattended runs leave the list and deployment alone, return an actionable failure and use `reynard-notification-send` in the user session. Network failures never count as missing names.
- [ ] **4.8 · Save and offer the build.** Persist an approved change before asking “Build now?” Declining keeps the draft. Connect the affirmative path when Phase 5 lands. Until then keep unfinished entry points internal. Enable `LockLayering=true` with guidance toward `reynard image` only once the replacement works. Verify the real rpm-ostree behavior and put guidance in command help and the manual if its own message is fixed.
- [ ] **4.9 · Exit.** Test each transition, mixed edits, duplicate input, missing item, damaged JSON, unauthorized edit, concurrent edits, protected transitive removal, kernel and terminal guards. Prove refusals preserve the prior file byte for byte. Exercise real DNF in a guest. Commit list handling and protection with their tests.

<a id="phase-5"></a>
## Phase 5 · Build and update Stable

### One transaction for every route

- [ ] **5.1 · Serialize writers.** Retain `reynard-update-lock` for the existing wrapper. Its runtime directory is per user. Add one root-owned machine lock covering every image mutation, including native upgrades, edition switches, builds and approved edits. Acquire in a fixed order and let the owning process pass control without reacquiring. Give a competing caller a clear busy result. Verify two different users cannot stage concurrently.
- [ ] **5.2 · Prepare and inhibit sleep.** Reuse `reynard-update-stay-awake` and verify the actual inhibitor covers standalone builds and nested updates. Acquire before lengthy work. If unavailable, fail a local build clearly. Preserve the existing behavior for unrelated update tasks. Release exactly once on success, cancellation, signal or error, before offering restart.
- [ ] **5.3 · Preflight.** Validate permissions, desired inputs, target edition and GPU, existing staged deployment, mounts, free bytes and inodes. Budget download, unpack, cache misses, temporary outputs, deployment and safety margin per filesystem. Derive thresholds from measured guest peaks and record the formula. The design's roughly 12 GB unpacked SX estimate alone cannot set the threshold. Show required versus available space before expensive work.
- [ ] **5.4 · Select the base.** Derive the six references through one resolver shared with `reynard-update-image-switch`. Resolve the newest release once and consume the Phase 1 verified digest from Phase 2 storage. Invalidate cached work on changed base, edition, graphics variant, requested changes or builder version. Never use a previous customized image as the next base.
- [ ] **5.5 · Generate the last layer.** Use one deterministic renderer for list mode and Phase 7 conversion. Materialize only validated names, one per line, grouped into the same ordered DNF operations. Keep base locks and protection active. Use a minimal temporary context. Do not include home files, credentials or unrelated project files. Keep reusable Podman layers and omit release rechunking and heavy compression.
- [ ] **5.6 · Share finishing code.** Extract the repeatable portions of `images/build_files/finish.sh` and `initramfs.sh` and ship their required inputs with the image. Account for `/ctx/common.sh`, `date.sh`, kernel and edition variables. Prepare writable image-local `/opt` before DNF and relocate new contents under `/usr` afterward. Preserve previous links and regenerate tmpfiles for required `/var` directories. Check new payloads survive reboot. Refuse unsupported persistent payloads with paths rather than losing files.
- [ ] **5.7 · Validate before staging.** Compare boot inputs including modules, firmware, dracut configuration, hooks and splash with the base. Rebuild boot files when changed or uncertain using the shared steps. Check kernel identity, signed module coverage, boot artifacts, protected RPMs, locked versions, terminal, metadata and final `bootc container lint`. Reject incomplete results before invoking switch.
- [ ] **5.8 · Stage once.** Use the proven transport and immutable candidate identity. Verify bootc's staged result, commit matching settings using Phase 2's strategy, set the existing reboot-required state and offer restart once. Declining restart keeps the stage. Preserve the rollback entry. Avoid a second reboot prompt from the outer updater.
- [ ] **5.9 · Recover deterministically.** Journal completed steps with their input and output identities. On re-entry reconcile bootc state first, especially after a crash between switch and journal write. Reuse only validated complete outputs with identical inputs. Discard partial work and resume from the last safe step. Preserve previous successful artifacts through failure. Retain the last successful build and useful layers, protect staged and rollback requirements, delete only positively identified Reynard artifacts. No global prune.

### Route existing commands through it

| Situation | Expected action |
| --- | --- |
| Plain Stable booted from the correct release stream | Keep verified native `bootc upgrade` for updates. |
| Stable with active list or custom recipe | Resolve newest verified base and rebuild when the base or approved inputs changed. |
| Last customization cleared, local origin remains | Switch back to the correct verified registry stream, even if its base digest matches. |
| Already staged with identical inputs | Report pending restart, no duplicate switch. |
| Change edition | Confirm, retain GPU selection and changes, validate on target, preserve old edition on failure. |
| Registry or metadata check fails | Show unknown or failed and keep the prior availability indicator. Never claim current. |

- [ ] **5.10 · Fix readers.** Share booted identity between `reynard-update-image-current`, `reynard-update-available` and Settings. Read local metadata first for local images. Preserve the existing checksum-plus-serial origin path for old published deployments. Never query a local tag on GHCR. Preserve rootless checks and availability exit codes 0 available, 1 none, 2 failed. Malformed local metadata needs a recovery diagnostic.
- [ ] **5.11 · Preserve the rest of update.** Keep Flatpak, Homebrew, mise, containers, hooks and restart handling working when image work fails or is skipped. Respect permission checks, avoid clearing a failed image update and remind a linked user which checkout will still supply their desktop. Ensure update checks never fetch into an administrator's checkout.
- [ ] **5.12 · Exit.** Close 4.8 by testing “Build now?” both ways through the public commands and verifying direct rpm-ostree layering is blocked with a discoverable alternative. Run the focused update tests below. In a guest add a Fedora package absent from A, remove an allowed app, decline build, build explicitly, reboot and verify both. Update onto B with both choices, switch edition, roll back, clear changes and return to registry updates. Exercise failed resolution, cancellation, low space, interruption and two callers. Verify no unwanted stage, lingering inhibitor, unrelated deletion or settings loss.

### Stop for the owner

- [ ] **5.13 · Deliver Part I.** Provide the exact VM image ID, launch instructions, actual tested package names, commands, expected results, rollback instructions, measured space and logs. Include the signature evidence and storage decision. List incomplete checks prominently. Wait for the owner to try it and explicitly authorize Part II. No work on Phase 6 while waiting.

## Part II · Build the whole system

<a id="phase-6"></a>
## Phase 6 · Changed apps, Latest and Dev

- [ ] **6.1 · Share the recipe runner.** Inspect `reynard-linux/packages` at `.github/scripts/run-recipe.sh`, its sourced helpers, tests and workflow. A sibling `../packages` existed at planning time. Verify its identity. Move the shared implementation under `packaging/` here. Preserve describe/build, external recipes, `RELEASE_N`, source variables, output contracts and one clean container per recipe. Keep the packages-side caller thin and pinned to an available runner revision. Coordinate the external change separately within authorized scope. If unavailable, document the exact outstanding integration and leave the box open.
- [ ] **6.2 · Snapshot inputs.** Latest fetches one main commit over HTTPS from the project repository into a private temporary directory. Show that CI may have failed or still be running and commits lack signature verification before accepting Latest. Dev accepts only a trusted administrator's full repository. Include staged, unstaged, deleted and new non-ignored files, executable bits and symlinks. Do not pull, checkout, clean, write an index in or otherwise modify Dev. Reject escaping paths and untrusted writable content. Build from a consistent private snapshot and detect changes during capture.
- [ ] **6.3 · Decide what to build.** Read `packaging/pins`, recipe `# reynard:folders=` dependencies and the published manifest's `reynard:<folder>=<tree>` entries as in `packaging/published`. Compare snapshot tree identities for every required folder with the published inputs. A pin alone cannot describe dirty Dev files. Include recipe changes. Reuse an available exact match, build a changed or unpublished required app, fail on corrupt or unreachable metadata. Never run `packaging/pin` to fix a mismatch.
- [ ] **6.4 · Prove selection.** Test a matching tree at a different commit, one dirty app, a changed shared folder affecting every dependent, unrelated docs, an added file, deletion, missing published app and broken manifest. Compare actual selected RPMs and versions with the decision log. A cache hit must include recipe, source inputs, target architecture, dependency inputs and build base.
- [ ] **6.5 · Build the system.** Read `org.opencontainers.image.base.name` and `.base.digest` from the verified matching release. Resolve Fedora by that digest. Pass `BASE_IMAGE`, `BASE_DIGEST`, `IMAGE_NAME` and `SOURCE_SHA` to `images/Containerfile`. Supply locally built RPMs to the package install steps through a build-only source, selecting their exact outputs over published versions. Keep the ordinary CI path working. Verify installed RPMs and matching signed kmods before applying Phase 5's final layer.
- [ ] **6.6 · Wire channels.** Implement the channel CLI above. Compare Latest's source commit, release base, app manifest inputs and customization fingerprint on update. Skip identical work. Never fetch, build or advance Dev during update checks or updates. Require explicit `image build` for Dev changes. For a Dev edition change show the requested target and require the explicit build before staging. Keep desktop try/link independent.
- [ ] **6.7 · Exit.** In a VM run Stable → Latest → Stable and Stable → Dev → Stable. Include an unchanged update, a changed app, a dirty checkout, a failed recipe, missing module and an unauthorized path. Compare checkout contents and Git state before and after. Confirm newest successful Latest source, booted edition and rollback settings match. Commit runner, selection and channel integration as independently working changes.

<a id="phase-7"></a>
## Phase 7 · An administrator's Containerfile

- [ ] **7.1 · Save the real build repos.** In `finish.sh` move the build-only repo files and priority overrides currently deleted into `/usr/share/reynard/image/repos/{yum.repos.d,dnf/repos.override.d}/`. Preserve relative paths and bytes. Exclude secrets and temporary local RPM sources. Keep normal Fedora repos active. Verify list mode sees no extra repositories.
- [ ] **7.2 · Convert once.** Use the [design's starter](../specs/2027-01-01-local-builds-design.md#an-own-containerfile) with `ARG REYNARD_IMAGE`, `FROM ${REYNARD_IMAGE}`, the commented repository copy and final lint. Render the current list with Phase 5's renderer. With an empty list comment out the example install. Show carried names and explain the frozen list before confirmation. Create exclusively. Never regenerate an existing file.
- [ ] **7.3 · Edit safely.** Reopening uses the existing recipe. Use an unprivileged editor and authenticate the reviewed candidate before atomic replacement. Detect concurrent edits. In custom mode add/remove refuse with the edit path. `custom --off` saves the file and immediately restores the frozen list as desired input. Re-enabling restores the identical saved file. Never parse recipe instructions back into JSON.
- [ ] **7.4 · Build on the finished target.** Pass the verified Stable or completed Latest/Dev image as the build argument. Require the final stage to derive from that exact image. Prove lineage using the build result and base layers, including a negative multi-stage fixture. Do not trust a copied label. Allow explicit DNF protection overrides inside the recipe while enforcing final desktop and boot requirements. Remove copied build repositories and overrides in a builder-controlled final step. Run all Phase 5 checks even if the recipe omitted lint.
- [ ] **7.5 · Exit.** Compare sorted RPM inventories before and after conversion with additions and removals together. Test empty conversion, repeated open, disable, re-enable, opt-in repository access, update, edition and channel changes. Refuse a foreign base, missing desktop, wrong kernel, broken boot files and a recipe broken by a newer base. Preserve current deployment, recipe and list on failure.

<a id="phase-8"></a>
## Phase 8 · Settings → General → Updates

- [ ] **8.1 · Prepare pictures first.** Inspect `den/src/qml/GeneralUpdate.qml`, `den/src/system.cpp` and the existing permission and edition controls. Present light and dark previews at narrow and normal widths. Include plain Stable, a pending package change, Latest warning, Dev path, custom mode, denied access, build failure and restart pending. Show how the current and next boot differ. Stop for explicit picture approval before implementing UI changes.
- [ ] **8.2 · Connect the approved design.** Read the same structured status as the CLI. Show channel, edition, added and removed packages, active recipe and relevant next action. Reuse the terminal workflow for interactive operations, permission decisions and logs. Refresh on command completion and relevant changes. No polling, duplicated package policy or privileged QML commands.
- [ ] **8.3 · Exit.** Build Den using its current project instructions. Exercise keyboard navigation, long names, scaling, translations and separate account roles. Run UI checks through `reynard/test/headless` or a disposable VM. Compare screenshots with approved pictures. Verify a real action and its resulting status. Record the Den commit and any pending packaging work. Do not pin.

<a id="phase-9"></a>
## Phase 9 · Acceptance and manual

Run the following matrix on disposable installations. Cross-reference earlier logs when they cover the final code. Record guest identity, steps, expected and actual result, log path and commit for each row.

| Done | Scenario | Required evidence |
| --- | --- | --- |
| [ ] M01 | Trust and transport | Published success, unsigned and wrong-key refusals, local round trip, unrelated stores intact |
| [ ] M02 | Stable A → B → rollback | Package additions, removals, retained user data, settings and boot IDs at each point |
| [ ] M03 | Latest and Dev round trips | Each from Stable and back, one changed app, warm no-op, dirty Dev unchanged |
| [ ] M04 | Editions and graphics | Resolve all six targets, exercise edition switch with customizations, verify kernel/module match and NVIDIA guard |
| [ ] M05 | List ↔ custom mode | Same RPMs at conversion, frozen list restored, saved file identical, no leaked repo |
| [ ] M06 | Recovery | Interrupt download, RPM build, final layer and staging separately. Power-cycle a disposable guest, reconcile and resume safely |
| [ ] M07 | Resource limits | Low space before build and exhausted guest build volume during work, no false success, retry after freeing space |
| [ ] M08 | Concurrency and sleep | Two users compete, only one writer, inhibitor active during work and released after every exit |
| [ ] M09 | Permissions | Administrator, second administrator and standard user. Test denied and delegated operations through CLI, Settings and helper |
| [ ] M10 | Desktop overrides | Try disappears on reboot, link survives reboot and update, unlink clears both, no cross-account effects |
| [ ] M11 | SELinux | At least one full build, switch, reboot and rollback with enforcing mode confirmed and relevant denials reviewed |
| [ ] M12 | Performance | Record hardware, free-space peak, download size, cold and warm elapsed times on representative hardware before quoting times |

- [ ] **9.1 · Write the manual after testing.** Add a chapter under `reynard/manual/` and link it in `README.md`. Walk through the tested package example, deferred build, reboot, rollback, update, edition change, channel warnings, custom conversion and recovery. Explain authentication, desktop links versus Dev, missing packages, why rpm-ostree layering is disabled and where to edit. Omit unmeasured timings.
- [ ] **9.2 · Update developer references.** Reconcile `reynard/docs/file-layout.md`, `reynard/docs/testing.md`, old dev-link guidance and recipe runner instructions. Document actual state formats, migration, storage choice, cache invalidation and recovery. Verify links, commands and help against the built image.
- [ ] **9.3 · Close the assignment.** Reconcile every checkbox with evidence. Separate blocked hardware or external integration from passes. Review the diff for unrelated changes and credentials. Report local commits and remaining release work. Leave publication to the owner.

## Verification desk

Use the smallest relevant test set for each change. Run tests from `reynard/` unless specified. Save complete output before inspecting it. Run each test once per relevant change. Read the repository's baseline-failure procedure before attributing a failure to existing code.

| Area | Existing entry points |
| --- | --- |
| Commands, permission routing | `./test/cli`, `user-test.sh`, `polkit-rules-test.sh`, `polkit-test.sh` |
| Checkout resolution | `dev-link-test.sh`, `dev-env-path-test.sh`, `agent-account-test.sh` |
| Update routing | `update-available-test.sh`, `image-switch-test.sh`, `update-sequence-test.sh`, `system-update-service-test.sh` |
| Coordination and cleanup | `update-lock-test.sh`, `update-hangup-test.sh`, `update-hook-security-test.sh`, `update-stay-awake-security-test.sh` |
| Images and packages, from repo root | `images/test/image <local-image>`, `packaging/test`, `packaging/check`. Inspect prerequisites before running. |
| Booted system | `./test/bootc-vm <image> <out-dir> session` and the relevant guest case. The existing `update` case skips without its B image and host/guest registry variables. |

Example for a focused test on Reynard, from `reynard/`. Substitute the relevant test filename. Keep the log even on failure.

```bash
logs=$(mktemp -d "${evidence:?Set evidence to the private assignment directory}/run.XXXXXXXX")
result=0
bash test/shell.d/update-available-test.sh >"$logs/update-available.log" 2>&1 || result=$?
printf 'Exit %s, log %s\n' "$result" "$logs/update-available.log"
cat "$logs/update-available.log"
```

On another system use `./test/in-image bash test/shell.d/<file>` for non-graphical tests. Use a VM for deployment and graphical acceptance. Never enable the live compositor override on the host. Extend existing tests for regressions they can catch, use real behavior and avoid source-string assertions. Run `i18n-test.sh` for catalog changes. For shared changes run the required aggregate suite once at the end. A skipped compositor or VM test stays open.

### Completion report to copy

```text
Scope and verdict (complete, partial or blocked)
Progress index path and first remaining ID
Due outcomes by state, with every non-PASS ID and reason
Starting and ending commits
What the user can do now
Exact VM walkthrough and expected results
Tests passed, failed, skipped and log locations
Before/after deployment identities and rollback result
Storage decision, space use and measured timings
Plan defaults applied, deviations and reasons
Open issues, external dependencies and next authorized step
Local commits and confirmation of no publication
```
