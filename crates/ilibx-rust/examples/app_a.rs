//! Sharing PoC app (HLD §7 #19). `scripts/poc-check-sharing.sh` runs
//! `app_a` and `app_b` side by side and checks that both use the same
//! `libilibx.so.1`.
//!
//! Usage: `app_a [SECONDS]`. Prints the ilibx version, then stays alive for
//! SECONDS (default: until Enter / Ctrl-D) so its mappings can be inspected.

fn main() {
    let version = ilibx_rust::version();
    let ilib_version = ilibx_rust::ilib_version();
    println!(
        "app_a pid={} ilibx={version} ilib={ilib_version}",
        std::process::id()
    );
    println!("ready");

    // Only for the sharing check (scripts/poc-check-sharing.sh); a real app
    // does not need this. Keeps the process alive so the script can inspect
    // its /proc/<pid>/maps while both apps are running.
    match std::env::args().nth(1) {
        // `app SECONDS`: wait N seconds (the script; no keyboard there).
        Some(secs) => {
            let secs: u64 = secs.parse().expect("SECONDS must be a number");
            std::thread::sleep(std::time::Duration::from_secs(secs));
        }
        // `app`: wait for Enter (running by hand).
        None => {
            let mut line = String::new();
            let _ = std::io::stdin().read_line(&mut line);
        }
    }
}
