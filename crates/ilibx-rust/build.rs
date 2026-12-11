// Link to the shared libilibx.so at runtime (TC04). Never build the core
// into the app.
//
// Search path for libilibx.so at link time:
// - `ILIBX_LIB_DIR` if set (for example a Yocto sysroot or a staged build);
// - otherwise this workspace's target/<profile>/, where `cargo build -p
//   ilibx-ffi` puts it. Build ilibx-ffi first: Cargo does not order the two
//   packages because ilibx-rust has no Cargo dependency on ilibx-ffi.
use std::env;
use std::path::PathBuf;

fn main() {
    println!("cargo:rerun-if-env-changed=ILIBX_LIB_DIR");
    println!("cargo:rerun-if-changed=build.rs");

    let dir = match env::var_os("ILIBX_LIB_DIR") {
        Some(dir) => PathBuf::from(dir),
        None => {
            // OUT_DIR is target/<profile>/build/<pkg>-<hash>/out.
            let out = PathBuf::from(env::var_os("OUT_DIR").expect("OUT_DIR is set by Cargo"));
            out.ancestors()
                .nth(3)
                .expect("OUT_DIR is inside target/<profile>")
                .to_path_buf()
        }
    };
    println!("cargo:rustc-link-search=native={}", dir.display());
    println!("cargo:rustc-link-lib=dylib=ilibx");
}
