///|
fn main {
  let raw_args = @env.args()
  let args = @per.strip_program_name(raw_args)
  let output = @per.run_cli(args)
  println(output)
  if output.has_prefix("{\"ok\":false") {
    cli_process_exit(1)
  }
}
