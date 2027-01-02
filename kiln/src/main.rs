#![forbid(unsafe_code)]

mod builder;
mod custom;
mod dev_path;
mod error;
mod fs_util;
mod identity;
mod packages;
mod select;
mod source;
mod status;

use crate::error::{KilnError, Result};
use crate::identity::{Channel, Edition};
use clap::{Parser, Subcommand};
use rustix::process::geteuid;
use std::collections::BTreeSet;
use std::io::{self, IsTerminal, Read, Write};
use std::path::PathBuf;
use std::process::Command;

#[derive(Parser)]
#[command(name = "kiln", about = "Reynard local system image builder and checkout manager")]
struct Cli {
    #[command(subcommand)]
    cmd: Cmd,
}

#[derive(Subcommand)]
enum Cmd {
    /// Print structured JSON status for Settings and scripts
    Status,
    /// Query booted image identity
    Identity {
        #[command(subcommand)]
        sub: IdentityCmd,
    },
    /// Read or validate channel configuration
    Channel {
        #[command(subcommand)]
        sub: ChannelCmd,
    },
    /// Search Fedora packages via dnf5
    Search {
        #[arg(required = true)]
        words: Vec<String>,
    },
    /// Show configured package additions and removals
    List {
        #[arg(long)]
        json: bool,
    },
    /// Plan/apply a package list edit (add or remove)
    Edit {
        /// "add" or "remove"
        op: String,
        #[arg(required = true)]
        names: Vec<String>,
    },
    /// Show or manage custom Containerfile state
    Custom {
        #[command(subcommand)]
        sub: CustomCmd,
    },
    /// Select changed Reynard apps against published manifest
    Select {
        snapshot: PathBuf,
        #[arg(long)]
        manifest: Option<PathBuf>,
        #[arg(long, default_value = "x86_64")]
        arch: String,
        #[arg(long, default_value = "")]
        base_digest: String,
        #[arg(long, default_value = "")]
        dep_inputs: String,
    },
    /// Check disk space and inode preflight
    Preflight {
        #[arg(long)]
        warm: bool,
    },
    /// Capture immutable base RPM inventory (run by finish.sh)
    CaptureBase,
    /// Manage per-UID desktop checkout overrides
    Dev {
        #[command(subcommand)]
        sub: DevCmd,
    },
    /// Privileged root-boundary actions (invoked via sudo/pkexec)
    Root {
        #[command(subcommand)]
        sub: RootCmd,
    },
}

#[derive(Subcommand)]
enum IdentityCmd {
    Current,
    Edition,
    Ref {
        edition: String,
        nvidia: String,
        digest: Option<String>,
    },
    /// Compute canonical customization fingerprint for a packages.json file
    Fingerprint { file: PathBuf },
}

#[derive(Subcommand)]
enum ChannelCmd {
    Read,
    ValidateDev { path: String },
    FetchLatest { dest: Option<PathBuf> },
    SnapshotDev { src: String, dest: PathBuf },
}

#[derive(Subcommand)]
enum CustomCmd {
    Status,
    Render,
    Create,
    Commit { expected_sha256: String },
    Disable,
    Enable,
}

#[derive(Subcommand)]
enum DevCmd {
    /// Resolve active next-login path for a UID (plain path or JSON)
    Resolve {
        uid: u32,
        #[arg(long)]
        json: bool,
    },
    Status {
        #[arg(long)]
        json: bool,
        #[arg(long)]
        uid: Option<u32>,
    },
    Validate { path: String },
    Set {
        mode: String,
        uid: u32,
        path: String,
    },
    Unlink { uid: u32 },
    LegacyPath,
}

#[derive(Subcommand)]
enum RootCmd {
    CommitPackages,
    Build {
        #[arg(long)]
        edition: Option<String>,
        #[arg(long)]
        nvidia: Option<String>,
        #[arg(long)]
        base_ref: Option<String>,
        #[arg(long)]
        from_update: bool,
    },
    Channel {
        target: String,
        checkout: Option<String>,
    },
    CustomCreate,
    CustomCommit { expected_sha256: String },
    CustomDisable,
    CustomEnable,
    DevSet {
        mode: String,
        path: String,
    },
    DevUnlink,
    DevMigrate,
}

