//! What the user chose, and the lists it starts from.

use crate::apps::App;
use anyhow::{Context, Result, bail};
use serde_json::{Map, Value, json};
use std::collections::BTreeMap;
use std::fs;
use std::path::PathBuf;

/// What happens to apps nobody can see.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Hidden {
    pub slow: bool,
    pub pause: bool,
}

impl Hidden {
    fn named(name: &str) -> Option<Self> {
        Some(match name {
            "leave" | "full" => Self { slow: false, pause: false },
            "slow" => Self { slow: true, pause: false },
            "slow-pause" => Self { slow: true, pause: true },
            "pause" => Self { slow: false, pause: true },
            _ => return None,
        })
    }
}

/// What one app was given.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct Rule {
    pub hidden: Option<Hidden>,
    /// `fast`, `slow` or a list.
    pub cores: Option<String>,
    /// `low` or `high`.
    pub priority: Option<String>,
    /// Of the whole processor, in percent.
    pub processor: Option<u64>,
    pub memory: Option<u64>,
}

pub struct Settings {
    pub file: PathBuf,
    own: Map<String, Value>,
    lists: Value,
}

/// Every setting, what it can be, and what it is until it is changed. A list of nothing is a
/// switch, and a number has the least and the most it can be.
const KNOWN: [(&str, &[&str], &str); 22] = [
    ("on", &[], "true"),
    ("plugged", &["leave", "slow", "slow-pause", "pause"], "slow"),
    ("battery", &["leave", "slow", "slow-pause", "pause"], "slow-pause"),
    ("pauseAfter", &["1", "60"], "5"),
    ("learn", &[], "true"),
    ("away", &["battery", "always", "never"], "battery"),
    ("awayAfter", &["10", "3600"], "60"),
    ("idleAfter", &["30", "3600"], "120"),
    ("notice", &[], "true"),
    ("messages", &[], "true"),
    ("sound", &[], "true"),
    ("microphone", &[], "true"),
    ("camera", &[], "true"),
    ("sharing", &[], "true"),
    ("downloads", &[], "true"),
    ("serving", &[], "true"),
    ("commands", &[], "true"),
    ("copied", &[], "true"),
    ("asked", &[], "true"),
    ("memory", &["short", "always", "never"], "short"),
    ("cores", &["all", "quiet", "focus"], "all"),
    ("parkOnBattery", &[], "false"),
];

/// `*` stands for anything.
pub fn fits(pattern: &str, text: &str) -> bool {
    let mut parts = pattern.split('*');
    let first = parts.next().unwrap_or_default();
    let Some(mut left) = text.strip_prefix(first) else { return false };
    let mut parts: Vec<&str> = parts.collect();
    let Some(last) = parts.pop() else { return left.is_empty() };
    for part in parts {
        let Some(at) = left.find(part) else { return false };
        left = &left[at + part.len()..];
    }
    left.ends_with(last)
}

/// `2G`, `500M`, or bytes.
pub fn bytes(text: &str) -> Option<u64> {
    let text = text.trim().trim_end_matches(['B', 'b']).trim_end_matches('i');
    let (number, unit) = text.split_at(text.find(|c: char| !c.is_ascii_digit() && c != '.').unwrap_or(text.len()));
    let unit = match unit.trim() {
        "" => 1.0,
        "M" | "m" => 1048576.0,
        "G" | "g" => 1073741824.0,
        _ => return None,
    };
    number.parse::<f64>().ok().map(|number| (number * unit) as u64).filter(|&bytes| bytes > 0)
}

pub fn file() -> PathBuf {
    let home = std::env::var("HOME").unwrap_or_default();
    let config =
        std::env::var("XDG_CONFIG_HOME").ok().filter(|dir| !dir.is_empty()).unwrap_or(format!("{home}/.config"));
    PathBuf::from(config).join("reynard/backstage.json")
}

pub fn state() -> PathBuf {
    let home = std::env::var("HOME").unwrap_or_default();
    let state =
        std::env::var("XDG_STATE_HOME").ok().filter(|dir| !dir.is_empty()).unwrap_or(format!("{home}/.local/state"));
    PathBuf::from(state).join("reynard/backstage")
}

impl Settings {
    pub fn read() -> Self {
        let reynard = std::env::var("REYNARD_PATH").unwrap_or("/usr/share/reynard".into());
        let read =
            |file: PathBuf| fs::read_to_string(file).ok().and_then(|text| serde_json::from_str::<Value>(&text).ok());
        let lists = read(PathBuf::from(reynard).join("default/reynard/backstage.json")).unwrap_or_default();
        Self::from(file(), read(file()).unwrap_or_default(), lists)
    }

