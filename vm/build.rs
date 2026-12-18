//! Builds the page of `lunarsolve --web` into Cargo's output folder, so the program contains it
//! and git holds only its source. This needs Node 22.18 or later.

use std::path::{Path, PathBuf};
use std::process::Command;

fn main() {
    // Only the web server of the program contains the page.
    if std::env::var_os("CARGO_FEATURE_NATIVE").is_none() {
        return;
    }
    let manifest = PathBuf::from(std::env::var("CARGO_MANIFEST_DIR").expect("Cargo sets it"));
    let webui = manifest.join("../webui");
    let output = PathBuf::from(std::env::var("OUT_DIR").expect("Cargo sets it")).join("webui");
    for watched in [
        "src",
        "scripts",
        "package.json",
        "package-lock.json",
        "tsconfig.json",
    ] {
        println!("cargo:rerun-if-changed={}", webui.join(watched).display());
    }
    if !webui.join("node_modules").exists() {
        run_in_folder(&webui, "npm", &["ci", "--no-audit", "--no-fund"]);
    }
    let output_text = output
        .to_str()
        .expect("the build folder has a readable path");
    run_in_folder(&webui, "node", &["scripts/build.ts", output_text]);
}

fn run_in_folder(folder: &Path, program: &str, arguments: &[&str]) {
    let command = format!("{program} {}", arguments.join(" "));
    let status = Command::new(program)
        .args(arguments)
        .current_dir(folder)
        .status();
    match status {
        Ok(status) if status.success() => {}
        Ok(_) => panic!("`{command}` failed in {}", folder.display()),
        Err(error) => {
            panic!("cannot run `{command}`: {error}. The web page needs Node 22.18 or later")
        }
    }
}
