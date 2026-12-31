//! Learning a face: first straight on, then while the head goes once round.

use crate::decide::Stored;
use crate::seen::{Face, Seen, alike};
use serde::{Deserialize, Serialize};

/// The ring's parts, clockwise from the top as the person sees it.
pub const PARTS: usize = 24;
const ENOUGH_PARTS: usize = 18;
const AT_LEAST_PARTS: usize = 12;
const STRAIGHT: usize = 8;
const PATIENCE: u64 = 60_000;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum Hint {
    LookStraight,
    HoldStill,
    TurnSlowly,
    TurnLess,
    MoveCloser,
    MoveIn,
    MoreLight,
    OnePerson,
    OpenEyes,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum Failed {
    TooSlow,
    /// It looks like a photo or a screen.
    Picture,
    /// Another person than the looks already kept.
    Another,
}

#[derive(Clone, Debug, PartialEq)]
pub enum Step {
    /// How the head is turned, to the right and down as the person sees it,
    /// about -1 to 1.
    On {
        hint: Hint,
        turn: [f32; 2],
    },
    Done,
    Failed(Failed),
}

pub struct Enroll<'a> {
    infrared: bool,
    others: &'a [Stored],
    began: Option<u64>,
    pub parts: [bool; PARTS],
    straight: Vec<Face>,
    turned: [Option<Vec<f32>>; PARTS],
    still: Option<[f32; 2]>,
}

impl<'a> Enroll<'a> {
    pub fn new(infrared: bool, others: &'a [Stored]) -> Self {
        Self {
            infrared,
            others,
            began: None,
            parts: [false; PARTS],
            straight: Vec::new(),
            turned: [const { None }; PARTS],
            still: None,
        }
    }

    pub fn see(&mut self, seen: &Seen) -> Step {
        let began = *self.began.get_or_insert(seen.at);
        let filled = self.parts.iter().filter(|p| **p).count();
        if self.straight.len() == STRAIGHT && filled >= ENOUGH_PARTS {
            return Step::Done;
        }
        if seen.at.saturating_sub(began) > PATIENCE {
            return if self.straight.len() == STRAIGHT && filled >= AT_LEAST_PARTS {
                Step::Done
            } else {
                Step::Failed(Failed::TooSlow)
            };
        }
        let on = |hint| Step::On { hint, turn: [0.0; 2] };
        let face = match &seen.face {
            _ if !seen.sane() => return on(Hint::MoveIn),
            _ if self.infrared && seen.light < 3.0 => return on(Hint::HoldStill),
            _ if !self.infrared && seen.light < 25.0 => return on(Hint::MoreLight),
            _ if seen.faces > 1 => return on(Hint::OnePerson),
            None => return on(Hint::MoveIn),
            Some(face) if !face.whole => return on(Hint::MoveIn),
            Some(face) if face.width < 0.14 => return on(Hint::MoveCloser),
            Some(face) => face,
        };
        if self.straight.len() < STRAIGHT { self.straight_on(face) } else { self.round(face) }
    }

    /// Straight on, held still, with the eyes open.
    fn straight_on(&mut self, face: &Face) -> Step {
        let on = |hint| Step::On { hint, turn: [0.0; 2] };
        // The nose is between the eyes, more or less: not a side view.
        if face.pose[0].abs() > 0.18 || !(0.2..0.85).contains(&face.pose[1]) {
            self.straight.clear();
            return on(Hint::LookStraight);
        }
        let near =
            self.still.replace(face.pose).is_some_and(|p| (p[0] - face.pose[0]).hypot(p[1] - face.pose[1]) < 0.06);
        if !near {
            self.straight.clear();
            return on(Hint::HoldStill);
        }
        if face.open.is_none_or(|o| o < 0.1) {
            return on(Hint::OpenEyes);
        }
        if self.straight.first().is_some_and(|f| alike(&f.numbers, &face.numbers) < 0.5) {
            self.straight.clear();
        }
        self.straight.push(face.clone());
        if self.straight.len() == STRAIGHT {
            let live = self.straight.iter().map(|f| f.live.unwrap_or(0.0)).sum::<f32>() / STRAIGHT as f32;
            if !self.infrared && live < 0.85 {
                return Step::Failed(Failed::Picture);
            }
            let same = |look: &Stored| look.faces.iter().take(STRAIGHT).any(|f| alike(f, &face.numbers) >= 0.363);
            if !self.others.is_empty() && !self.others.iter().any(same) {
                return Step::Failed(Failed::Another);
            }
        }
        on(Hint::HoldStill)
    }