    /// As they are now. While they can't be read, such as halfway through being written by
    /// an editor, they stay as they were.
    pub fn again(&self) -> Self {
        let new = fs::read_to_string(&self.file).ok().map(|text| serde_json::from_str::<Value>(&text).ok());
        let own = match new {
            Some(Some(Value::Object(own))) => own,
            Some(_) => self.own.clone(),
            None => Map::new(),
        };
        Self { file: self.file.clone(), own, lists: self.lists.clone() }
    }

    pub fn from(file: PathBuf, own: Value, lists: Value) -> Self {
        Self { file, own: if let Value::Object(own) = own { own } else { Map::new() }, lists }
    }

    /// What is set, if it is one of what it can be. A hand can write anything in there.
    pub fn text(&self, name: &str) -> String {
        let Some((_, choices, default)) = KNOWN.iter().find(|(known, ..)| *known == name) else { return String::new() };
        let own = match self.own.get(name) {
            Some(Value::String(text)) => text.clone(),
            Some(value @ (Value::Bool(_) | Value::Number(_))) => value.to_string(),
            _ => String::new(),
        };
        if allowed(choices, default, &own) { own } else { (*default).to_owned() }
    }

    pub fn is(&self, name: &str) -> bool {
        self.text(name) == "true"
    }

    pub fn number(&self, name: &str) -> f64 {
        self.text(name).parse().unwrap_or(0.0)
    }

    pub fn hidden(&self, on_battery: bool) -> Hidden {
        let nothing = Hidden { slow: false, pause: false };
        Hidden::named(&self.text(if on_battery { "battery" } else { "plugged" })).unwrap_or(nothing)
    }

    pub fn parked(&self) -> String {
        self.own.get("parked").and_then(Value::as_str).unwrap_or_default().to_owned()
    }

    /// Whether an app, or a program, is on one of the lists. The user's own come on top, and
    /// one that starts with `!` takes something off.
    pub fn lists(&self, list: &str, name: &str) -> bool {
        let words = |from: Option<&Value>| -> Vec<String> {
            from.and_then(Value::as_array).into_iter().flatten().filter_map(Value::as_str).map(str::to_owned).collect()
        };
        let own = words(self.own.get(list));
        if own.iter().any(|word| word.strip_prefix('!').is_some_and(|word| fits(word, name))) {
            return false;
        }
        own.iter().chain(&words(self.lists.get(list))).any(|word| fits(word, name))
    }

    pub fn rule(&self, class: &str) -> Rule {
        Rule::read(self.own.get("apps").and_then(|apps| apps.get(class)).unwrap_or(&Value::Null))
    }

    pub fn rules(&self) -> BTreeMap<String, Value> {
        let apps = self.own.get("apps").and_then(Value::as_object);
        apps.into_iter().flatten().map(|(class, rule)| (class.clone(), rule.clone())).collect()
    }

    pub fn has_rule(&self, name: &str) -> bool {
        let on = |list: Option<&Value>| {
            list.and_then(Value::as_array)
                .is_some_and(|words| words.iter().filter_map(Value::as_str).any(|w| w.trim_start_matches('!') == name))
        };
        self.own.get("apps").is_some_and(|apps| apps.get(name).is_some()) || on(self.own.get("full"))
    }

