///|
#cfg(target="wasm-gc")
fn cli_process_exit(code : Int) -> Unit = "__moonbit_sys_unstable" "exit"
