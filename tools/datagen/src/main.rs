//! datagen: converts flutter_ilib `assets/locale` (open source or webOS build)
//! into `locale.bin`. Runs on the build machine only. Converts everything in
//! the input: ilib-assemble has already selected the data and merged the
//! custom data (HLD FR16-1).
//!
//! Planned steps:
//! 1. read every `<locale>.json` in the input directory
//! 2. deduplicate keys and strings
//! 3. group by section, sort keys for direct lookup, write locale.bin
//!    (with a header recording the data source/version)
//!
//! Usage (planned): datagen <assets/locale dir> <output locale.bin>

fn main() {}
