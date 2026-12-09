//! ilibx core: the iLib-compatible i18n logic (ported from flutter_ilib).
//!
//! Rules for this crate:
//! - `#![no_std]`: no files, mmap, clock, threads or env. Anything that needs
//!   the OS lives in an entry crate (`ilibx-ffi`, later `ilibx-mcu`).
//! - `alloc` is allowed (String, Vec) for intermediate work.
//! - Locale data comes in as borrowed bytes/views; the core never opens files.
//! - Must not panic across the C ABI; return errors instead.
#![no_std]
#![forbid(unsafe_code)]

extern crate alloc;

/// Version of the ilibx library (the workspace package version).
pub const VERSION: &str = env!("CARGO_PKG_VERSION");

/// Version of iLib JS that the ported logic and data are in sync with
/// (HLD BC04). Update it whenever ilibx is synced to a new iLib release.
pub const ILIB_VERSION: &str = "15.0.0";