fn caller_uid() -> Result<u32> {
    if !geteuid().is_root() {
        return Ok(dev_path::current_uid());
    }
    let raw = std::env::var("PKEXEC_UID")
        .or_else(|_| std::env::var("SUDO_UID"))
        .unwrap_or_else(|_| "0".to_string());
    raw.parse::<u32>()
        .map_err(|_| KilnError::permission("Invalid caller UID."))
}

fn caller_name(uid: u32) -> Option<String> {
    let model = dev_path::load_admin_model(dev_path::ADMIN_GROUP);
    model
        .user_uids
        .into_iter()
        .find_map(|(name, id)| (id == uid).then_some(name))
}

fn permission_of(user: &str, key: &str) -> String {
    let raw = std::fs::read_to_string("/etc/reynard/permissions.json").unwrap_or_default();
    let val: serde_json::Value = serde_json::from_str(&raw).unwrap_or(serde_json::json!({}));
    if let Some(s) = val
        .pointer(&format!("/users/{user}/{key}"))
        .and_then(|v| v.as_str())
        && matches!(s, "allow" | "ask" | "deny")
    {
        return s.to_string();
    }
    if let Some(s) = val
        .pointer(&format!("/default/{key}"))
        .and_then(|v| v.as_str())
        && matches!(s, "allow" | "ask" | "deny")
    {
        return s.to_string();
    }
    if key == "tpm" {
        "deny".to_string()
    } else {
        "ask".to_string()
    }
}

fn require_admin(uid: u32, action_desc: &str) -> Result<()> {
    let model = dev_path::load_admin_model(dev_path::ADMIN_GROUP);
    if uid == 0 || dev_path::user_is_admin(uid, &model) {
        return Ok(());
    }
    Err(KilnError::permission(format!(
        "{action_desc} requires an administrator."
    )))
}

