///|
fn main {
  let v1_asn =
    #|FleetV1 DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Beacon ::= SEQUENCE {
    #|    vehicleId INTEGER (0..65535),
    #|    moving BOOLEAN,
    #|    ...
    #|  }
    #|END
  let v2_asn =
    #|FleetV2 DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Beacon ::= SEQUENCE {
    #|    vehicleId INTEGER (0..65535),
    #|    moving BOOLEAN,
    #|    ...,
    #|    batteryMv INTEGER (0..60000) OPTIONAL,
    #|    [[
    #|      firmware IA5String (SIZE (1..12)),
    #|      faultCode INTEGER (0..255) OPTIONAL
    #|    ]]
    #|  }
    #|END
  let s1 = match @per.parse_asn1_module(v1_asn) {
    Ok(s) => s
    Err(e) => {
      println("v1 schema error: \{e.to_display()}")
      return
    }
  }
  let s2 = match @per.parse_asn1_module(v2_asn) {
    Ok(s) => s
    Err(e) => {
      println("v2 schema error: \{e.to_display()}")
      return
    }
  }
  println(
    "=== Example 6: extensible_open_type (v2 -> v1 forward compatibility) ===",
  )
  match @per.diff_schemas(s1, s2) {
    Ok(rep) => println(rep.to_display())
    Err(e) => println("diff error: \{e.to_display()}")
  }
  let budget = @per.CodecBudget::default()
  let v2_json = "{\"vehicleId\":4096,\"moving\":true,\"batteryMv\":48200,\"firmware\":\"v2.4.1\",\"faultCode\":0}"
  match
    @per.encode_json_per(s2, "Beacon", v2_json, @per.variant_uper(), budget) {
    Ok(enc) => {
      println(
        "v2 encoded (\{enc.bytes.length()} bytes): \{@per.bytes_to_hex(enc.bytes)}",
      )
      match
        @per.decode_per_to_json(
          s2,
          "Beacon",
          enc.bytes,
          @per.variant_uper(),
          budget,
        ) {
        Ok(j2) => println("v2 decoded: \{j2}")
        Err(e) => println("v2 decode error: \{e.to_display()}")
      }
      match
        @per.decode_per_with_trace(
          s1,
          "Beacon",
          enc.bytes,
          @per.variant_uper(),
          budget,
        ) {
        Ok(dec1) => {
          println(
            "v1 decoded (unknown Open Types skipped): \{@per.value_to_json(dec1.value)}",
          )
          println(@per.format_trace_table(dec1.trace))
        }
        Err(e) => println("v1 decode error: \{e.to_display()}")
      }
    }
    Err(e) => println("encode error: \{e.to_display()}")
  }
}