    /// What its rule is under: the class of its windows, or its desktop entry when that is
    /// what was chosen while it wasn't running.
    pub fn name_of<'a>(&self, app: &'a App) -> &'a str {
        if !self.has_rule(&app.class) && self.has_rule(&app.id) { &app.id } else { &app.class }
    }

    /// Every app something was said about.
    pub fn ruled(&self) -> BTreeMap<String, Value> {
        let mut out: BTreeMap<String, Value> = BTreeMap::new();
        let full = self.own.get("full").and_then(Value::as_array);
        let full = full.into_iter().flatten().filter_map(Value::as_str).map(|word| word.trim_start_matches('!'));
        for name in self.rules().into_keys().chain(full.map(str::to_owned)) {
            let mut rule = self.rules().get(&name).filter(|rule| rule.is_object()).cloned().unwrap_or(json!({}));
            if rule["hidden"].is_null() && self.lists("full", &name) {
                rule["hidden"] = json!("leave");
            }
            out.insert(name, rule);
        }
        out
    }

    pub fn reset(&mut self, name: &str) -> Result<()> {
        if let Some(full) = self.own.get_mut("full").and_then(Value::as_array_mut) {
            full.retain(|word| word.as_str().is_none_or(|word| word.trim_start_matches('!') != name));
        }
        if let Some(rules) = self.own.get_mut("apps").and_then(Value::as_object_mut) {
            rules.remove(name);
        }
        self.save()
    }

    pub fn all(&self) -> Value {
        let mut out: Map<String, Value> =
            KNOWN.iter().map(|(name, ..)| ((*name).to_owned(), json!(self.text(name)))).collect();
        out.insert("parked".into(), json!(self.parked()));
        out.insert("apps".into(), json!(self.rules()));
        Value::Object(out)
    }

    fn save(&self) -> Result<()> {
        if let Some(folder) = self.file.parent() {
            fs::create_dir_all(folder)?;
        }
        let text = serde_json::to_string_pretty(&Value::Object(self.own.clone()))? + "\n";
        crate::held::write_whole(&self.file, &text)
    }

    pub fn set(&mut self, name: &str, value: &str) -> Result<()> {
        if name == "parked" {
            self.own.insert(name.into(), json!(value));
            return self.save();
        }
        let Some((_, choices, default)) = KNOWN.iter().find(|(known, ..)| *known == name) else {
            bail!("there is no setting {name}; there are {}", KNOWN.map(|(name, ..)| name).join(", "))
        };
        let value = match value {
            "on" if choices.is_empty() => "true",
            "off" if choices.is_empty() => "false",
            value => value,
        };
        if !allowed(choices, default, value) {
            bail!(
                "{name} is {}",
                if choices.is_empty() {
                    "on or off".into()
                } else if is_range(choices) {
                    choices.join(" to ")
                } else {
                    choices.join(", ")
                }
            );
        }
        self.own.insert(name.into(), serde_json::from_str(value).unwrap_or(json!(value)));
        self.save()
    }

    /// Puts an app on one of the lists, or takes it off.
    pub fn list(&mut self, list: &str, class: &str, on: bool) -> Result<()> {
        let mut own: Vec<Value> = self.own.get(list).and_then(Value::as_array).cloned().unwrap_or_default();
        own.retain(|word| word.as_str().is_some_and(|word| word != class && word.strip_prefix('!') != Some(class)));
        self.own.insert(list.into(), json!(own));
        if self.lists(list, class) != on {
            own.push(json!(if on { class.to_owned() } else { format!("!{class}") }));
            self.own.insert(list.into(), json!(own));
        }
        self.save()
    }

    /// Changes one app's rule. What is `none` is taken away.
    pub fn give(&mut self, class: &str, changes: &[(String, String)]) -> Result<()> {
        let rules = self.own.entry("apps").or_insert(json!({}));
        if !rules.is_object() {
            *rules = json!({});
        }
        let mut rule = rules[class].as_object().cloned().unwrap_or_default();
        change(&mut rule, changes)?;
        let rules = rules.as_object_mut().context("the apps can't be read")?;
        if rule.is_empty() {
            rules.remove(class);
        } else {
            rules.insert(class.into(), Value::Object(rule));
        }
        self.save()
    }
}

/// Checks each change before it is made.
pub fn change(rule: &mut Map<String, Value>, changes: &[(String, String)]) -> Result<()> {
    for (what, value) in changes {
        if value == "none" || value == "any" || value == "normal" || value == "default" {
            rule.remove(what);
            continue;
        }
        let good = match what.as_str() {
            "hidden" => Hidden::named(value).is_some(),
            "cores" => value == "fast" || value == "slow" || !crate::cores::parse_list(value).is_empty(),
            "priority" => value == "low" || value == "high",
            "processor" => value.trim_end_matches('%').parse::<u64>().is_ok_and(|percent| (1..=100).contains(&percent)),
            "memory" => bytes(value).is_some(),
            _ => bail!("an app has no {what}"),
        };
        if !good {
            bail!("{value} is no {what} for an app");
        }
        rule.insert(what.clone(), json!(value));
    }
    Ok(())
}

fn is_range(choices: &[&str]) -> bool {
    choices.first().is_some_and(|choice| choice.parse::<f64>().is_ok())
}

fn allowed(choices: &[&str], default: &str, value: &str) -> bool {
    if choices.is_empty() {
        return (value == "true" || value == "false") && !default.is_empty();
    }
    if is_range(choices) {
        let number = |text: &str| text.parse::<f64>().unwrap_or(f64::NAN);
        return number(value) >= number(choices[0]) && number(value) <= number(choices[1]);
    }
    choices.contains(&value)
}

impl Rule {
    pub fn read(value: &Value) -> Self {
        let get = |what: &str| value[what].as_str().map(str::to_owned);
        Self {
            hidden: get("hidden").and_then(|name| Hidden::named(&name)),
            cores: get("cores"),
            priority: get("priority").filter(|priority| priority == "low" || priority == "high"),
            processor: get("processor")
                .and_then(|text| text.trim_end_matches('%').parse().ok())
                .filter(|p| (1..=100).contains(p)),
            memory: get("memory").and_then(|text| bytes(&text)),
        }
    }