fn run_root(sub: RootCmd) -> Result<()> {
    if !geteuid().is_root() {
        return Err(KilnError::permission("kiln root must run as root."));
    }
    let uid = caller_uid()?;
    let model = dev_path::load_admin_model(dev_path::ADMIN_GROUP);
    let is_adm = uid == 0 || dev_path::user_is_admin(uid, &model);
    let uname = caller_name(uid).unwrap_or_default();

    match sub {
        RootCmd::CommitPackages => {
            require_admin(uid, "Editing the package list")?;
            let mut buf = Vec::new();
            io::stdin()
                .read_to_end(&mut buf)
                .map_err(|e| KilnError::general(format!("Cannot read stdin: {e}")))?;
            let saved = packages::commit_packages_json(&buf, std::path::Path::new(packages::PACKAGES_FILE))?;
            println!("{}", serde_json::to_string(&saved).unwrap_or_default());
        }
        RootCmd::Build {
            edition,
            nvidia,
            base_ref,
            from_update,
        } => {
            if !from_update {
                require_admin(uid, "Explicit image builds")?;
            } else if !is_adm && permission_of(&uname, "update") != "allow" {
                return Err(KilnError::permission(
                    "This account is not allowed to update the system image.",
                ));
            }
            let ed = edition.as_deref().map(Edition::parse).transpose()?;
            let nv = nvidia.as_deref().map(|s| matches!(s, "1" | "true" | "yes"));
            let res = builder::build_and_stage(ed, nv, base_ref.as_deref(), None, None)?;
            println!("{}", serde_json::to_string(&res).unwrap_or_default());
        }
        RootCmd::Channel { target, checkout } => {
            let target_ch = Channel::parse(&target)?;
            let cur_ch = source::read_channel(std::path::Path::new(source::CHANNEL_FILE))?;
            if target_ch == Channel::Dev || cur_ch.channel == "dev" {
                require_admin(uid, "Entering or leaving the Dev channel")?;
            } else if !is_adm && permission_of(&uname, "edition") == "deny" {
                return Err(KilnError::permission(
                    "This account is not allowed to switch the channel.",
                ));
            }
            let res = builder::switch_channel(target_ch, checkout.as_deref())?;
            println!("{}", serde_json::to_string(&res).unwrap_or_default());
        }
        RootCmd::CustomCreate => {
            require_admin(uid, "Custom Containerfile operations")?;
            let res = custom::create_exclusive(
                std::path::Path::new(packages::PACKAGES_FILE),
                std::path::Path::new(custom::CONTAINERFILE),
                std::path::Path::new(custom::CONTAINERFILE_OFF),
            )?;
            println!("{}", serde_json::to_string(&res).unwrap_or_default());
        }
        RootCmd::CustomCommit { expected_sha256 } => {
            require_admin(uid, "Custom Containerfile operations")?;
            let mut buf = Vec::new();
            io::stdin()
                .read_to_end(&mut buf)
                .map_err(|e| KilnError::general(format!("Cannot read stdin: {e}")))?;
            let sha = custom::commit_content(
                &buf,
                &expected_sha256,
                std::path::Path::new(custom::CONTAINERFILE),
                std::path::Path::new(custom::CONTAINERFILE_OFF),
            )?;
            println!("{}", serde_json::json!({"state": "saved", "sha256": sha}));
        }
        RootCmd::CustomDisable => {
            require_admin(uid, "Custom Containerfile operations")?;
            let state = custom::disable_custom(
                std::path::Path::new(custom::CONTAINERFILE),
                std::path::Path::new(custom::CONTAINERFILE_OFF),
            )?;
            println!("{}", serde_json::json!({"state": state}));
        }
        RootCmd::CustomEnable => {
            require_admin(uid, "Custom Containerfile operations")?;
            let state = custom::enable_custom(
                std::path::Path::new(custom::CONTAINERFILE),
                std::path::Path::new(custom::CONTAINERFILE_OFF),
            )?;
            println!("{}", serde_json::json!({"state": state}));
        }
        RootCmd::DevSet { mode, path } => {
            require_admin(uid, "Setting a desktop checkout override")?;
            let valid = dev_path::set_pointer(
                &mode,
                uid,
                &path,
                std::path::Path::new(dev_path::RUN_DEV_DIR),
                std::path::Path::new(dev_path::ETC_DEV_DIR),
                dev_path::ADMIN_GROUP,
            )?;
            println!("{valid}");
        }
        RootCmd::DevUnlink => {
            require_admin(uid, "Removing a desktop checkout override")?;
            dev_path::unlink_pointers(
                uid,
                std::path::Path::new(dev_path::RUN_DEV_DIR),
                std::path::Path::new(dev_path::ETC_DEV_DIR),
                Some(std::path::Path::new(dev_path::LEGACY_SUDOERS)),
            )?;
            println!("ok");
        }
        RootCmd::DevMigrate => {
            require_admin(uid, "Migrating legacy /etc/reynard.conf")?;
            let res = dev_path::migrate_legacy(
                uid,
                std::path::Path::new(dev_path::ETC_DEV_DIR),
                std::path::Path::new(dev_path::LEGACY_CONF),
                std::path::Path::new(dev_path::LEGACY_SUDOERS),
                dev_path::ADMIN_GROUP,
            )?;
            println!("{}", serde_json::to_string(&res).unwrap_or_default());
        }
    }
    Ok(())
}

fn confirm_prompt(prompt: &str, default_yes: bool) -> bool {
    if !io::stdin().is_terminal() {
        return false;
    }
    if let Ok(status) = Command::new("gum")
        .args([
            "confirm",
            if default_yes { "--default=true" } else { "--default=false" },
            prompt,
        ])
        .status()
        && status.code().is_some()
    {
        return status.success();
    }
    let hint = if default_yes { "[Y/n]" } else { "[y/N]" };
    print!("{prompt} {hint} ");
    let _ = io::stdout().flush();
    let mut line = String::new();
    if io::stdin().read_line(&mut line).is_err() {
        return false;
    }
    match line.trim().to_ascii_lowercase().as_str() {
        "" => default_yes,
        "y" | "yes" => true,
        _ => false,
    }
}

