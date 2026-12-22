//! One notification, two ways to read its recipient. No mail is sent.
//! From this directory, build and run the field version with
//!     rustc --edition=2021 notice_capture.rs -o /tmp/notice && /tmp/notice
//! Add `--cfg accessor` to read through a method. Repeat both builds with
//! `--cfg release_early` to drop the scratch resource before returning.
//! Only the build with both flags should fail (E0382).

struct Scratch;

impl Drop for Scratch {
    fn drop(&mut self) {
        println!("release scratch");
    }
}

struct Draft {
    recipient: String,
    // Without an explicit drop, only the destructor observes this field.
    #[cfg_attr(not(release_early), allow(dead_code))]
    scratch: Scratch,
}

#[cfg(accessor)]
impl Draft {
    fn recipient(&self) -> &str {
        &self.recipient
    }
}

fn send(recipient: &str) {
    println!("send to {recipient}");
}

fn register() -> impl FnOnce() {
    let draft = Draft {
        recipient: String::from("Jo"),
        scratch: Scratch,
    };

    #[cfg(not(accessor))]
    let callback = move || send(&draft.recipient);
    #[cfg(accessor)]
    let callback = move || send(draft.recipient());

    #[cfg(release_early)]
    drop(draft.scratch);

    callback
}

fn main() {
    let callback = register();
    println!("commit");
    callback();
}