    /// What is set in `other` counts, and the rest stays.
    pub fn under(self, other: Self) -> Self {
        Self {
            hidden: other.hidden.or(self.hidden),
            cores: other.cores.or(self.cores),
            priority: other.priority.or(self.priority),
            processor: other.processor.or(self.processor),
            memory: other.memory.or(self.memory),
        }
    }
}

#[cfg(test)]
pub mod tests {
    use super::*;

    pub fn settings(own: Value) -> Settings {
        let lists = serde_json::from_str(include_str!("../../reynard/default/reynard/backstage.json")).unwrap();
        Settings::from("/nowhere/backstage.json".into(), own, lists)
    }

    #[test]
    fn patterns() {
        for (pattern, text, fit) in [
            ("steam", "steam", true),
            ("steam", "steamed", false),
            ("steam_app_*", "steam_app_440", true),
            ("*web.whatsapp.com_*", "chrome-web.whatsapp.com__-Default", true),
            ("a*b*c", "a-b-b-c", true),
            ("a*b*c", "a-c-b", false),
            ("ab*bc", "abc", false),
        ] {
            assert_eq!(fits(pattern, text), fit, "{pattern} on {text}");
        }
    }

    #[test]
    fn nonsense_in_the_file_is_as_if_it_were_not_there() {
        let mine = settings(json!({ "plugged": "explode", "pauseAfter": 900, "learn": "maybe", "battery": 7,
            "apps": { "a": { "processor": "900%", "cores": 5, "memory": "lots", "hidden": "pause" }, "b": 3 } }));
        assert_eq!(mine.text("plugged"), "slow");
        assert_eq!(mine.number("pauseAfter"), 5.0);
        assert!(mine.is("learn"));
        assert_eq!(mine.hidden(true), Hidden { slow: true, pause: true });
        assert_eq!(mine.rule("a"), Rule { hidden: Hidden::named("pause"), ..Rule::default() });
        assert_eq!(mine.rule("b"), Rule::default());
        assert!(settings(json!([1])).is("on"));
    }

    #[test]
    fn the_users_lists_come_on_top() {
        let mine = settings(json!({ "full": ["my.app", "!steam"] }));
        assert!(mine.lists("full", "my.app") && mine.lists("full", "obs") && !mine.lists("full", "steam"));
    }

    #[test]
    fn what_is_set_is_checked_and_kept() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("reynard/backstage.json");
        let mut mine = Settings::from(file.clone(), json!({ "later": [1] }), json!({}));
        mine.set("learn", "off").unwrap();
        mine.set("pauseAfter", "12").unwrap();
        assert!(
            mine.set("pauseAfter", "0").is_err()
                && mine.set("cores", "warp").is_err()
                && mine.set("nothing", "1").is_err()
        );
        mine.give("helium", &[("cores".into(), "slow".into()), ("memory".into(), "2G".into())]).unwrap();
        assert!(mine.give("helium", &[("memory".into(), "-1".into())]).is_err());
        let text = fs::read_to_string(&file).unwrap();
        let again = Settings::from(file, serde_json::from_str(&text).unwrap(), json!({}));
        assert!(!again.is("learn") && again.number("pauseAfter") == 12.0 && text.contains("later"));
        assert_eq!(again.rule("helium").memory, Some(2 << 30));
        mine.give("helium", &[("cores".into(), "any".into()), ("memory".into(), "none".into())]).unwrap();
        assert!(mine.rules().is_empty());
        mine.list("full", "helium", true).unwrap();
        assert!(mine.lists("full", "helium"));
        mine.list("full", "helium", false).unwrap();
        assert!(!mine.lists("full", "helium"));
        assert!(mine.ruled().is_empty());
    }

    #[test]
    fn everything_something_was_said_about() {
        let dir = tempfile::tempdir().unwrap();
        let mut mine = settings(json!({ "full": ["obs", "!steam", "own", 7], "apps": {
            "own": { "hidden": "pause" }, "web": { "cores": "slow" }, "odd": 3 } }));
        mine.file = dir.path().join("backstage.json");
        assert_eq!(
            json!(mine.ruled()),
            json!({ "obs": { "hidden": "leave" }, "steam": {}, "own": { "hidden": "pause" }, "web": { "cores": "slow" }, "odd": {} })
        );
        assert!(["obs", "steam", "own", "web"].iter().all(|name| mine.has_rule(name)) && !mine.has_rule("blender"));
        for name in ["obs", "steam", "own", "web", "odd", "nobody"] {
            mine.reset(name).unwrap();
        }
        assert!(mine.ruled().is_empty() && mine.lists("full", "steam"), "back to what is shipped");
    }
}