fn run_edit_interactive(op: &str, names: &[String]) -> Result<()> {
    let (cf, cf_off) = custom::effective_paths();
    if custom::mode_status(&cf, &cf_off)? == custom::CustomState::Custom {
        return Err(KilnError::invalid(format!(
            "Custom Containerfile mode is active. Edit {} instead of using 'reynard image {op}'.",
            cf.display()
        )));
    }
    let pkg_path = packages::effective_packages_path();
    let cur = packages::read_packages_list(&pkg_path)?;
    let expected = fs_util::file_digest_or_absent(&pkg_path)?;
    let policy = packages::load_policy(None)?;
    let base_names: BTreeSet<String> =
        packages::read_base_inventory(std::path::Path::new(packages::BASE_INVENTORY_FILE))?
            .map(|inv| inv.packages.into_keys().collect())
            .unwrap_or_default();

    let (add_req, rem_req): (&[String], &[String]) = match op {
        "add" => (names, &[]),
        "remove" => (&[], names),
        other => return Err(KilnError::invalid(format!("Unknown edit op: {other}"))),
    };
    let trans = packages::compute_transitions(&cur, &base_names, &policy, add_req, rem_req, |n| {
        packages::dnf_check_available(n, "x86_64", false)
    })?;
    for n in &trans.noops {
        println!("  = {n}");
    }
    let mut has_refusal = !trans.refused.is_empty();
    for r in &trans.refused {
        eprintln!("Refused {r}");
    }
    if op == "remove" {
        for name in names {
            if let Ok(Some((msg, would_remove))) =
                packages::check_dnf_removal_details(std::slice::from_ref(name), &base_names, &policy)
            {
                has_refusal = true;
                eprintln!("Refused {name}: {msg}");
                if !would_remove.is_empty() {
                    eprintln!("  Removing {name} would also remove: {}", would_remove.join(" "));
                }
            }
        }
    }
    if !trans.missing.is_empty() {
        for m in &trans.missing {
            eprintln!("Not found in Fedora's repositories: {m}");
        }
        eprintln!(
            "Try 'reynard software', Flathub, or 'reynard image custom' for packages outside Fedora's repositories."
        );
        if !trans.changed
            || !confirm_prompt("Omit missing package(s) and continue with the rest?", false)
        {
            return Err(KilnError::invalid("Cancelled."));
        }
    }
    if !trans.removed.is_empty()
        && let Some((msg, would_remove)) =
            packages::check_dnf_removal_details(&trans.removed, &base_names, &policy)?
    {
        eprintln!("Transaction refused (remove): {msg}");
        if !would_remove.is_empty() {
            eprintln!("  Would also remove: {}", would_remove.join(" "));
        }
        return Err(KilnError::invalid("Edit refused; package list was not changed."));
    }
    if has_refusal {
        if !trans.changed || !confirm_prompt("Continue with only the allowed changes?", false) {
            return Err(KilnError::invalid("Edit refused; package list was not changed."));
        }
    }
    if !trans.changed {
        println!("No changes needed.");
        return Ok(());
    }

    println!("Proposed package list changes:");
    for p in &trans.added {
        println!("  + add {p}");
    }
    for p in &trans.cleared_remove {
        println!("  + restore {p}");
    }
    for p in &trans.removed {
        println!("  - remove {p}");
    }
    for p in &trans.cleared_add {
        println!("  - drop {p}");
    }
    let auto_yes = std::env::var("REYNARD_IMAGE_YES").as_deref() == Ok("1");
    if io::stdin().is_terminal() && !auto_yes && !confirm_prompt("Save these changes?", true) {
        println!("Cancelled.");
        return Ok(());
    }

    let payload = serde_json::json!({
        "expectedDigest": expected,
        "packages": trans.after
    });
    let uid = dev_path::current_uid();
    let model = dev_path::load_admin_model(dev_path::ADMIN_GROUP);
    let is_adm = uid == 0 || dev_path::user_is_admin(uid, &model);
    let has_tty = io::stdin().is_terminal() || io::stderr().is_terminal();
    let (elev, elev_args): (&str, Vec<&str>) = if geteuid().is_root() {
        ("/usr/bin/kiln", vec!["root", "commit-packages"])
    } else if has_tty && is_adm {
        ("/usr/bin/sudo", vec!["/usr/bin/kiln", "root", "commit-packages"])
    } else {
        ("/usr/bin/pkexec", vec!["/usr/bin/kiln", "root", "commit-packages"])
    };
    let mut child = Command::new(elev)
        .args(&elev_args)
        .stdin(std::process::Stdio::piped())
        .spawn()
        .map_err(|e| KilnError::general(format!("Cannot launch {elev}: {e}")))?;
    if let Some(mut stdin) = child.stdin.take() {
        stdin
            .write_all(&serde_json::to_vec(&payload).unwrap_or_default())
            .ok();
    }
    let status = child
        .wait()
        .map_err(|e| KilnError::general(format!("{elev} wait failed: {e}")))?;
    if !status.success() {
        return Err(KilnError::general("Failed to save package list."));
    }
    println!("Saved {}.", pkg_path.display());

    let no_prompt = std::env::var("REYNARD_IMAGE_NO_BUILD_PROMPT").as_deref() == Ok("1");
    if io::stdin().is_terminal() && !no_prompt {
        if confirm_prompt("Build now?", true) {
            let build_status = Command::new("reynard-image-build")
                .status()
                .map_err(|e| KilnError::general(format!("Cannot run reynard-image-build: {e}")))?;
            if !build_status.success() {
                return Err(KilnError::general("Image build failed."));
            }
        } else {
            println!("Saved for later. Run 'reynard image build' when ready.");
        }
    }
    Ok(())
}

