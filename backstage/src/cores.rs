//! Which cores the processor has, and which of them are the fast ones.

use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::Path;

/// One core as people count them: two threads of it are one.
#[derive(Debug, Clone, PartialEq)]
pub struct Core {
    /// Its first thread, which is also what it is called.
    pub id: u32,
    pub threads: Vec<u32>,
    pub fast: bool,
}

#[derive(Debug, Clone, Default)]
pub struct Cores {
    pub all: Vec<Core>,
    /// Whether the fast ones are the ones with more cache, as on AMD's X3D.
    pub by_cache: bool,
}

/// How much slower a core has to be to count as a slower kind. Cores of one kind differ
/// by a few percent as well: some are sorted out as better than others.
const SLOWER: f64 = 0.85;

pub fn parse_list(text: &str) -> BTreeSet<u32> {
    let mut out = BTreeSet::new();
    for part in text.trim().split(',').filter(|part| !part.is_empty()) {
        let (from, to) = part.split_once('-').unwrap_or((part, part));
        if let (Ok(from), Ok(to)) = (from.trim().parse::<u32>(), to.trim().parse::<u32>())
            && from <= to
            && to < 4096
        {
            out.extend(from..=to);
        }
    }
    out
}

pub fn write_list(cpus: &BTreeSet<u32>) -> String {
    let mut out: Vec<(u32, u32)> = Vec::new();
    for &cpu in cpus {
        match out.last_mut() {
            Some(last) if last.1 + 1 == cpu => last.1 = cpu,
            _ => out.push((cpu, cpu)),
        }
    }
    out.iter().map(|(a, b)| if a == b { a.to_string() } else { format!("{a}-{b}") }).collect::<Vec<_>>().join(",")
}

fn read(path: impl AsRef<Path>) -> Option<String> {
    fs::read_to_string(path).ok().map(|text| text.trim().to_owned())
}

fn kilobytes(text: &str) -> u64 {
    let (number, unit) = text.split_at(text.find(|c: char| !c.is_ascii_digit()).unwrap_or(text.len()));
    number.parse::<u64>().unwrap_or(0) * if unit.starts_with('M') { 1024 } else { 1 }
}

impl Cores {
    pub fn read() -> Self {
        Self::read_from(Path::new("/sys/devices"))
    }

    pub fn read_from(devices: &Path) -> Self {
        let cpus = devices.join("system/cpu");
        let online = parse_list(&read(cpus.join("online")).unwrap_or_default());
        let mut found: BTreeMap<u32, Vec<u32>> = BTreeMap::new();
        for &cpu in &online {
            let siblings = read(cpus.join(format!("cpu{cpu}/topology/thread_siblings_list")));
            let first = siblings.map(|text| parse_list(&text)).and_then(|s| s.intersection(&online).next().copied());
            found.entry(first.unwrap_or(cpu)).or_default().push(cpu);
        }
        let speed =
            |cpu: u32, file: &str| read(cpus.join(format!("cpu{cpu}/{file}"))).and_then(|v| v.parse::<f64>().ok());
        let cache = |cpu: u32| read(cpus.join(format!("cpu{cpu}/cache/index3/size"))).map_or(0, |v| kilobytes(&v));

        // Intel says which is which.
        let little = read(devices.join("cpu_atom/cpus")).map(|text| parse_list(&text)).unwrap_or_default();
        let (mut by_cache, mut fast) = (false, BTreeSet::new());
        if !little.is_empty() {
            fast.extend(found.keys().filter(|cpu| !little.contains(cpu)));
        } else {
            for file in ["cpu_capacity", "acpi_cppc/highest_perf", "cpufreq/cpuinfo_max_freq"] {
                let speeds: BTreeMap<u32, f64> =
                    found.keys().filter_map(|&cpu| Some((cpu, speed(cpu, file)?))).collect();
                let best = speeds.values().copied().fold(0.0, f64::max);
                if speeds.len() == found.len() && speeds.values().any(|&s| s < best * SLOWER) {
                    fast.extend(speeds.iter().filter(|(_, s)| **s >= best * SLOWER).map(|(cpu, _)| *cpu));
                    break;
                }
            }
            let most = found.keys().map(|&cpu| cache(cpu)).max().unwrap_or(0);
            if fast.is_empty() && found.keys().any(|&cpu| cache(cpu) * 2 < most) {
                by_cache = true;
                fast.extend(found.keys().filter(|&&cpu| cache(cpu) == most));
            }
        }
        let one_kind = fast.is_empty() || fast.len() == found.len();
        let all = found.into_iter().map(|(id, threads)| Core { id, threads, fast: one_kind || fast.contains(&id) });
        Self { all: all.collect(), by_cache: by_cache && !one_kind }
    }

