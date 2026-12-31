//! Whether it is them. Only what is seen and what is stored goes in, so every
//! rule here is tested without a camera.

use crate::seen::{Face, Seen, alike};
use serde::{Deserialize, Serialize};
use std::collections::VecDeque;

/// Good frames in a row that open.
const NEEDED: usize = 8;
/// Clear frames in a row of somebody else that end it.
const STRANGERS: usize = 12;
/// Clear frames of somebody else after which giving up counts as a strike.
const SURELY: usize = 4;
/// How sure the photo check must be, on the average of the good frames.
const LIVE: f32 = 0.85;
/// The smallest face, in widths of the picture: about at arm's length and a half.
const NEAR: f32 = 0.085;
/// How far the head may be turned from how it was at setup.
const TURNED: f32 = 0.2;
/// How long it looks, in milliseconds.
pub const PATIENCE: u64 = 10_000;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum Why {
    NotRecognized,
    EyesClosed,
    LookHere,
    TooDark,
    TooFar,
    NoFace,
    MoreThanOne,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Step {
    /// Goes on, with what is in the way.
    Look(Option<Why>),
    Found,
    /// It ends without them. `strike` counts towards the lockout: somebody was
    /// looked at and turned away, and not merely nobody there.
    No {
        why: Why,
        strike: bool,
    },
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct Stored {
    pub name: String,
    pub faces: Vec<Vec<f32>>,
    /// How open their eyes usually are, and how they hold their head.
    pub open: f32,
    pub pose: [f32; 2],
}

pub struct Rules {
    /// How alike a face must be.
    pub alike: f32,
    pub infrared: bool,
}

pub struct Look<'a> {
    rules: Rules,
    looks: &'a [Stored],
    /// The photo check's answers for the good frames in a row.
    good: Vec<Option<f32>>,
    strangers: usize,
    last: Option<([f32; 2], f32)>,
    began: Option<u64>,
    /// What was in the way lately; what was mostly in the way is what is said.
    ways: VecDeque<Option<Why>>,
    turned_away: bool,
    lit: f32,
}

/// The mean of the five stored faces nearest to it, for the look it is most like.
pub fn score(numbers: &[f32], looks: &[Stored]) -> f32 {
    looks
        .iter()
        .map(|look| {
            let mut all: Vec<f32> = look.faces.iter().map(|f| alike(f, numbers)).collect();
            all.sort_by(|a, b| b.total_cmp(a));
            all.truncate(5);
            // Fewer than five is a broken file, not an easier match.
            if all.len() < 5 { -1.0 } else { all.iter().sum::<f32>() / 5.0 }
        })
        .fold(-1.0, f32::max)
}

impl<'a> Look<'a> {
    pub fn new(rules: Rules, looks: &'a [Stored]) -> Self {
        Self {
            rules,
            looks,
            good: Vec::new(),
            strangers: 0,
            last: None,
            began: None,
            ways: VecDeque::new(),
            turned_away: false,
            lit: 0.0,
        }
    }

    pub fn see(&mut self, seen: &Seen) -> Step {
        let began = *self.began.get_or_insert(seen.at);
        if !seen.sane() {
            self.start_over();
            return self.end(seen.at, began, Some(Why::NoFace));
        }
        if self.rules.infrared {
            // The camera's lamp flashes, so every other picture is dark: no news.
            self.lit = (self.lit * 0.97).max(seen.light);
            if seen.light < 3.0 || seen.light < self.lit * 0.45 {
                return self.end(seen.at, began, None);
            }
        }
        let way = match &seen.face {
            _ if seen.light < 12.0 && !self.rules.infrared => Err(Why::TooDark),
            _ if seen.faces > 1 => Err(Why::MoreThanOne),
            None => Err(Why::NoFace),
            Some(face) => self.face(face),
        };
        match way {
            Ok(true) => return Step::Found,
            Ok(false) => {}
            // A blink, or a glance aside, is not somebody else.
            Err(Why::EyesClosed | Why::LookHere) => {}
            Err(Why::NotRecognized) => {
                self.good.clear();
                self.strangers += 1;
                self.turned_away |= self.strangers >= SURELY;
                if self.strangers >= STRANGERS {
                    return Step::No { why: Why::NotRecognized, strike: true };
                }
            }
            Err(_) => self.start_over(),
        }
        self.end(seen.at, began, way.err())
    }

    /// Whether somebody was looked at and turned away. Asked when it is broken
    /// off, or a stranger could try forever by breaking off in time.
    pub fn turned_away(&self) -> bool {
        self.turned_away
    }

    fn start_over(&mut self) {
        self.good.clear();
        self.strangers = 0;
        self.last = None;
    }

    /// Whether that was the last one needed, or what is in the way.
    fn face(&mut self, face: &Face) -> Result<bool, Why> {
        // Another face in the old one's place, or a picture held up, starts over.
        if let Some((at, width)) = self.last.replace((face.at, face.width))
            && (face.at[0] - at[0]).hypot(face.at[1] - at[1]) > width / 3.0
        {
            self.good.clear();
            self.strangers = 0;
        }
        if face.width < NEAR {
            self.good.clear();
            return Err(Why::TooFar);
        }
        if !face.whole {
            self.good.clear();
            return Err(Why::LookHere);
        }
        let turned = |s: &Stored| (face.pose[0] - s.pose[0]).abs() > TURNED;
        if self.looks.iter().all(turned) {
            return Err(Why::LookHere);
        }
        // Whose eyes are narrow is not asked to open them wider than they do.
        let usual = self.looks.iter().map(|s| s.open).fold(f32::MAX, f32::min);
        match face.open {
            None => return Err(Why::LookHere),
            Some(open) if open < (usual * 0.6).clamp(0.09, 0.2) => return Err(Why::EyesClosed),
            _ if !(0.2..=0.8).contains(&face.gaze[0]) => return Err(Why::LookHere),
            _ => {}
        }
        if !(score(&face.numbers, self.looks) >= self.rules.alike) {
            return Err(Why::NotRecognized);
        }
        self.strangers = 0;
        self.good.push(face.live);
        if self.good.len() < NEEDED {
            return Ok(false);
        }
        if self.rules.infrared {
            return Ok(true);
        }
        // The last ones: a check that starts badly may still make up for it.
        let last = &self.good[self.good.len() - NEEDED..];
        let sum: f32 = last.iter().map(|live| live.unwrap_or(0.0)).sum();
        if sum / NEEDED as f32 >= LIVE {
            return Ok(true);
        }
        self.turned_away = true;
        // It looks like them, and like a picture: said as anybody else is.
        if self.good.len() >= NEEDED * 3 { Err(Why::NotRecognized) } else { Ok(false) }
    }

    fn end(&mut self, now: u64, began: u64, way: Option<Why>) -> Step {
        if now.saturating_sub(began) >= PATIENCE {
            let why = if self.turned_away { Why::NotRecognized } else { self.mostly().unwrap_or(Why::NoFace) };
            return Step::No { why, strike: self.turned_away };
        }
        self.ways.push_back(way);
        if self.ways.len() > 10 {
            self.ways.pop_front();
        }
        Step::Look(self.mostly())
    }

    /// What has been in the way for most of the last frames. Turned away is
    /// said only at the end: a single frame is often wrong.
    fn mostly(&self) -> Option<Why> {
        let last = (*self.ways.back()?)?;
        let count = self.ways.iter().filter(|w| **w == Some(last)).count();
        (count >= 6 && last != Why::NotRecognized).then_some(last)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::seen::made::{person, seen};

    fn stored(who: usize) -> Vec<Stored> {
        vec![Stored {
            name: "Usual".into(),
            faces: (0..8).map(|n| person(who, n, 0.3)).collect(),
            open: 0.3,
            pose: [0.0, 0.5],
        }]
    }

    const WEBCAM: Rules = Rules { alike: 0.60, infrared: false };
    const INFRARED: Rules = Rules { alike: 0.55, infrared: true };

    /// Frames 33 ms apart, until it ends.
    fn run(rules: Rules, looks: &[Stored], mut frame: impl FnMut(usize, &mut Seen)) -> (Step, usize, Vec<Option<Why>>) {
        let mut look = Look::new(rules, looks);
        let mut said = Vec::new();
        for n in 0..2000 {
            let mut s = seen(n as u64 * 33, 1);
            frame(n, &mut s);
            match look.see(&s) {
                Step::Look(why) => said.push(why),
                end => return (end, n + 1, said),
            }
        }
        panic!("it never ends");
    }

    fn face(s: &mut Seen) -> &mut Face {
        s.face.as_mut().unwrap()
    }

    #[test]
    fn the_owner_is_found_in_eight_frames() {
        assert_eq!(run(WEBCAM, &stored(1), |_, _| {}), (Step::Found, 8, vec![None; 7]));
        let no_check = run(INFRARED, &stored(1), |_, s| face(s).live = None);
        assert_eq!(no_check.1, 8);
    }

    #[test]
    fn a_stranger_is_turned_away_and_counts() {
        let (end, frames, _) = run(WEBCAM, &stored(2), |_, _| {});
        assert_eq!((end, frames), (Step::No { why: Why::NotRecognized, strike: true }, 12));
    }

    #[test]
    fn a_stranger_between_the_owners_frames_never_gets_in() {
        // Seven of the owner, some of somebody else, over and over.
        for (of, strike) in [(8, false), (11, true)] {
            let (end, _, _) = run(WEBCAM, &stored(1), |n, s| {
                if n % of >= 7 {
                    face(s).numbers = person(9, n, 0.3);
                }
            });
            assert!(matches!(end, Step::No { strike: s, .. } if s == strike), "{end:?}");
        }
    }

    #[test]
    fn two_faces_open_nothing_and_are_no_strike() {
        let (end, _, said) = run(WEBCAM, &stored(1), |_, s| (s.faces, s.face) = (2, None));
        assert_eq!(end, Step::No { why: Why::MoreThanOne, strike: false });
        assert_eq!(said[9], Some(Why::MoreThanOne));
        // Not even for one frame among the good ones.
        assert!(matches!(run(WEBCAM, &stored(1), |n, s| s.faces = 1 + (n % 8 == 7) as usize).0, Step::No { .. }));
    }

    #[test]
    fn a_photo_is_turned_away_on_a_webcam() {
        let (end, _, _) = run(WEBCAM, &stored(1), |_, s| face(s).live = Some(0.4));
        assert_eq!(end, Step::No { why: Why::NotRecognized, strike: true });
        // A webcam whose check says nothing is no better.
        assert!(matches!(run(WEBCAM, &stored(1), |_, s| face(s).live = None).0, Step::No { strike: true, .. }));
    }

    #[test]
    fn a_photo_check_that_starts_badly_is_made_up_for() {
        let (end, frames, _) = run(WEBCAM, &stored(1), |n, s| face(s).live = Some(if n < 6 { 0.3 } else { 0.97 }));
        assert_eq!(end, Step::Found);
        assert!((9..16).contains(&frames), "{frames}");
    }

    #[test]
    fn closed_eyes_never_open_it_but_a_blink_does_no_harm() {
        let (end, _, said) = run(WEBCAM, &stored(1), |_, s| face(s).open = Some(0.05));
        assert_eq!(end, Step::No { why: Why::EyesClosed, strike: false });
        assert_eq!(said[8], Some(Why::EyesClosed));
        let blinks = run(WEBCAM, &stored(1), |n, s| face(s).open = Some(if (3..6).contains(&n) { 0.05 } else { 0.3 }));
        assert_eq!((blinks.0, blinks.1), (Step::Found, 11));
        assert!(matches!(run(WEBCAM, &stored(1), |_, s| face(s).open = None).0, Step::No { why: Why::LookHere, .. }));
        // Narrow eyes are measured by their own usual.
        let mut narrow = stored(1);
        narrow[0].open = 0.17;
        assert_eq!(run(WEBCAM, &narrow, |_, s| face(s).open = Some(0.13)).0, Step::Found);
    }

    #[test]
    fn looking_or_turning_away_waits() {
        assert!(matches!(
            run(WEBCAM, &stored(1), |_, s| face(s).gaze[0] = 0.95).0,
            Step::No { why: Why::LookHere, strike: false }
        ));
        assert!(matches!(
            run(WEBCAM, &stored(1), |_, s| face(s).pose[0] = 0.5).0,
            Step::No { why: Why::LookHere, strike: false }
        ));
        assert_eq!(run(WEBCAM, &stored(1), |n, s| face(s).gaze[0] = if n < 40 { 0.95 } else { 0.5 }).0, Step::Found);
    }

    #[test]
    fn the_dark_and_the_far_are_said_and_are_no_strike() {
        for (why, set) in [
            (Why::TooDark, (|s| s.light = 5.0) as fn(&mut Seen)),
            (Why::TooFar, |s| face(s).width = 0.05),
            (Why::NoFace, |s| *s = Seen { at: s.at, light: 90.0, ..Seen::default() }),
        ] {
            assert_eq!(run(WEBCAM, &stored(1), |_, s| set(s)).0, Step::No { why, strike: false });
        }
    }

    #[test]
    fn a_face_that_jumps_starts_over() {
        // Every fourth frame it is somewhere else: never eight in one place.
        let (end, ..) = run(WEBCAM, &stored(1), |n, s| face(s).at[0] = if n / 4 % 2 == 0 { 0.3 } else { 0.7 });
        assert!(matches!(end, Step::No { .. }));
    }

    #[test]
    fn the_flashing_lamp_of_an_infrared_camera_is_no_news() {
        let (end, frames, _) = run(INFRARED, &stored(1), |n, s| {
            face(s).live = None;
            if n % 2 == 1 {
                *s = Seen { at: s.at, light: 8.0, ..Seen::default() };
            }
        });
        assert_eq!((end, frames), (Step::Found, 15));
    }

    #[test]
    fn nonsense_and_empty_stores_never_open() {
        assert!(matches!(run(WEBCAM, &stored(1), |_, s| face(s).live = Some(f32::NAN)).0, Step::No { .. }));
        assert!(matches!(
            run(WEBCAM, &stored(1), |_, s| face(s).numbers = vec![f32::NAN; crate::NUMBERS]).0,
            Step::No { .. }
        ));
        assert!(matches!(run(WEBCAM, &[], |_, _| {}).0, Step::No { .. }));
        let few = [Stored { faces: vec![person(1, 0, 0.0)], open: 0.3, ..Stored::default() }];
        assert!(matches!(run(WEBCAM, &few, |_, _| {}).0, Step::No { .. }));
    }

    #[test]
    fn ten_thousand_random_visitors_never_open_it() {
        // Whatever comes in, only eight good frames of the owner in a row, with
        // none of another in between, may open.
        let looks = stored(1);
        let mut dice = 7u64;
        let mut roll = |n: u64| {
            dice ^= dice << 13;
            dice ^= dice >> 7;
            dice ^= dice << 17;
            dice % n
        };
        for _ in 0..10_000 {
            let mut look = Look::new(WEBCAM, &looks);
            let mut streak = 0;
            for n in 0..60 {
                let mut s = seen(n * 33, if roll(4) > 0 { 1 } else { 2 });
                s.faces = if roll(30) == 0 { 2 } else { 1 };
                face(&mut s).live = Some(if roll(5) == 0 { 0.1 } else { 0.99 });
                let owner = face(&mut s).numbers[1] > 0.5;
                streak = if owner && s.faces == 1 { streak + 1 } else { 0 };
                match look.see(&s) {
                    Step::Found => assert!(streak >= NEEDED),
                    Step::Look(_) => continue,
                    Step::No { .. } => {}
                }
                break;
            }
        }
    }
}