fn dispatch() -> Result<()> {
    let cli = Cli::parse();
    match cli.cmd {
        Cmd::Status => {
            println!("{}", serde_json::to_string_pretty(&status::collect_status()).unwrap_or_default());
        }
        Cmd::Identity { sub } => match sub {
            IdentityCmd::Current => {
                let info = identity::current_identity(&identity::effective_metadata_path(), None)?;
                println!("{}", serde_json::to_string(&info).unwrap_or_default());
            }
            IdentityCmd::Edition => {
                let info = identity::current_identity(&identity::effective_metadata_path(), None)?;
                println!("{}", info.edition);
            }
            IdentityCmd::Ref { edition, nvidia, digest } => {
                let ed = Edition::parse(&edition)?;
                let nv = matches!(nvidia.as_str(), "1" | "true" | "yes");
                println!("{}", identity::image_ref(ed, nv, digest.as_deref(), "latest")?);
            }
            IdentityCmd::Fingerprint { file } => {
                let list = packages::read_packages_list(&file)?;
                println!("{}", identity::customization_fingerprint(&list));
            }
        },
        Cmd::Channel { sub } => match sub {
            ChannelCmd::Read => {
                let cfg = source::read_channel(&source::effective_channel_path())?;
                println!("{}", serde_json::to_string(&cfg).unwrap_or_default());
            }
            ChannelCmd::ValidateDev { path } => {
                println!("{}", source::validate_dev_monorepo(&path)?);
            }
            ChannelCmd::FetchLatest { dest } => {
                let d = dest.unwrap_or_else(|| PathBuf::from(source::LATEST_SOURCE_DIR));
                let meta = source::fetch_latest_snapshot(&d, None, "main")?;
                println!("{}", serde_json::to_string(&meta).unwrap_or_default());
            }
            ChannelCmd::SnapshotDev { src, dest } => {
                let meta = source::snapshot_dev_checkout(&src, &dest, true)?;
                println!("{}", serde_json::to_string(&meta).unwrap_or_default());
            }
        },
        Cmd::Search { words } => {
            let _ = packages::dnf_search(&words)?;
        }
        Cmd::List { json } => {
            let st = status::collect_status();
            if json {
                println!("{}", serde_json::to_string_pretty(&st).unwrap_or_default());
            } else {
                println!("Mode:    {}", st.mode);
                println!("Channel: {} (booted: {})", st.channel, st.booted_channel);
                println!("Added:   {}", if st.packages.add.is_empty() { "(none)".into() } else { st.packages.add.join(", ") });
                println!("Removed: {}", if st.packages.remove.is_empty() { "(none)".into() } else { st.packages.remove.join(", ") });
                if st.mode == "custom" {
                    println!("Note: custom Containerfile active ({}); list above is frozen and unused.", st.custom_path);
                }
            }
        }
        Cmd::Edit { op, names } => run_edit_interactive(&op, &names)?,
        Cmd::Custom { sub } => {
            let (cf, cf_off) = custom::effective_paths();
            let pkg = packages::effective_packages_path();
            match sub {
                CustomCmd::Status => {
                    println!("{}", serde_json::to_string(&custom::custom_status(&cf, &cf_off)?).unwrap_or_default());
                }
                CustomCmd::Render => {
                    let list = packages::read_packages_list(&pkg)?;
                    print!("{}", custom::render_starter_containerfile(&list));
                }
                CustomCmd::Create => {
                    println!("{}", serde_json::to_string(&custom::create_exclusive(&pkg, &cf, &cf_off)?).unwrap_or_default());
                }
                CustomCmd::Commit { expected_sha256 } => {
                    let mut buf = Vec::new();
                    io::stdin().read_to_end(&mut buf).map_err(|e| KilnError::general(e.to_string()))?;
                    let sha = custom::commit_content(&buf, &expected_sha256, &cf, &cf_off)?;
                    println!("{}", serde_json::json!({"state": "saved", "sha256": sha}));
                }
                CustomCmd::Disable => {
                    println!("{}", serde_json::json!({"state": custom::disable_custom(&cf, &cf_off)?}));
                }
                CustomCmd::Enable => {
                    println!("{}", serde_json::json!({"state": custom::enable_custom(&cf, &cf_off)?}));
                }
            }
        }
        Cmd::Select {
            snapshot,
            manifest,
            arch,
            base_digest,
            dep_inputs,
        } => {
            let m = select::load_manifest(manifest.as_deref())?;
            let r = select::select_apps(&snapshot, &m, &arch, &base_digest, &dep_inputs)?;
            println!("{}", serde_json::to_string_pretty(&r).unwrap_or_default());
        }
        Cmd::Preflight { warm } => {
            let r = builder::preflight_space(warm, std::path::Path::new(builder::BUILD_STATE_DIR), std::path::Path::new("/tmp"))?;
            println!("{}", serde_json::to_string_pretty(&r).unwrap_or_default());
        }
        Cmd::CaptureBase => {
            let inv = packages::capture_base_inventory(
                std::path::Path::new(packages::BASE_INVENTORY_FILE),
                std::path::Path::new(packages::PROTECTED_DNF_FILE),
            )?;
            println!("Captured {} packages ({} protected)", inv.packages.len(), inv.protected.len());
        }
        Cmd::Dev { sub } => match sub {
            DevCmd::Resolve { uid, json } => {
                let st = dev_path::dev_status(
                    uid,
                    std::path::Path::new(dev_path::RUN_DEV_DIR),
                    std::path::Path::new(dev_path::ETC_DEV_DIR),
                    dev_path::ADMIN_GROUP,
                );
                if json {
                    println!("{}", serde_json::to_string(&st).unwrap_or_default());
                } else {
                    println!("{}", st.next_path);
                }
            }
            DevCmd::Status { json, uid } => {
                let target_uid = uid.unwrap_or_else(dev_path::current_uid);
                let st = dev_path::dev_status(
                    target_uid,
                    std::path::Path::new(dev_path::RUN_DEV_DIR),
                    std::path::Path::new(dev_path::ETC_DEV_DIR),
                    dev_path::ADMIN_GROUP,
                );
                if json {
                    println!("{}", serde_json::to_string_pretty(&st).unwrap_or_default());
                } else {
                    println!("Try:        {}", st.try_path.as_deref().unwrap_or("(none)"));
                    println!("Link:       {}", st.link_path.as_deref().unwrap_or("(none)"));
                    println!("Next login: {} ({})", st.next_path, st.next_kind);
                    for w in &st.warnings {
                        eprintln!("Warning: {w}");
                    }
                }
            }
            DevCmd::Validate { path } => {
                println!("{}", dev_path::validate_checkout(&path, dev_path::ADMIN_GROUP)?);
            }
            DevCmd::Set { mode, uid, path } => {
                println!("{}", dev_path::set_pointer(
                    &mode,
                    uid,
                    &path,
                    std::path::Path::new(dev_path::RUN_DEV_DIR),
                    std::path::Path::new(dev_path::ETC_DEV_DIR),
                    dev_path::ADMIN_GROUP,
                )?);
            }
            DevCmd::Unlink { uid } => {
                dev_path::unlink_pointers(
                    uid,
                    std::path::Path::new(dev_path::RUN_DEV_DIR),
                    std::path::Path::new(dev_path::ETC_DEV_DIR),
                    Some(std::path::Path::new(dev_path::LEGACY_SUDOERS)),
                )?;
            }
            DevCmd::LegacyPath => {
                let (val, err) = dev_path::parse_legacy_reynard_conf(std::path::Path::new(dev_path::LEGACY_CONF));
                if let Some(e) = err {
                    return Err(KilnError::invalid(e));
                }
                if let Some(p) = val {
                    println!("{p}");
                }
            }
        },
        Cmd::Root { sub } => run_root(sub)?,
    }
    Ok(())
}

fn main() {
    if let Err(err) = dispatch() {
        eprintln!("Error: {err}");
        std::process::exit(err.exit_code());
    }
}