    /// Whether some are slower than others.
    pub fn mixed(&self) -> bool {
        self.all.iter().any(|core| !core.fast)
    }

    pub fn threads(&self, which: impl Fn(&Core) -> bool) -> BTreeSet<u32> {
        self.all.iter().filter(|core| which(core)).flat_map(|core| core.threads.iter().copied()).collect()
    }

    /// `fast`, `slow`, or a list of threads, as whole cores.
    pub fn named(&self, what: &str) -> Option<BTreeSet<u32>> {
        match what {
            "any" | "all" => Some(self.threads(|_| true)),
            "fast" => Some(self.threads(|core| core.fast)),
            "slow" => Some(self.threads(|core| !core.fast || !self.mixed())),
            list => {
                let wanted = parse_list(list);
                let cpus = self.threads(|core| core.threads.iter().any(|cpu| wanted.contains(cpu)));
                (!cpus.is_empty()).then_some(cpus)
            }
        }
    }
}

#[cfg(test)]
pub mod tests {
    use super::*;

    /// A made-up processor: for each thread its core, and what else is known of it.
    fn machine(threads: &[u32], files: &[(&str, Vec<String>)], atom: Option<&str>) -> Cores {
        let dir = tempfile::tempdir().unwrap();
        let cpus = dir.path().join("system/cpu");
        for (cpu, core) in threads.iter().enumerate() {
            let own = cpus.join(format!("cpu{cpu}"));
            fs::create_dir_all(own.join("topology")).unwrap();
            let siblings: Vec<String> =
                (0..threads.len()).filter(|&other| threads[other] == *core).map(|other| other.to_string()).collect();
            fs::write(own.join("topology/thread_siblings_list"), siblings.join(",")).unwrap();
            for (file, values) in files {
                fs::create_dir_all(own.join(file).parent().unwrap()).unwrap();
                fs::write(own.join(file), &values[cpu]).unwrap();
            }
        }
        fs::write(cpus.join("online"), format!("0-{}\n", threads.len() - 1)).unwrap();
        if let Some(atom) = atom {
            fs::create_dir_all(dir.path().join("cpu_atom")).unwrap();
            fs::write(dir.path().join("cpu_atom/cpus"), atom).unwrap();
        }
        Cores::read_from(dir.path())
    }

    pub fn hybrid() -> Cores {
        machine(&[0, 0, 1, 1, 2, 3, 4, 5], &[], Some("4-7"))
    }

    #[test]
    fn lists() {
        assert_eq!(write_list(&parse_list("0-3,8,10-11\n")), "0-3,8,10-11");
        assert!(parse_list("").is_empty());
        assert!(parse_list("x,5-2,99999999").is_empty());
    }

    #[test]
    fn intel_says_which_are_slower() {
        let cores = hybrid();
        assert_eq!(cores.all.len(), 6);
        assert!(cores.mixed());
        assert_eq!(write_list(&cores.named("fast").unwrap()), "0-3");
        assert_eq!(write_list(&cores.named("slow").unwrap()), "4-7");
        // A thread stands for its whole core.
        assert_eq!(write_list(&cores.named("1,5").unwrap()), "0-1,5");
        assert_eq!(cores.named("77"), None);
    }

    #[test]
    fn cores_of_one_kind_differ_a_little() {
        let speeds = ["5450000", "5400000", "5100000", "5250000"].map(String::from).to_vec();
        let cores = machine(&[0, 1, 2, 3], &[("cpufreq/cpuinfo_max_freq", speeds)], None);
        assert!(!cores.mixed());
        assert_eq!(cores.named("slow"), cores.named("fast"));
    }

    #[test]
    fn compact_cores_are_slower() {
        let speeds = ["5100000", "5000000", "3300000", "3300000"].map(String::from).to_vec();
        let cores = machine(&[0, 1, 2, 3], &[("cpufreq/cpuinfo_max_freq", speeds)], None);
        assert_eq!(write_list(&cores.named("slow").unwrap()), "2-3");
        assert!(!cores.by_cache);
    }

    #[test]
    fn more_cache_counts_as_fast() {
        let cache = ["98304K", "98304K", "32768K", "32768K"].map(String::from).to_vec();
        let cores = machine(&[0, 1, 2, 3], &[("cache/index3/size", cache)], None);
        assert_eq!(write_list(&cores.named("fast").unwrap()), "0-1");
        assert!(cores.by_cache);
    }
}