    fn round(&mut self, face: &Face) -> Step {
        // The camera sees them from the front, so its right is their left.
        let middle = self.middle();
        let up_or_down = (face.pose[1] - middle[1]) * 1.6;
        let turn = [-(face.pose[0] - middle[0]), if up_or_down < 0.0 { up_or_down * 1.5 } else { up_or_down }];
        let far = turn[0].hypot(turn[1]);
        let hint = if far > 0.75 { Hint::TurnLess } else { Hint::TurnSlowly };
        // Turned, a face is less alike, but another person's is far less still.
        let same = self.straight.iter().map(|f| alike(&f.numbers, &face.numbers)).fold(-1.0, f32::max);
        if (0.12..=0.75).contains(&far) && same >= 0.4 {
            let part = (turn[0].atan2(-turn[1]).rem_euclid(std::f32::consts::TAU) / std::f32::consts::TAU
                * PARTS as f32) as usize
                % PARTS;
            // Only slightly turned ones are kept: they are what is seen later.
            if far < 0.4 && same >= 0.5 {
                self.turned[part].get_or_insert_with(|| face.numbers.clone());
            }
            for near in [part, (part + 1) % PARTS, (part + PARTS - 1) % PARTS] {
                self.parts[near] = true;
            }
        }
        Step::On { hint, turn: turn.map(|t| t.clamp(-1.0, 1.0)) }
    }

    fn middle(&self) -> [f32; 2] {
        [0, 1].map(|i| middle_of(self.straight.iter().map(|f| f.pose[i])))
    }

    /// What is kept: numbers a picture can't be made from again.
    pub fn stored(self, name: &str) -> Stored {
        let pose = self.middle();
        let open = middle_of(self.straight.iter().filter_map(|f| f.open));
        let faces = self.straight.into_iter().map(|f| f.numbers).chain(self.turned.into_iter().flatten()).collect();
        Stored { name: name.into(), faces, open, pose }
    }
}

fn middle_of(all: impl Iterator<Item = f32>) -> f32 {
    let mut all: Vec<f32> = all.collect();
    all.sort_by(f32::total_cmp);
    all.get(all.len() / 2).copied().unwrap_or(0.0)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::seen::made::{person, seen};

    /// The head goes round once every `ms`, after a second straight on.
    fn run(infrared: bool, others: &[Stored], ms: f32, mut frame: impl FnMut(u64, &mut Seen)) -> (Step, u64, Stored) {
        let mut enroll = Enroll::new(infrared, others);
        for n in 0.. {
            let at = n * 66;
            let mut s = seen(at, 1);
            if at > 1000 {
                let (sin, cos) = ((at - 1000) as f32 / ms * std::f32::consts::TAU).sin_cos();
                s.face.as_mut().unwrap().pose = [0.3 * sin, 0.5 + 0.15 * cos];
            }
            frame(at, &mut s);
            match enroll.see(&s) {
                Step::On { .. } => {}
                end => return (end, at, enroll.stored("Usual")),
            }
        }
        unreachable!()
    }

    #[test]
    fn a_turn_of_the_head_is_enough() {
        let (end, at, stored) = run(false, &[], 6000.0, |_, _| {});
        assert_eq!(end, Step::Done);
        assert!((4000..8000).contains(&at), "{at}");
        assert!(stored.faces.len() >= 12 && stored.faces.len() <= STRAIGHT + PARTS);
        assert!((stored.open - 0.3).abs() < 1e-6 && stored.pose == [0.0, 0.5]);
    }

    #[test]
    fn holding_still_forever_gives_up() {
        let (end, at, _) = run(false, &[], 1e12, |_, _| {});
        assert_eq!(end, Step::Failed(Failed::TooSlow));
        assert!(at > 60_000);
    }

    #[test]
    fn a_photo_is_not_learned() {
        assert_eq!(
            run(false, &[], 6000.0, |_, s| s.face.as_mut().unwrap().live = Some(0.3)).0,
            Step::Failed(Failed::Picture)
        );
        assert_eq!(run(true, &[], 6000.0, |_, s| s.face.as_mut().unwrap().live = None).0, Step::Done);
    }

    #[test]
    fn a_second_look_must_be_the_same_person() {
        let of = |who| Stored { faces: vec![person(who, 3, 0.3); 8], ..Stored::default() };
        assert_eq!(run(false, &[of(1)], 6000.0, |_, _| {}).0, Step::Done);
        assert_eq!(run(false, &[of(5)], 6000.0, |_, _| {}).0, Step::Failed(Failed::Another));
    }

    #[test]
    fn somebody_leaning_in_is_not_learned_too() {
        // Another face for the whole second half of the turn: its parts stay empty.
        let (end, _, stored) = run(false, &[], 6000.0, |at, s| {
            if at / 3000 % 2 == 1 {
                s.face.as_mut().unwrap().numbers = person(7, at as usize, 0.3);
            }
        });
        assert!(stored.faces.iter().all(|f| f[1] > 0.5), "{end:?}");
    }

    #[test]
    fn right_and_down_are_as_the_person_sees_them() {
        let mut enroll = Enroll::new(true, &[]);
        for n in 0..12 {
            enroll.see(&seen(n * 66, 1));
        }
        let mut s = seen(1000, 1);
        s.face.as_mut().unwrap().pose = [-0.3, 0.5]; // The nose moves to the picture's left.
        let Step::On { turn, .. } = enroll.see(&s) else { panic!() };
        assert!(turn[0] > 0.29 && turn[1].abs() < 0.01);
        assert!(enroll.parts[6] && !enroll.parts[0] && !enroll.parts[18], "{:?}", enroll.parts);
    }
}
