//! The processes there are, who started them, and the unit each is in.

use crate::unit;
use std::collections::{BTreeSet, HashMap};
use std::fs;

#[derive(Debug, Clone, Default, PartialEq)]
pub struct Process {
    pub parent: u32,
    pub group: u32,
    /// The terminal it is in, or none.
    pub terminal: i32,
    /// The group of processes in front in that terminal.
    pub in_front: i32,
    pub name: String,
    pub unit: String,
}

#[derive(Debug, Default)]
pub struct Processes(pub HashMap<u32, Process>);

/// The name is in brackets, and may have brackets and spaces itself.
fn parse(stat: &str) -> Option<Process> {
    let (from, to) = (stat.find('(')?, stat.rfind(')')?);
    let mut rest = stat.get(to + 2..)?.split(' ');
    let mut next = |skip: usize| rest.nth(skip)?.parse::<i32>().ok();
    let parent = next(1)? as u32;
    let group = next(0)? as u32;
    let terminal = next(1)?;
    let in_front = next(0)?;
    Some(Process { parent, group, terminal, in_front, name: stat.get(from + 1..to)?.to_owned(), unit: String::new() })
}

impl Processes {
    pub fn read() -> Self {
        let mut all = HashMap::new();
        for entry in fs::read_dir("/proc").into_iter().flatten().flatten() {
            let Some(pid) = entry.file_name().to_str().and_then(|name| name.parse::<u32>().ok()) else { continue };
            let stat =
                fs::read(format!("/proc/{pid}/stat")).ok().map(|text| String::from_utf8_lossy(&text).into_owned());
            if let Some(mut process) = stat.as_deref().and_then(parse) {
                process.unit = unit::of_process(pid).unwrap_or_default();
                all.insert(pid, process);
            }
        }
        Self(all)
    }

    /// Everything a process started, and what that started, with itself.
    pub fn tree(&self, pid: u32) -> BTreeSet<u32> {
        let mut children: HashMap<u32, Vec<u32>> = HashMap::new();
        for (&child, process) in &self.0 {
            children.entry(process.parent).or_default().push(child);
        }
        let (mut out, mut left) = (BTreeSet::new(), vec![pid]);
        while let Some(pid) = left.pop() {
            if self.0.contains_key(&pid) && out.insert(pid) {
                left.extend(children.get(&pid).into_iter().flatten());
            }
        }
        out
    }

    pub fn inside<'a>(&'a self, units: &'a BTreeSet<String>) -> impl Iterator<Item = (u32, &'a Process)> {
        self.0.iter().filter(|(_, process)| units.contains(&process.unit)).map(|(&pid, process)| (pid, process))
    }
}

/// What it was started as: every word of it.
pub fn command(pid: u32) -> Vec<String> {
    let text = fs::read(format!("/proc/{pid}/cmdline")).unwrap_or_default();
    text.split(|&c| c == 0)
        .filter(|word| !word.is_empty())
        .map(|word| String::from_utf8_lossy(word).into_owned())
        .collect()
}

/// Whether one of the files it has open is under any of these.
pub fn has_open(pid: u32, paths: &[&str]) -> bool {
    fs::read_dir(format!("/proc/{pid}/fd")).into_iter().flatten().flatten().any(|entry| {
        let target = fs::read_link(entry.path()).unwrap_or_default();
        target.to_str().is_some_and(|target| paths.iter().any(|path| target.starts_with(path)))
    })
}

#[cfg(test)]
pub mod tests {
    use super::*;
    use crate::dice::seeds;

    pub fn process(parent: u32, name: &str, unit: &str) -> Process {
        Process { parent, name: name.into(), unit: unit.into(), ..Process::default() }
    }

    #[test]
    fn names_with_anything_in_them() {
        let read = parse("42 (a) b (c)) S 7 40 40 34816 41 4194560 1 2 3").unwrap();
        assert_eq!((read.name.as_str(), read.parent, read.group), ("a) b (c)", 7, 40));
        assert_eq!((read.terminal, read.in_front), (34816, 41));
        assert!(parse("42 (cut").is_none());
    }

    #[test]
    fn a_tree_ends_even_where_it_loops() {
        let all = Processes(HashMap::from([
            (1, process(0, "init", "")),
            (2, process(1, "app", "a")),
            (3, process(2, "child", "a")),
            (4, process(3, "grandchild", "b")),
            (5, process(1, "other", "c")),
            (6, process(6, "itself", "c")),
        ]));
        assert_eq!(all.tree(2), BTreeSet::from([2, 3, 4]));
        assert_eq!(all.tree(6), BTreeSet::from([6]));
        assert!(all.tree(99).is_empty());
    }

    #[test]
    fn whatever_a_process_calls_itself() {
        let stat = "4242 (Web Content) S 4000 4242 4000 34816 4242 4194560 1 0 0 0 7 3 0 0 20 0 1 0 100 1000 10";
        assert_eq!(parse(stat).unwrap().terminal, 34816);
        for mut dice in seeds(6000) {
            let name = dice.mangled("tmux: server) S 1 1 (");
            if let Some(process) = parse(&format!("7 ({name}) S 5 6 7 34816 6 0 0")) {
                assert_eq!((process.name, process.parent, process.group), (name, 5, 6));
            }
            let _ = parse(&dice.mangled(stat));
        }
    }
}
