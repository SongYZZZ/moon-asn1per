///|
#cfg(target="js")
extern "js" fn cli_process_exit(code : Int) =
  #| function(code) {
  #|   if (typeof process !== "undefined" && typeof process.exit === "function") {
  #|     process.exit(code);
  #|   }
  #| }
