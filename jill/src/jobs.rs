//! Scheduled jobs: stored in `schedules.db` and run by systemd user timers
//! that wake the helper through its socket. A unit holds only the job's id.

use crate::store::{self, now};
use crate::tools;
use crate::undo;
use anyhow::{Context, Result, bail};
use rusqlite::{OptionalExtension, params};
use serde_json::{Value, json};
use std::fs;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

const PREFIX: &str = "reynard-jill-job-";
/// How long after a repeating timer's last trigger a non-unit caller is accepted.
const TRIGGER_WINDOW: i64 = 120;

const SCHEMA: &str = "
CREATE TABLE IF NOT EXISTS jobs (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  request TEXT NOT NULL,
  calendar TEXT NOT NULL,
  once INTEGER NOT NULL,
  created INTEGER NOT NULL,
  paused INTEGER NOT NULL DEFAULT 0,
  last_run INTEGER,
  last_result TEXT,
  agent TEXT NOT NULL,
  model TEXT NOT NULL
);
";

#[derive(Debug, Clone)]
pub struct Job {
    pub id: String,
    pub title: String,
    pub request: String,
    pub calendar: String,
    pub once: bool,
    pub created: i64,
    pub paused: bool,
    pub last_run: Option<i64>,
    pub last_result: Option<String>,
    pub agent: String,
    pub model: String,
}

impl Job {
    pub fn to_json(&self) -> Value {
        json!({
            "id": self.id,
            "title": self.title,
            "request": self.request,
            "when": in_words(&self.calendar),
            "once": self.once,
            "created": self.created,
            "paused": self.paused,
            "last_run": self.last_run,
            "last_result": self.last_result,
            "agent": self.agent,
            "model": self.model,
        })
    }
}

/// The parsed result of validating a time or calendar string with systemd.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Schedule {
    pub calendar: String,
    pub once: bool,
    /// Next run in plain words, e.g. "Mon 2026-12-28 09:00:00 IST (6h left)".
    pub next: String,
}

/// Everything needed to decide whether a job may run right now.
#[derive(Debug, Clone, Copy)]
pub struct DueCheck {
    pub now: i64,
    pub paused: bool,
    pub last_run: Option<i64>,
    /// Scheduled epoch seconds for a one-off job, if known.
    pub once_at: Option<i64>,
    /// Epoch seconds when the job's systemd timer last triggered, if known.
    pub last_trigger: Option<i64>,
    /// Whether the socket peer is inside `reynard-jill-job-<id>.service`.
    pub from_unit: bool,
}

pub fn valid_id(id: &str) -> bool {
    let mut chars = id.chars();
    matches!(chars.next(), Some(c) if c.is_ascii_lowercase() || c.is_ascii_digit())
        && id.len() <= 32
        && chars.all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-' || c == '_')
}

fn new_id() -> Result<String> {
    let mut bytes = [0u8; 6];
    fs::File::open("/dev/urandom")?.read_exact(&mut bytes)?;
    Ok(bytes.iter().map(|b| format!("{b:02x}")).collect())
}

pub fn unit_base(id: &str) -> String {
    format!("{PREFIX}{id}")
}

fn unit_dir(home: &Path) -> PathBuf {
    std::env::var_os("XDG_CONFIG_HOME")
        .filter(|d| Path::new(d).is_absolute())
        .map_or_else(|| home.join(".config"), PathBuf::from)
        .join("systemd/user")
}

/// Timer unit text. Holds only the job's id and schedule, never its request.
pub fn timer_unit(id: &str, calendar: &str, once: bool) -> String {
    let persistent = if once { "Persistent=true\n" } else { "" };
    format!(
        "[Unit]\nDescription=Jill scheduled job {id}\n\n[Timer]\nOnCalendar={calendar}\nAccuracySec=1s\n{persistent}\n[Install]\nWantedBy=timers.target\n"
    )
}

/// Service unit text. Skips cleanly while Jill's socket is not enabled.
pub fn service_unit(id: &str) -> String {
    format!(
        "[Unit]\nDescription=Jill scheduled job {id}\nConditionPathExists=%E/systemd/user/sockets.target.wants/reynard-jill.socket\n\n[Service]\nType=oneshot\nExecStart=/usr/bin/jill job {id}\n"
    )
}

