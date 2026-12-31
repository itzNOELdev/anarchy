use super::*;
use crate::seen::made::seen;
use std::cell::{Cell, RefCell};
use std::io::BufRead;
use std::sync::Arc;

const OWNER: Peer = Peer { uid: 1000, pid: 1 };
const ROOT: Peer = Peer { uid: 0, pid: 1 };
const PASSWORD: &str = "carrots";
const LOGIN: &str = "auth include ours\nauth include system-auth\naccount include ours\naccount include system-auth\n";

/// What the made-up scanner sends for each look, given the frame's number.
type Film = Arc<dyn Fn(u64) -> Option<Scanned> + Send + Sync>;

struct Made {
    _dir: tempfile::TempDir,
    place: Place,
    now: Cell<u64>,
    here: Cell<Result<(), Not>>,
    film: RefCell<Film>,
    camera: RefCell<Camera>,
    looks: Cell<u32>,
    broken_seal: Cell<bool>,
    opens: Cell<bool>,
}

fn camera(id: &str, infrared: bool) -> Camera {
    Camera { node: "/dev/video0".into(), name: "Camera".into(), id: id.into(), infrared }
}

/// Somebody at the camera, turning their head as setup asks.
fn person(who: usize) -> Film {
    Arc::new(move |n| {
        let at = n * 66;
        let mut s = seen(at, who);
        if at > 1000 {
            let (sin, cos) = ((at - 1000) as f32 / 6000.0 * std::f32::consts::TAU).sin_cos();
            s.face.as_mut().unwrap().pose = [0.15 * sin, 0.5 + 0.12 * cos];
        }
        Some(Scanned::Saw(s))
    })
}

impl Made {
    fn new() -> Self {
        let dir = tempfile::tempdir().unwrap();
        let place = Place {
            store: dir.path().join("store"),
            pam: pamfile::Dirs { etc: dir.path().join("etc"), vendor: dir.path().join("usr") },
        };
        for d in [&place.store, &place.pam.etc, &place.pam.vendor] {
            fs::create_dir(d).unwrap();
        }
        for (at, name, ours) in [
            (&place.pam.etc, "sudo", "reynard-sudo"),
            (&place.pam.etc, "greetd", "reynard-login"),
            (&place.pam.vendor, "polkit-1", "reynard-polkit"),
        ] {
            fs::write(at.join(name), LOGIN.replace("ours", ours)).unwrap();
        }
        Self {
            _dir: dir,
            place,
            now: Cell::new(1_800_000_000),
            here: Cell::new(Ok(())),
            film: RefCell::new(person(1)),
            camera: RefCell::new(camera("one", false)),
            looks: Cell::new(0),
            broken_seal: Cell::new(false),
            opens: Cell::new(true),
        }
    }

    fn all(&self, peer: Peer, line: &str) -> Vec<Tell> {
        let (mut client, server) = UnixStream::pair().unwrap();
        client.write_all(line.as_bytes()).unwrap();
        client.write_all(b"\n").unwrap();
        Broker { place: &self.place, outside: self }.serve(server, peer).unwrap();
        BufReader::new(client).lines().map(|l| serde_json::from_str(&l.unwrap()).unwrap()).collect()
    }

    fn ask(&self, peer: Peer, line: &str) -> Tell {
        self.all(peer, line).pop().unwrap()
    }

