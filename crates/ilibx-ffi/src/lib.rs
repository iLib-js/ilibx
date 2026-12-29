//! C ABI of ilibx (`libilibx.so`, header `include/ilibx.h`).
//!
//! Conventions every exported function will follow:
//! - Names start with `ilibx_`; types with `Ilibx`.
//! - Strings in and out are UTF-8.
//! - Results are written into a buffer supplied by the caller. The return
//!   value is the full length the result needs (without the trailing NUL),
//!   or a negative error code.
//! - Objects are handled with `*_new` / use / `*_free`.
//! - No callbacks into the caller.
//! - No panic may cross the boundary.
//! - Existing functions never change; only additions within soname 1.
//!
//! This crate has no OS-specific code. Providing the locale data (on Linux,
//! from the data library `libilibx_data.so`, HLD TC03) and reading the system
//! time zone and the system locale belong in a platform crate
//! (`ilibx-<platform>`, HLD §5.1).
//!
//! The header is generated with:
//! `cbindgen --config cbindgen.toml --crate ilibx-ffi --output include/ilibx.h`

use core::ffi::c_char;

/// Writes the ilibx release version (for example `"0.1.0"`) and a trailing
/// NUL into `buf`.
///
/// Returns the length of the version string without the NUL. Pass
/// `buf = NULL, len = 0` to ask for the length only. When `len` is too
/// small nothing is written (provisional, LLD §6 #12).
///
/// # Safety
/// `buf` must be NULL or valid for writes of `len` bytes.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ilibx_version(buf: *mut c_char, len: usize) -> i32 {
    // SAFETY: forwarded from the caller's contract.
    unsafe { write_str(ilibx_core::VERSION, buf, len) }
}

/// Writes the iLib JS version that ilibx is in sync with (for example
/// `"15.0.0"`, HLD BC04) and a trailing NUL into `buf`.
///
/// Same return value and buffer rules as [`ilibx_version`].
///
/// # Safety
/// `buf` must be NULL or valid for writes of `len` bytes.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn ilibx_ilib_version(buf: *mut c_char, len: usize) -> i32 {
    // SAFETY: forwarded from the caller's contract.
    unsafe { write_str(ilibx_core::ILIB_VERSION, buf, len) }
}

/// Writes `s` and a trailing NUL into `buf` when they fit in `len` bytes,
/// and returns the length of `s` either way.
///
/// # Safety
/// `buf` must be NULL or valid for writes of `len` bytes.
unsafe fn write_str(s: &str, buf: *mut c_char, len: usize) -> i32 {
    if !buf.is_null() && s.len() < len {
        // SAFETY: `buf` is valid for `len` bytes and `s.len() + 1 <= len`.
        unsafe {
            core::ptr::copy_nonoverlapping(s.as_ptr(), buf.cast::<u8>(), s.len());
            *buf.add(s.len()) = 0;
        }
    }
    // Only short fixed strings are passed here, so this cannot overflow.
    s.len() as i32
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Checks one string function: length query, too-small buffer, and a
    /// normal write.
    fn check(f: unsafe extern "C" fn(*mut c_char, usize) -> i32, expected: &str) {
        let n = unsafe { f(core::ptr::null_mut(), 0) };
        assert_eq!(n as usize, expected.len());

        let mut small = [0x7f as c_char; 2];
        let n = unsafe { f(small.as_mut_ptr(), small.len()) };
        assert_eq!(n as usize, expected.len());
        assert_eq!(small, [0x7f; 2], "nothing is written when it does not fit");

        let mut buf = [0 as c_char; 32];
        let n = unsafe { f(buf.as_mut_ptr(), buf.len()) } as usize;
        let bytes: Vec<u8> = buf[..n].iter().map(|&c| c as u8).collect();
        assert_eq!(bytes, expected.as_bytes());
        assert_eq!(buf[n], 0);
    }

    #[test]
    fn version() {
        check(ilibx_version, ilibx_core::VERSION);
    }

    #[test]
    fn ilib_version() {
        check(ilibx_ilib_version, ilibx_core::ILIB_VERSION);
    }
}