/// The usual schedules as people say them, and any other as systemd does.
pub fn in_words(calendar: &str) -> String {
    let parts: Vec<&str> = calendar.split(' ').collect();
    let (days, date, time) = match parts[..] {
        [days, date, time] => (days, date, time),
        [date, time] => ("", date, time),
        _ => return calendar.into(),
    };
    let Some(time) = time.strip_suffix(":00") else { return calendar.into() };
    match (days, date) {
        ("", "*-*-*") if time == "*:00" => "Every hour".into(),
        _ if time.contains(['*', '/', ',', '.']) => calendar.into(),
        ("", "*-*-*") => format!("Every day at {time}"),
        (days, "*-*-*") => format!("Every {} at {time}", days.replace("..", " to ").replace(',', ", ")),
        ("", date) if !date.contains(['*', '/', ',', '.']) => format!("{date} at {time}"),
        _ => calendar.into(),
    }
}

pub fn describe_when(schedule: &Schedule) -> String {
    if schedule.once {
        format!("Once at {}", schedule.next)
    } else {
        format!("{} (next: {})", in_words(&schedule.calendar), schedule.next)
    }
}

pub fn waiting_summary(title: &str, what: &str) -> String {
    let what = tools::one_line(what, 160);
    if what.is_empty() { title.to_owned() } else { format!("{title}: {what}") }
}

/// Validates a calendar expression or one-off local time with systemd.
pub fn validate_when(when: &str) -> Result<Schedule> {
    let when = when.trim();
    if when.is_empty() || when.len() > 200 || when.starts_with('-') || when.chars().any(char::is_control) {
        bail!("Give a valid local time or systemd calendar expression.");
    }
    let out = Command::new("systemd-analyze")
        .args(["calendar", "--iterations=2", "--", when])
        .output()
        .context("couldn't run systemd-analyze")?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        let line = err.lines().next().unwrap_or("That is not a valid time or calendar expression.").trim();
        bail!("{line}");
    }
    parse_calendar(&String::from_utf8_lossy(&out.stdout))
}

/// Parses `systemd-analyze calendar --iterations=2` output.
pub fn parse_calendar(output: &str) -> Result<Schedule> {
    let mut calendar = None;
    let mut next_elapse = None;
    let mut from_now = None;
    let mut once = true;
    let mut second = false;
    for line in output.lines() {
        let line = line.trim();
        if line.starts_with("Iteration #2:") {
            once = false;
            second = true;
        } else if let Some(value) = line.strip_prefix("Normalized form:") {
            calendar = Some(value.trim().to_owned());
        } else if let Some(value) = line.strip_prefix("Next elapse:") {
            next_elapse = Some(value.trim().to_owned());
        } else if !second
            && from_now.is_none()
            && let Some(value) = line.strip_prefix("From now:")
        {
            from_now = Some(value.trim().to_owned());
        }
    }
    let calendar = calendar
        .filter(|c| !c.is_empty() && !c.chars().any(char::is_control))
        .context("systemd-analyze did not return a normalized schedule")?;
    let next_elapse =
        next_elapse.filter(|n| !n.is_empty()).context("systemd-analyze did not return a next run time")?;
    if next_elapse == "never" {
        bail!("That time is already in the past.");
    }
    let next = match from_now.filter(|f| !f.is_empty()) {
        Some(rel) => format!("{next_elapse} ({rel})"),
        None => next_elapse,
    };
    Ok(Schedule { calendar, once, next })
}

fn parse_timestamp(output: &str) -> Option<i64> {
    output.lines().find_map(|line| {
        let rest = line.trim().strip_prefix("UNIX seconds:")?.trim();
        rest.strip_prefix('@')?.parse::<i64>().ok()
    })
}

