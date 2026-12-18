//! lunarsolve: the math language around the VM. Sessions, the page's API and the media the page
//! shows. The program (main.rs) adds the prompt and the web server.
//!
//!   lunarsolve-vm  <-  kernels  <-  plotting, quantum, circuits  <-  this crate
//!
//! `prepare_engine` gives the VM the functions of every crate and the built-in lisp library.

pub mod api;
pub mod media;
pub mod session;

pub use lunarsolve_plotting::{plot, plotting};
pub use lunarsolve_vm::{bytecode, compiler, error, list, loader, machine, native, rational, reader, value};

use std::sync::Once;

use lunarsolve_vm::native::{register_natives, NativeFunction};
use lunarsolve_vm::value::Value;

/// (signal-describe-media media): checks a picture and describes it as text.
static HOST_NATIVES: [NativeFunction; 1] = [NativeFunction {
    name: "signal-describe-media",
    call: |arguments| match arguments {
        [media] => Ok(Value::build_text(&media::Media::read_value(media)?.describe_as_text())),
        _ => Err(format!("signal-describe-media: wrong number of arguments ({})", arguments.len())),
    },
}];

/// Registers every native function and the built-in lisp files. Safe to call many times.
pub fn prepare_engine() {
    static ONCE: Once = Once::new();
    ONCE.call_once(|| {
        for natives in lunarsolve_kernels::list_natives() {
            register_natives(natives);
        }
        register_natives(&lunarsolve_plotting::NATIVES);
        register_natives(&lunarsolve_quantum::NATIVES);
        register_natives(&lunarsolve_circuits::NATIVES);
        register_natives(&HOST_NATIVES);
        lunarsolve_vm::loader::register_built_in_files(lunarsolve_library::find_built_in_file);
    });
}