    fn set_up(self) -> Self {
        assert_eq!(self.ask(OWNER, r#"{"do":"learn","name":"Usual","add":false,"password":"carrots"}"#), Tell::Learned);
        self
    }

    fn film(&self, film: Film) {
        *self.film.borrow_mut() = film;
    }

    fn unlock(&self) -> Tell {
        self.ask(OWNER, r#"{"do":"look","for":"lock"}"#)
    }

    fn switch(&self, name: &str) -> Tell {
        self.ask(OWNER, &format!(r#"{{"do":"switch","for":"{name}","on":true,"password":"{PASSWORD}"}}"#))
    }

    fn is(&self) -> Is {
        match self.ask(OWNER, r#"{"do":"state"}"#) {
            Tell::Is(is) => *is,
            other => panic!("{other:?}"),
        }
    }

    fn asks_for_a_face(&self, name: &str) -> bool {
        fs::read_to_string(self.place.pam.etc.join(name)).is_ok_and(|l| l.contains("pam_mask"))
    }
}

impl Outside for Made {
    fn now(&self) -> u64 {
        self.now.get()
    }
    fn uid(&self, user: &str) -> Option<u32> {
        (user == "ferret").then_some(1000)
    }
    fn user(&self, uid: u32) -> Option<String> {
        (uid == 1000).then(|| "ferret".into())
    }
    fn password(&self, user: &str, password: &str) -> bool {
        user == "ferret" && password == PASSWORD
    }
    fn here(&self, _: u32, _: Peer, _: Use) -> Result<(), Not> {
        self.here.get()
    }
    fn scanner(&self) -> Result<UnixStream> {
        let (ours, theirs) = UnixStream::pair()?;
        let (film, camera) = (self.film.borrow().clone(), self.camera.borrow().clone());
        self.looks.set(self.looks.get() + 1);
        std::thread::spawn(move || {
            let mut to = theirs.try_clone().unwrap();
            match wire::read(&mut BufReader::new(theirs)) {
                Ok(Some(Scan::List {})) => drop(write(&mut to, &Scanned::Cameras { cameras: vec![camera] })),
                Ok(Some(Scan::Look { camera: id })) if id == camera.id => {
                    for n in 0.. {
                        let Some(frame) = film(n) else { return };
                        if write(&mut to, &frame).is_err() {
                            return;
                        }
                    }
                }
                Ok(Some(_)) => drop(write(&mut to, &Scanned::Missing)),
                _ => {}
            }
        });
        Ok(ours)
    }
    fn seal(&self, uid: u32, plain: &[u8]) -> Result<(Vec<u8>, bool)> {
        Ok(([&uid.to_le_bytes(), plain].concat(), true))
    }
    fn unseal(&self, uid: u32, sealed: &[u8]) -> Result<Vec<u8>> {
        match sealed.strip_prefix(&uid.to_le_bytes()) {
            Some(plain) if !self.broken_seal.get() => Ok(plain.to_vec()),
            _ => Err(anyhow!("the seal is broken")),
        }
    }
    fn opens(&self, _: &str, user: &str, password: &str) -> bool {
        self.opens.get() && self.password(user, password)
    }
}

const NOT: fn(Not) -> Tell = |why| Tell::Not { why };

#[test]
fn set_up_then_unlock() {
    let made = Made::new().set_up();
    let is = made.is();
    assert!(is.lock && !is.sudo && !is.prompt && !is.login && !is.poker && is.chip);
    assert_eq!(is.looks, ["Usual"]);
    assert_eq!(made.unlock(), Tell::Found);
    // Nobody but root can read what is kept.
    use std::os::unix::fs::MetadataExt;
    for file in ["1000.json", "1000.faces"] {
        assert_eq!(fs::metadata(made.place.store.join(file)).unwrap().mode() & 0o777, 0o600);
    }
}

#[test]
fn nothing_opens_before_it_is_set_up() {
    let made = Made::new();
    for line in [
        r#"{"do":"look","for":"lock"}"#,
        r#"{"do":"look","for":"try"}"#,
        r#"{"do":"ready","for":"lock"}"#,
        r#"{"do":"password","password":"carrots"}"#,
    ] {
        assert_eq!(made.ask(OWNER, line), NOT(Not::Off), "{line}");
    }
    assert_eq!(made.ask(ROOT, r#"{"do":"look","for":"sudo","user":"ferret"}"#), NOT(Not::Off));
    assert_eq!(made.looks.get(), 0, "no camera was started");
}

#[test]
fn a_program_of_the_users_cant_become_root_with_it() {
    let made = Made::new().set_up();
    let looks = made.looks.get();
    for line in [
        r#"{"do":"look","for":"sudo"}"#,
        r#"{"do":"look","for":"sudo","user":"ferret"}"#,
        r#"{"do":"look","for":"login","user":"ferret"}"#,
        r#"{"do":"look","for":"lock","user":"ferret"}"#,
        r#"{"do":"ready","for":"prompt","user":"ferret"}"#,
        r#"{"do":"used","user":"ferret"}"#,
    ] {
        assert_eq!(made.ask(OWNER, line), NOT(Not::Refused), "{line}");
    }
    // Nor root the user's lock screen, which has no business there.
    assert_eq!(made.ask(ROOT, r#"{"do":"look","for":"lock","user":"ferret"}"#), NOT(Not::Refused));
    assert_eq!(made.looks.get(), looks);
}

#[test]
fn strangers_are_locked_out_until_the_password_or_the_time() {
    let made = Made::new().set_up();
    made.film(person(2));
    for _ in 0..3 {
        assert_eq!(made.unlock(), Tell::Unknown { why: decide::Why::NotRecognized });
    }
    made.film(person(1));
    assert_eq!(made.unlock(), NOT(Not::LockedOut), "not even the owner");
    assert_eq!(made.is().locked_for, 300);
    made.now.set(made.now.get() + 299);
    assert_eq!(made.unlock(), NOT(Not::LockedOut));
    made.now.set(made.now.get() + 1);
    assert_eq!(made.unlock(), Tell::Found);
    // And with the password at once.
    made.film(person(2));
    (0..3).for_each(|_| drop(made.unlock()));
    assert_eq!(made.ask(OWNER, r#"{"do":"password","password":"carrot"}"#), NOT(Not::WrongPassword));
    assert_eq!(made.unlock(), NOT(Not::LockedOut));
    assert_eq!(made.ask(OWNER, r#"{"do":"password","password":"carrots"}"#), Tell::Done);
    made.film(person(1));
    assert_eq!(made.unlock(), Tell::Found);
}

#[test]
fn breaking_off_in_time_is_a_strike_too() {
    let made = Made::new().set_up();
    // The scanner dies, or the asker goes, after a stranger was clearly seen.
    made.film(Arc::new(|n| (n < 8).then(|| Scanned::Saw(seen(n * 33, 2)))));
    (0..3).for_each(|_| assert_eq!(made.unlock(), NOT(Not::Broken)));
    assert_eq!(made.unlock(), NOT(Not::LockedOut));
}

#[test]
fn whoever_hangs_up_gets_nothing_and_the_camera_stops() {
    let made = Made::new().set_up();
    let (client, server) = UnixStream::pair().unwrap();
    (&client).write_all(b"{\"do\":\"look\",\"for\":\"lock\"}\n").unwrap();
    drop(client);
    let (sent, got) = std::sync::mpsc::channel();
    made.film(Arc::new(move |n| {
        let _ = sent.send(n);
        Some(Scanned::Saw(Seen { at: n, light: 90.0, ..Seen::default() }))
    }));
    let began = Instant::now();
    Broker { place: &made.place, outside: &made }.serve(server, OWNER).unwrap();
    assert!(began.elapsed() < Duration::from_secs(2));
    made.film(person(1));
    assert!(got.iter().count() > 0, "and the scanner's thread has ended");
}

#[test]
fn a_week_without_the_password_asks_for_it() {
    let made = Made::new().set_up();
    made.now.set(made.now.get() + PASSWORD_EVERY + 1);
    assert_eq!(made.unlock(), NOT(Not::PasswordDue));
    assert!(made.is().password_due);
    assert_eq!(made.ask(ROOT, r#"{"do":"used","user":"ferret"}"#), Tell::Done);
    assert_eq!(made.unlock(), Tell::Found);
    // Setting the clock back a year buys no time.
    made.now.set(made.now.get() - 365 * 24 * 3600);
    assert_eq!(made.unlock(), NOT(Not::PasswordDue));
}

#[test]
fn a_webcam_needs_poker_face_for_more_than_the_lock_screen() {
    let made = Made::new().set_up();
    for name in ["prompt", "sudo", "login"] {
        assert_eq!(made.switch(name), NOT(Not::NeedsPoker));
    }
    assert_eq!(made.ask(OWNER, r#"{"do":"poker","on":true}"#), NOT(Not::WrongPassword));
    assert_eq!(made.ask(OWNER, r#"{"do":"poker","on":true,"password":"no"}"#), NOT(Not::WrongPassword));
    assert!(!made.is().poker);
    assert_eq!(made.ask(OWNER, r#"{"do":"poker","on":true,"password":"carrots"}"#), Tell::Done);
    let is = made.is();
    assert!(is.poker && !is.sudo && !is.prompt && !is.login, "it turns nothing on by itself");
    for (name, file) in [("prompt", "reynard-polkit"), ("sudo", "reynard-sudo"), ("login", "reynard-login")] {
        assert_eq!(made.switch(name), Tell::Done);
        assert!(made.asks_for_a_face(file));
        assert_eq!(made.ask(ROOT, &format!(r#"{{"do":"look","for":"{name}","user":"ferret"}}"#)), Tell::Found);
    }
    // Off takes the three with it, and needs no password.
    assert_eq!(made.ask(OWNER, r#"{"do":"poker","on":false}"#), Tell::Done);
    let is = made.is();
    assert!(!is.poker && !is.sudo && !is.prompt && !is.login && is.lock);
    for (name, file) in [("prompt", "reynard-polkit"), ("sudo", "reynard-sudo"), ("login", "reynard-login")] {
        assert!(!made.asks_for_a_face(file));
        assert_eq!(made.ask(ROOT, &format!(r#"{{"do":"look","for":"{name}","user":"ferret"}}"#)), NOT(Not::Off));
    }
}

#[test]
fn an_infrared_camera_needs_no_poker_face() {
    let made = Made::new();
    *made.camera.borrow_mut() = camera("ir", true);
    let made = made.set_up();
    assert_eq!(made.switch("sudo"), Tell::Done);
    assert_eq!(made.ask(OWNER, r#"{"do":"poker","on":true,"password":"carrots"}"#), NOT(Not::Refused));
    assert_eq!(made.ask(ROOT, r#"{"do":"look","for":"sudo","user":"ferret"}"#), Tell::Found);
}

#[test]
fn switches_need_the_password_only_to_go_on() {
    let made = Made::new().set_up();
    assert_eq!(made.ask(OWNER, r#"{"do":"switch","for":"lock","on":false}"#), Tell::Done);
    assert_eq!(made.unlock(), NOT(Not::Off));
    assert_eq!(made.ask(OWNER, r#"{"do":"switch","for":"lock","on":true}"#), NOT(Not::WrongPassword));
    assert_eq!(made.switch("lock"), Tell::Done);
    assert_eq!(made.unlock(), Tell::Found);
}

#[test]
fn login_lines_that_shut_the_password_out_are_not_kept() {
    let made = Made::new().set_up();
    assert_eq!(made.ask(OWNER, r#"{"do":"poker","on":true,"password":"carrots"}"#), Tell::Done);
    made.opens.set(false);
    assert_eq!(made.switch("sudo"), NOT(Not::Broken));
    assert!(!made.is().sudo && !made.asks_for_a_face("reynard-sudo"));
}

#[test]
fn another_camera_opens_nothing_and_takes_the_permissions() {
    let made = Made::new().set_up();
    made.ask(OWNER, r#"{"do":"poker","on":true,"password":"carrots"}"#);
    made.switch("sudo");
    // The same name in another socket is another camera.
    *made.camera.borrow_mut() = camera("two", false);
    assert_eq!(made.unlock(), NOT(Not::CameraMissing));
    let made = made.set_up();
    let is = made.is();
    assert!(!is.poker && !is.sudo && is.lock && !made.asks_for_a_face("reynard-sudo"));
}

#[test]
fn learning_needs_the_password_and_a_person() {
    let made = Made::new();
    assert_eq!(made.ask(OWNER, r#"{"do":"learn","name":"Me","add":false,"password":"x"}"#), NOT(Not::WrongPassword));
    assert_eq!(made.looks.get(), 0);
    made.film(Arc::new(|n| {
        let mut s = seen(n * 66, 1);
        s.face.as_mut().unwrap().live = Some(0.2);
        Some(Scanned::Saw(s))
    }));
    assert_eq!(
        made.ask(OWNER, r#"{"do":"learn","name":"Me","add":false,"password":"carrots"}"#),
        Tell::NotLearned { why: enroll::Failed::Picture }
    );
    assert!(made.is().looks.is_empty());
    // What was there stays when a new one fails.
    made.film(person(1));
    let made = made.set_up();
    made.film(Arc::new(|_| None));
    assert_eq!(made.ask(OWNER, r#"{"do":"learn","name":"Me","add":false,"password":"carrots"}"#), NOT(Not::Broken));
    made.film(person(1));
    assert_eq!(made.unlock(), Tell::Found);
}

#[test]
fn up_to_three_looks_of_one_person() {
    let made = Made::new().set_up();
    let add =
        |name: &str| made.ask(OWNER, &format!(r#"{{"do":"learn","name":"{name}","add":true,"password":"carrots"}}"#));
    assert_eq!(add("Usual"), NOT(Not::Refused));
    made.film(person(2));
    assert_eq!(add("Friend"), Tell::NotLearned { why: enroll::Failed::Another });
    made.film(person(1));
    assert_eq!((add("Glasses"), add("Hat")), (Tell::Learned, Tell::Learned));
    assert_eq!(add("Scarf"), NOT(Not::TooMany));
    assert_eq!(made.is().looks, ["Usual", "Glasses", "Hat"]);
    for name in ["Usual", "Hat"] {
        assert_eq!(made.ask(OWNER, &format!(r#"{{"do":"forget","name":"{name}"}}"#)), Tell::Done);
    }
    assert_eq!(made.unlock(), Tell::Found);
    assert_eq!(made.ask(OWNER, r#"{"do":"forget","name":"Hat"}"#), NOT(Not::Refused));
    // Without the last one nothing is left at all.
    assert_eq!(made.ask(OWNER, r#"{"do":"forget","name":"Glasses"}"#), Tell::Done);
    assert_eq!(made.unlock(), NOT(Not::Off));
    assert!(!made.place.store.join("1000.faces").exists() && !made.place.store.join("1000.json").exists());
}

#[test]
fn not_here_and_a_busy_camera_go_straight_to_the_password() {
    let made = Made::new().set_up();
    let looks = made.looks.get();
    for why in [Not::NotHere, Not::LidClosed] {
        made.here.set(Err(why));
        assert_eq!(made.unlock(), NOT(why));
    }
    assert_eq!(made.looks.get(), looks);
    made.here.set(Ok(()));
    made.film(Arc::new(|_| Some(Scanned::Busy)));
    assert_eq!(made.unlock(), NOT(Not::CameraBusy));
    assert_eq!(made.is().locked_for, 0);
}

#[test]
fn broken_files_open_nothing() {
    let made = Made::new().set_up();
    made.broken_seal.set(true);
    assert_eq!(made.unlock(), NOT(Not::Broken));
    made.broken_seal.set(false);
    let json = made.place.store.join("1000.json");
    let good = fs::read(&json).unwrap();
    for bad in ["", "{", r#"{"looks":3}"#] {
        fs::write(&json, bad).unwrap();
        assert_eq!(made.unlock(), NOT(Not::Broken), "{bad:?}");
    }
    // Removing everything is the way out.
    assert_eq!(made.ask(OWNER, r#"{"do":"forget"}"#), Tell::Done);
    assert_eq!(made.unlock(), NOT(Not::Off));
    fs::write(&json, good).unwrap();
    assert_eq!(made.unlock(), NOT(Not::Broken), "looks without their faces");
    // Another user's faces under this one's name.
    fs::write(made.place.store.join("1000.faces"), [&1001u32.to_le_bytes()[..], b"[]"].concat()).unwrap();
    assert_eq!(made.unlock(), NOT(Not::Broken));
}

#[test]
fn ten_at_once_are_one_after_another() {
    let made = Made::new().set_up();
    let held = Broker { place: &made.place, outside: &made }.hold(1000).unwrap();
    assert_eq!(made.unlock(), NOT(Not::Busy));
    drop(held);
    assert_eq!(made.unlock(), Tell::Found);
}

#[test]
fn a_stranger_who_tries_everything_never_gets_in() {
    // Random questions, good and odd, from a program of the user's while a
    // stranger is at the camera. Whatever it answers, it is never "found", and
    // nothing that needs the password turns on.
    let made = Made::new().set_up();
    made.film(person(2));
    let lines = [
        r#"{"do":"look","for":"lock"}"#,
        r#"{"do":"look","for":"try"}"#,
        r#"{"do":"look","for":"sudo","user":"ferret"}"#,
        r#"{"do":"switch","for":"sudo","on":true}"#,
        r#"{"do":"switch","for":"sudo","on":true,"password":""}"#,
        r#"{"do":"switch","for":"try","on":true,"password":"carrot"}"#,
        r#"{"do":"poker","on":true,"password":"carro\u0000ts"}"#,
        r#"{"do":"poker","on":false}"#,
        r#"{"do":"password","password":"carrots "}"#,
        r#"{"do":"used","user":"ferret"}"#,
        r#"{"do":"learn","name":"","add":true,"password":""}"#,
        r#"{"do":"forget","name":"Nobody"}"#,
        r#"{"do":"open"}"#,
        "]]]]",
        "",
    ];
    let mut dice = 99u64;
    for _ in 0..400 {
        dice = dice.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        let line = lines[(dice >> 33) as usize % lines.len()];
        let said = made.ask(OWNER, line);
        assert!(!matches!(said, Tell::Found | Tell::Learned), "{line}");
        made.now.set(made.now.get() + (dice >> 40) % 200);
    }
    let is = made.is();
    assert!(!is.sudo && !is.prompt && !is.login && !is.poker);
    assert!(!made.asks_for_a_face("reynard-sudo"));
}