pub fn timestamp_epoch(when: &str) -> Option<i64> {
    if when.is_empty() || when.starts_with('-') || when.chars().any(char::is_control) {
        return None;
    }
    let out = Command::new("systemd-analyze").args(["timestamp", "--", when]).stderr(Stdio::null()).output().ok()?;
    if !out.status.success() {
        return None;
    }
    parse_timestamp(&String::from_utf8_lossy(&out.stdout))
}

fn parse_trigger(value: &str) -> Option<i64> {
    let value = value.trim();
    if value.is_empty() || value == "n/a" || value == "0" {
        return None;
    }
    if let Some(secs) = value.strip_prefix('@') {
        let secs = secs.split('.').next()?.parse::<i64>().ok()?;
        return (secs > 0).then_some(secs);
    }
    timestamp_epoch(value)
}

pub fn last_trigger(id: &str) -> Option<i64> {
    let timer = format!("{}.timer", unit_base(id));
    let out = Command::new("systemctl")
        .args(["--user", "show", "--timestamp=unix", "-p", "LastTriggerUSec", "--value", &timer])
        .stderr(Stdio::null())
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    parse_trigger(&String::from_utf8_lossy(&out.stdout))
}

pub fn from_job_unit(cgroup: &str, id: &str) -> bool {
    if !valid_id(id) {
        return false;
    }
    let suffix = format!("/{}.service", unit_base(id));
    cgroup.lines().any(|line| line.trim().ends_with(&suffix))
}

pub fn is_due(check: &DueCheck) -> bool {
    if check.paused {
        return false;
    }
    if check.from_unit {
        return true;
    }
    if let Some(at) = check.once_at {
        return check.now >= at && check.last_run.is_none_or(|r| r < at);
    }
    if let Some(trig) = check.last_trigger {
        return trig <= check.now && check.now - trig <= TRIGGER_WINDOW && check.last_run.is_none_or(|r| r < trig);
    }
    false
}

fn systemctl(args: &[&str]) -> Result<()> {
    let out = Command::new("systemctl").arg("--user").args(args).output().context("couldn't run systemctl")?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        let msg = err.trim();
        if msg.is_empty() {
            bail!("systemctl --user {} failed", args.join(" "));
        }
        bail!("systemctl --user {} failed: {msg}", args.join(" "));
    }
    Ok(())
}

/// Disables and deletes a job's systemd timer and service files.
pub fn remove_units(home: &Path, id: &str) {
    if !valid_id(id) {
        return;
    }
    let dir = unit_dir(home);
    let base = unit_base(id);
    let timer = format!("{base}.timer");
    let _ = systemctl(&["disable", "--now", &timer]);
    let _ = fs::remove_file(dir.join(&timer));
    let _ = fs::remove_file(dir.join(format!("{base}.service")));
    let _ = systemctl(&["daemon-reload"]);
}

/// Sends a desktop notification that opens Jill's card when clicked, with the
/// job that waits for the user where there is one.
pub fn notify(headline: &str, body: &str, job: Option<&str>) {
    if cfg!(test) {
        return;
    }
    let headline = tools::one_line(headline, 120);
    let body = tools::one_line(body, 240);
    let _ = Command::new("reynard-notification-send")
        .args(["--app-name", "reynard-jill", "--body-text", &body, &headline, "--exec", "reynard-jill-open"])
        .args(job.map(|id| ["--job", id]).into_iter().flatten())
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map(|mut child| std::thread::spawn(move || child.wait()));
}

/// Whether a one-off job's time passed without it running. Nothing tries it
/// again, unlike a repeating one.
fn missed(job: &Job, at: Option<i64>, now: i64) -> bool {
    job.once && !job.paused && job.last_run.is_none() && job.last_result.is_none() && at.is_some_and(|at| at < now)
}

/// Asks what to do with a job that was missed. It may make no sense anymore, so
/// it does not run by itself.
fn ask_about(job: &Job) -> Result<()> {
    let body = format!("{}, {}", tools::one_line(&job.title, 160), in_words(&job.calendar));
    let sent = Command::new("reynard-notification-send")
        .args(["--app-name", "reynard-jill", "--sticky", "--body-text", &body, "Missed while Jill was off"])
        .args(["--action", "Run now", "reynard-jill-open", "--job"])
        .args(["--action", "Delete", "jill", "jobs", "delete", "--with", &job.id])
        .stdin(Stdio::null())
        .status()?;
    if !sent.success() {
        bail!("couldn't send the notification");
    }
    Ok(())
}

