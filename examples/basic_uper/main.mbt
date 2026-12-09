///|
fn main {
  let asn =
    #|BasicDemo DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Telemetry ::= SEQUENCE {
    #|    deviceId INTEGER (0..1023),
    #|    healthy BOOLEAN,
    #|    tempC INTEGER (-40..125),
    #|    batteryPct INTEGER (0..100) OPTIONAL
    #|  }
    #|END
  let json = "{\"deviceId\":512,\"healthy\":true,\"tempC\":24,\"batteryPct\":87}"
  let schema = match @per.parse_asn1_module(asn) {
    Ok(s) => s
    Err(e) => {
      println("schema error: \{e.to_display()}")
      return
    }
  }
  let budget = @per.CodecBudget::default()
  match
    @per.encode_json_per(schema, "Telemetry", json, @per.variant_uper(), budget) {
    Ok(enc) => {
      println(
        "=== Example 1: basic_uper (moon-asn1per v\{@per.library_version()}) ===",
      )
      println("Input JSON (\{json.length()} bytes): \{json}")
      println(
        "UPER hex (\{enc.bytes.length()} bytes, \{enc.total_bits} bits): \{@per.bytes_to_hex(enc.bytes)}",
      )
      match
        @per.decode_per_to_json(
          schema,
          "Telemetry",
          enc.bytes,
          @per.variant_uper(),
          budget,
        ) {
        Ok(decoded) => println("Decoded JSON: \{decoded}")
        Err(e) => println("decode error: \{e.to_display()}")
      }
    }
    Err(e) => println("encode error: \{e.to_display()}")
  }
}
