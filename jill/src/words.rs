//! The few things Jill understands without her agent: stopping, waiting,
//! carrying on, and a yes or a no to her own question. The agent never decides
//! that the user agreed.

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Heard {
    /// Nothing that means anything, such as a cough or an "um".
    Nothing,
    Stop,
    Wait,
    CarryOn,
    Quieter,
    Louder,
    /// Not the rest of what she is saying, but the job goes on.
    Skip,
    Bye,
    /// Too short to be sure of, while she is busy.
    Unclear,
    Words,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Reply {
    Yes,
    YesToAll,
    No,
    Unclear,
}

const FILLER: &[&str] = &["um", "uh", "hm", "hmm", "mm", "mhm", "er", "ah", "oh", "eh", "huh", "a", "the"];

const STOP: &[&str] = &[
    "stop",
    "stop it",
    "stop that",
    "stop now",
    "stop stop",
    "stop stop stop",
    "please stop",
    "stop please",
    "cancel",
    "cancel that",
    "cancel it",
    "enough",
    "that's enough",
    "shut up",
    "be quiet",
    "abort",
    "no stop",
    "stop talking",
    "never mind",
    "nevermind",
    "forget it",
    "quit it",
    "stop everything",
];
const WAIT: &[&str] = &[
    "pause",
    "wait",
    "wait wait",
    "hold on",
    "hang on",
    "one second",
    "one moment",
    "one sec",
    "just a second",
    "just a moment",
    "wait a second",
    "wait a moment",
    "wait a minute",
    "hold on a second",
    "give me a second",
    "a second",
    "pause that",
    "pause it",
    "not yet",
];
const CARRY_ON: &[&str] = &[
    "continue",
    "go on",
    "carry on",
    "keep going",
    "resume",
    "go ahead",
    "proceed",
    "you can continue",
    "unpause",
    "please continue",
    "nothing",
    "it's nothing",
    "never mind carry on",
    "never mind go on",
];
const QUIETER: &[&str] = &[
    "quieter",
    "be quieter",
    "a bit quieter",
    "a little quieter",
    "not so loud",
    "too loud",
    "you're too loud",
    "lower your voice",
    "speak quieter",
];
const LOUDER: &[&str] = &[
    "louder",
    "be louder",
    "a bit louder",
    "a little louder",
    "speak up",
    "too quiet",
    "you're too quiet",
    "speak louder",
];
const SKIP: &[&str] = &["skip", "skip that", "skip it", "skip this", "i know", "got it", "next"];
const BYE: &[&str] = &[
    "thanks",
    "thank you",
    "thanks a lot",
    "thank you very much",
    "bye",
    "goodbye",
    "bye bye",
    "that's all",
    "that is all",
    "that's it",
    "that will be all",
    "thanks that's all",
    "thank you that's all",
    "we're done",
    "i'm done",
];
const YES: &[&str] = &[
    "yes",
    "yeah",
    "yep",
    "yup",
    "sure",
    "ok",
    "okay",
    "yes please",
    "please do",
    "do it",
    "go ahead",
    "yes go ahead",
    "allow",
    "allow it",
    "yes allow it",
    "allow once",
    "allow this",
    "yes do it",
    "of course",
    "go for it",
    "sure go ahead",
    "ok go ahead",
    "okay go ahead",
    "ok do it",
    "okay do it",
    "sounds good",
    "yes you can",
    "yes yes",
    "yes sure",
    "only this step",
    "just this step",
    "just this once",
    "only this once",
];
const YES_TO_ALL: &[&str] = &[
    "allow this task",
    "allow the task",
    "allow the whole task",
    "yes to all",
    "allow all",
    "allow everything",
    "yes for the task",
    "yes for this task",
    "yes to everything",
    "yes allow this task",
    "the whole task",
];
const NO: &[&str] = &[
    "no",
    "nope",
    "nah",
    "no thanks",
    "no thank you",
    "don't",
    "do not",
    "don't do it",
    "don't do that",
    "no don't",
    "no don't do that",
    "no don't do it",
    "don't allow",
    "don't allow it",
    "do not allow",
    "deny",
    "refuse",
    "no way",
    "not now",
    "leave it",
    "no no",
    "no leave it",
];

/// Lower case words and apostrophes only, without fillers or Jill's name.
fn plain(text: &str) -> String {
    let text = text.to_lowercase().replace('’', "'");
    let words: Vec<&str> = text
        .split(|c: char| !c.is_alphanumeric() && c != '\'')
        .filter(|w| {
            !w.is_empty()
                && !w.ends_with("jill")
                && !["jill", "gill", "jil", "joel", "jail", "hey", "um", "uh", "please"].contains(w)
        })
        .collect();
    words.join(" ")
}

/// Her name after a "thanks" is often heard as something else.
fn thanks(said: &str) -> bool {
    let words = said.split(' ').count();
    said.starts_with("thanks ") && words <= 3 || said.starts_with("thank you ") && words <= 3
}

/// Whether her name was said, as the dictation model spells it on a bad day.
/// "Joe" is somebody else.
pub fn named(text: &str) -> bool {
    let text = text.to_lowercase();
    let mut words = text.split(|c: char| !c.is_alphanumeric());
    // Said quickly, both words are often written as one: "Hejill".
    words.any(|w| {
        w.ends_with("jill") || ["jil", "gill", "gil", "jell", "jail", "joel", "jills", "chill", "heygill"].contains(&w)
    })
}

/// Whether these are her own words, back through the microphone. A stray word
/// may be misheard, so most of them is enough.
pub fn echo(text: &str, hers: &str) -> bool {
    let (said, hers) = (plain(text), plain(hers));
    let hers: Vec<&str> = hers.split(' ').collect();
    let words: Vec<&str> = said.split(' ').collect();
    !said.is_empty() && words.iter().filter(|w| hers.contains(w)).count() * 5 >= words.len() * 4
}

/// What is said to her while she speaks.
pub fn over_her(text: &str, busy: bool) -> Heard {
    let said = plain(text);
    let is = |list: &[&str]| list.iter().any(|l| plain(l) == said);
    if is(SKIP) {
        return Heard::Skip;
    }
    // A "stop" said over her is read as any of these, and "no" means the same.
    // During a job, that would lose more than an answer.
    if !busy && is(&["no", "no no", "nope", "star", "top"]) {
        return Heard::Stop;
    }
    match heard(text, busy) {
        Heard::Words if !busy => heard(text, true),
        other => other,
    }
}

pub fn heard(text: &str, busy: bool) -> Heard {
    let said = plain(text);
    let is = |list: &[&str]| list.iter().any(|l| plain(l) == said);
    if said.split(' ').all(|w| w.chars().count() < 2 || FILLER.contains(&w)) {
        Heard::Nothing
    } else if is(STOP) {
        Heard::Stop
    } else if is(WAIT) {
        Heard::Wait
    } else if is(QUIETER) {
        Heard::Quieter
    } else if is(LOUDER) {
        Heard::Louder
    } else if busy && is(CARRY_ON) {
        Heard::CarryOn
    } else if is(BYE) || thanks(&said) {
        // During a job, "thanks" may be for what she just said.
        if busy { Heard::CarryOn } else { Heard::Bye }
    } else if busy && said.split(' ').count() < 3 {
        Heard::Unclear
    } else {
        Heard::Words
    }
}

/// What an answer to her question means. Only a whole sentence that says yes
/// counts: "yes but not the second one" does not.
pub fn reply(text: &str) -> Reply {
    let said = plain(text);
    let is = |list: &[&str]| list.iter().any(|l| plain(l) == said);
    if is(NO) || is(STOP) {
        Reply::No
    } else if is(YES_TO_ALL) {
        Reply::YesToAll
    } else if is(YES) {
        Reply::Yes
    } else {
        Reply::Unclear
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_a_plain_yes_is_a_yes() {
        for text in ["Yes.", "Yes, go ahead.", "Okay, do it!", "Yes please, Jill", "um, yes"] {
            assert_eq!(reply(text), Reply::Yes, "{text}");
        }
        for text in ["No.", "No, don't do that.", "Don’t", "Stop", "nope"] {
            assert_eq!(reply(text), Reply::No, "{text}");
        }
        assert_eq!(reply("Allow this task."), Reply::YesToAll);
        for text in [
            "",
            "yes but not the second one",
            "yes or no",
            "yesterday",
            "I said no yes",
            "is that ok",
            "what?",
            "not okay",
            "um",
        ] {
            assert_eq!(reply(text), Reply::Unclear, "{text}");
        }
    }

    #[test]
    fn common_words_need_no_agent() {
        assert_eq!(heard("Stop!", true), Heard::Stop);
        assert_eq!(heard("Hey Jill, stop.", false), Heard::Stop);
        assert_eq!(heard("Hejill, stop.", false), Heard::Stop);
        assert_eq!(heard("Hejill.", false), Heard::Nothing);
        assert_eq!(heard("Hold on.", true), Heard::Wait);
        assert_eq!(heard("Go on", true), Heard::CarryOn);
        assert_eq!(heard("Thanks, Jill.", false), Heard::Bye);
        assert_eq!(heard("Thanks, Joe.", false), Heard::Bye);
        assert_eq!(heard("Thank you, now open the browser", false), Heard::Words);
        assert_eq!(heard("Hmm.", true), Heard::Nothing);
        assert_eq!(heard("Star.", true), Heard::Unclear);
        assert_eq!(heard("Stop the music", true), Heard::Words);
        assert_eq!(heard("Weather", false), Heard::Words);
        assert_eq!(heard("A bit quieter, please.", true), Heard::Quieter);
    }

    #[test]
    fn only_her_own_name_wakes_her() {
        assert!(named("Hey Jill.") && named("Hey, Jill, what's the time?") && named("Hey Joel, stop."));
        assert!(named("Hejill Heil") && named("Heyjill, stop."));
        assert!(!named("Hey Joe.") && !named("Hey.") && !named(""));
    }

    #[test]
    fn talking_over_her_is_not_her_own_echo() {
        let hers = "Your three biggest files take fourteen gigabytes. Shall I move the copies to the Trash?";
        assert!(echo("biggest files take fourteen gigabytes", hers));
        assert!(echo("Shall I move the copy to the trash", hers));
        assert!(!echo("No, open the browser", hers));
        assert!(!echo("", hers));
        assert_eq!(over_her("Skip that.", true), Heard::Skip);
        assert_eq!(over_her("Go on.", false), Heard::CarryOn);
        assert_eq!(over_her("Thanks, Jill.", false), Heard::Bye);
        assert_eq!(over_her("Star.", false), Heard::Stop);
        assert_eq!(over_her("No.", true), Heard::Unclear);
        assert_eq!(over_her("What about the other two", false), Heard::Words);
    }
}