pub struct Schedules {
    db: rusqlite::Connection,
}

impl Schedules {
    pub fn open(root: &Path) -> Result<Self> {
        Ok(Self { db: store::open(&root.join("schedules.db"), SCHEMA)? })
    }

    pub fn open_existing(root: &Path) -> Result<Option<Self>> {
        if !root.join("schedules.db").exists() {
            return Ok(None);
        }
        Self::open(root).map(Some)
    }

    pub fn list(&self) -> Result<Vec<Job>> {
        let mut read = self.db.prepare(
            "SELECT id, title, request, calendar, once, created, paused, last_run, last_result, agent, model FROM jobs ORDER BY created, id",
        )?;
        let rows = read.query_map([], row_to_job)?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    pub fn get(&self, id: &str) -> Result<Option<Job>> {
        self.db
            .query_row(
                "SELECT id, title, request, calendar, once, created, paused, last_run, last_result, agent, model FROM jobs WHERE id = ?1",
                [id],
                row_to_job,
            )
            .optional()
            .map_err(Into::into)
    }

    /// Creates the systemd units, row, and active timer. Leaves neither unit nor row if any step fails.
    pub fn create(
        &self,
        home: &Path,
        title: &str,
        request: &str,
        schedule: &Schedule,
        agent: &str,
        model: &str,
    ) -> Result<Job> {
        let id = new_id()?;
        let job = Job {
            id: id.clone(),
            title: title.to_owned(),
            request: request.to_owned(),
            calendar: schedule.calendar.clone(),
            once: schedule.once,
            created: now(),
            paused: false,
            last_run: None,
            last_result: None,
            agent: agent.to_owned(),
            model: model.to_owned(),
        };
        let dir = unit_dir(home);
        let base = unit_base(&id);
        let timer_name = format!("{base}.timer");
        let timer_path = dir.join(&timer_name);
        let service_path = dir.join(format!("{base}.service"));

        let mut wrote_units = false;
        let mut inserted = false;
        let mut may_enabled = false;

        let result = (|| -> Result<()> {
            fs::create_dir_all(&dir)?;
            wrote_units = true;
            undo::write_whole(&service_path, service_unit(&id).as_bytes())?;
            undo::write_whole(&timer_path, timer_unit(&id, &job.calendar, job.once).as_bytes())?;
            self.db.execute(
                "INSERT INTO jobs (id, title, request, calendar, once, created, paused, agent, model) VALUES (?1, ?2, ?3, ?4, ?5, ?6, 0, ?7, ?8)",
                params![job.id, job.title, job.request, job.calendar, i64::from(job.once), job.created, job.agent, job.model],
            )?;
            inserted = true;
            systemctl(&["daemon-reload"])?;
            may_enabled = true;
            systemctl(&["enable", "--now", &timer_name])?;
            Ok(())
        })();

        if let Err(err) = result {
            if may_enabled {
                let _ = systemctl(&["disable", "--now", &timer_name]);
            }
            if wrote_units {
                let _ = fs::remove_file(&timer_path);
                let _ = fs::remove_file(&service_path);
                let _ = systemctl(&["daemon-reload"]);
            }
            if inserted {
                let _ = self.db.execute("DELETE FROM jobs WHERE id = ?1", [&id]);
            }
            return Err(err);
        }
        Ok(job)
    }

    pub fn cancel(&self, home: &Path, id: &str) -> Result<Job> {
        if !valid_id(id) {
            bail!("That is not a valid job id.");
        }
        let job = self.get(id)?.context("There is no scheduled job with that id.")?;
        remove_units(home, id);
        self.db.execute("DELETE FROM jobs WHERE id = ?1", [id])?;
        Ok(job)
    }

    pub fn set_paused(&self, id: &str, paused: bool) -> Result<()> {
        if !valid_id(id) {
            bail!("That is not a valid job id.");
        }
        let _job = self.get(id)?.context("There is no scheduled job with that id.")?;
        let timer = format!("{}.timer", unit_base(id));
        if paused {
            systemctl(&["disable", "--now", &timer])?;
        } else {
            systemctl(&["enable", "--now", &timer])?;
        }
        self.db.execute("UPDATE jobs SET paused = ?2 WHERE id = ?1", params![id, i64::from(paused)])?;
        Ok(())
    }

    pub fn record_run(&self, id: &str, result: &str) -> Result<()> {
        self.db.execute("UPDATE jobs SET last_run = ?2, last_result = ?3 WHERE id = ?1", params![id, now(), result])?;
        Ok(())
    }

    /// Asks once about each job that was missed while she was off. Settings
    /// shows it as missed from then on.
    pub fn ask_about_missed(&self) -> Result<usize> {
        let mut asked = 0;
        for job in self.list()? {
            if job.once && missed(&job, timestamp_epoch(&job.calendar), now()) {
                ask_about(&job)?;
                self.db
                    .execute("UPDATE jobs SET last_result = 'Missed while Jill was off' WHERE id = ?1", [&job.id])?;
                asked += 1;
            }
        }
        Ok(asked)
    }

    pub fn delete(&self, id: &str) -> Result<()> {
        self.db.execute("DELETE FROM jobs WHERE id = ?1", [id])?;
        Ok(())
    }
}

fn row_to_job(r: &rusqlite::Row<'_>) -> rusqlite::Result<Job> {
    Ok(Job {
        id: r.get(0)?,
        title: r.get(1)?,
        request: r.get(2)?,
        calendar: r.get(3)?,
        once: r.get::<_, i64>(4)? != 0,
        created: r.get(5)?,
        paused: r.get::<_, i64>(6)? != 0,
        last_run: r.get(7)?,
        last_result: r.get(8)?,
        agent: r.get(9)?,
        model: r.get(10)?,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn job_ids_are_strict() {
        for good in ["a1b2c3d4e5f6", "job-1_a", "0"] {
            assert!(valid_id(good), "{good}");
        }
        for bad in ["", "../x", "a/b", "A1", "-bad", "a b", "a\nb", &"a".repeat(33)] {
            assert!(!valid_id(bad), "{bad}");
        }
    }

    #[test]
    fn calendar_output_parses_repeating_once_and_past() {
        let repeating = "\
  Original form: daily
Normalized form: *-*-* 00:00:00
    Next elapse: Tue 2026-12-29 00:00:00 IST
       (in UTC): Mon 2026-12-28 18:30:00 UTC
       From now: 21h left
   Iteration #2: Wed 2026-12-30 00:00:00 IST
       (in UTC): Tue 2026-12-29 18:30:00 UTC
       From now: 1 day 21h left
";
        let s = parse_calendar(repeating).unwrap();
        assert_eq!(s.calendar, "*-*-* 00:00:00");
        assert!(!s.once);
        assert_eq!(s.next, "Tue 2026-12-29 00:00:00 IST (21h left)");

        let once = "\
Normalized form: 2030-05-01 14:30:00
    Next elapse: Wed 2030-05-01 14:30:00 IST
       (in UTC): Wed 2030-05-01 09:00:00 UTC
       From now: 3 years 4 months left
";
        let s = parse_calendar(once).unwrap();
        assert!(s.once);
        assert_eq!(s.calendar, "2030-05-01 14:30:00");

        let past = "Normalized form: 2020-01-01 00:00:00\n    Next elapse: never\n";
        assert!(parse_calendar(past).is_err());

        let injected = "Normalized form: daily\nExecStart=evil\n    Next elapse: never\n";
        assert!(parse_calendar(injected).is_err());
        assert!(validate_when("daily\nExecStart=evil").is_err());
        assert!(validate_when("--help").is_err());
    }

    #[test]
    fn only_a_one_off_job_that_never_ran_is_missed() {
        let job = Job {
            id: "abc".into(),
            title: String::new(),
            request: String::new(),
            calendar: String::new(),
            once: true,
            created: 0,
            paused: false,
            last_run: None,
            last_result: None,
            agent: String::new(),
            model: String::new(),
        };
        assert!(missed(&job, Some(10), 20));
        assert!(!missed(&job, Some(30), 20) && !missed(&job, None, 20));
        assert!(!missed(&Job { paused: true, ..job.clone() }, Some(10), 20));
        assert!(!missed(&Job { once: false, ..job.clone() }, Some(10), 20));
        assert!(!missed(&Job { last_run: Some(11), ..job.clone() }, Some(10), 20));
        assert!(!missed(&Job { last_result: Some("Missed".into()), ..job }, Some(10), 20), "asked about once");
    }

    #[test]
    fn schedules_are_said_plainly() {
        for (calendar, words) in [
            ("*-*-* 09:00:00", "Every day at 09:00"),
            ("Mon..Fri *-*-* 08:30:00", "Every Mon to Fri at 08:30"),
            ("*-*-* *:00:00", "Every hour"),
            ("2026-12-30 14:30:00", "2026-12-30 at 14:30"),
            ("*-*-01 09:00:00", "*-*-01 09:00:00"),
            ("*-*-* 09..17:00:00", "*-*-* 09..17:00:00"),
        ] {
            assert_eq!(in_words(calendar), words);
        }
    }

    #[test]
    fn units_hold_only_the_id_and_guard_on_socket() {
        let timer = timer_unit("a1b2c3d4e5f6", "2030-05-01 14:30:00", true);
        assert!(timer.contains("OnCalendar=2030-05-01 14:30:00"));
        assert!(timer.contains("Persistent=true"));
        let repeat = timer_unit("a1b2c3d4e5f6", "*-*-* 09:00:00", false);
        assert!(!repeat.contains("Persistent=true"));
        let service = service_unit("a1b2c3d4e5f6");
        assert!(service.contains("ConditionPathExists=%E/systemd/user/sockets.target.wants/reynard-jill.socket"));
        assert!(service.contains("ExecStart=/usr/bin/jill job a1b2c3d4e5f6"));
    }

    #[test]
    fn due_check_accepts_only_active_due_or_unit_runs() {
        let base =
            DueCheck { now: 1000, paused: false, last_run: None, once_at: None, last_trigger: None, from_unit: false };
        assert!(!is_due(&base));
        assert!(is_due(&DueCheck { from_unit: true, ..base }));
        assert!(!is_due(&DueCheck { paused: true, from_unit: true, ..base }));
        assert!(is_due(&DueCheck { once_at: Some(900), ..base }));
        assert!(!is_due(&DueCheck { once_at: Some(1100), ..base }));
        assert!(!is_due(&DueCheck { once_at: Some(900), last_run: Some(900), ..base }));
        assert!(is_due(&DueCheck { last_trigger: Some(950), ..base }));
        assert!(!is_due(&DueCheck { last_trigger: Some(950), last_run: Some(955), ..base }));
        assert!(!is_due(&DueCheck { last_trigger: Some(1000 - TRIGGER_WINDOW - 1), ..base }));
        assert!(!is_due(&DueCheck { last_trigger: Some(1001), ..base }));
        assert!(from_job_unit(
            "0::/user.slice/user-1000.slice/user@1000.service/app.slice/reynard-jill-job-abc123.service\n",
            "abc123"
        ));
        assert!(!from_job_unit(
            "0::/user.slice/user-1000.slice/user@1000.service/app.slice/reynard-jill.service\n",
            "abc123"
        ));
        assert!(!from_job_unit("0::/user.slice/reynard-jill-job-abc1234.service\n", "abc123"));
    }

    #[test]
    fn trigger_and_timestamp_parse() {
        assert_eq!(parse_timestamp("   UNIX seconds: @1903856400\n"), Some(1903856400));
        assert_eq!(parse_trigger("@1798403400.123456"), Some(1798403400));
        assert_eq!(parse_trigger("n/a"), None);
        assert_eq!(parse_trigger("0"), None);
        assert_eq!(parse_trigger(""), None);
    }
}
