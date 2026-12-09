///|
#cfg(target="wasm-gc")
fn cli_process_exit(code : Int32) -> Unit = "__moonbit_sys_unstable" "exit"
