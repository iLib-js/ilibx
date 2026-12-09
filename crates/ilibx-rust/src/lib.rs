//! Rust API of ilibx for Rust apps.
//!
//! This crate only converts values and calls libilibx.so through the C ABI
//! (C function list + safe wrappers that copy strings and free handles).
//! It holds no i18n logic (no defaults, locale resolution or pattern
//! handling), so every app gets the result of the one shared library on the
//! device.
//!
//! `build.rs` links `libilibx.so` dynamically (`ILIBX_LIB_DIR`, or this
//! workspace's target directory for local development).

use core::ffi::c_char;

/// Declarations of the C functions in `libilibx.so` (`include/ilibx.h`).
/// The bodies are in crates/ilibx-ffi; they are found in libilibx.so.1 when
/// the app starts.
mod sys {
    use core::ffi::c_char;

    unsafe extern "C" {
        pub fn ilibx_version(buf: *mut c_char, len: usize) -> i32;
        pub fn ilibx_ilib_version(buf: *mut c_char, len: usize) -> i32;
    }
}

/// ilibx release version of the `libilibx.so` loaded at runtime (for
/// example `"0.1.0"`).
pub fn version() -> String {
    read_string(sys::ilibx_version)
}

/// iLib JS version that the loaded `libilibx.so` is in sync with (for
/// example `"15.0.0"`).
pub fn ilib_version() -> String {
    read_string(sys::ilibx_ilib_version)
}

/// Calls a C function that writes a string into a caller buffer.
fn read_string(f: unsafe extern "C" fn(*mut c_char, usize) -> i32) -> String {
    // 1st call: ask only for the length.
    // SAFETY: NULL with len 0 is allowed.
    let len = unsafe { f(core::ptr::null_mut(), 0) } as usize;

    // 2nd call: write into a buffer of len + 1 bytes (room for the NUL).
    let mut buf = vec![0u8; len + 1];
    // SAFETY: `buf` is valid for `buf.len()` bytes.
    unsafe { f(buf.as_mut_ptr().cast(), buf.len()) };

    buf.truncate(len); // drop the NUL
    String::from_utf8(buf).expect("ilibx returns UTF-8")
}
