///|
fn main {
  let asn =
    #|CryptoTelemetry DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  DecimalScore ::= REAL (WITH COMPONENTS { ..., base (10) })
    #|  SignedMetric ::= SEQUENCE {
    #|    algOid OBJECT IDENTIFIER,
    #|    relArc RELATIVE-OID,
    #|    iriPath OID-IRI,
    #|    reading REAL,
    #|    calibration DecimalScore,
    #|    limitHigh REAL DEFAULT PLUS-INFINITY
    #|  }
    #|END
  let schema = match @per.parse_asn1_module(asn) {
    Ok(s) => s
    Err(e) => {
      println("schema error: \{e.to_display()}")
      return
    }
  }
  let payload = "{\"algOid\":\"1.2.840.113549.1.1.11\",\"relArc\":\"8571.3.2\",\"iriPath\":\"/ISO/Member-Body/840/113549\",\"reading\":-3.25,\"calibration\":1.5}"
  let budget = @per.CodecBudget::default()
  println(
    "=== Example 11: real_and_oid (X.691 REAL binary/decimal/special + OID/RELATIVE-OID/IRI) ===",
  )
  match
    @per.encode_json_per(
      schema,
      "SignedMetric",
      payload,
      @per.variant_uper(),
      budget,
    ) {
    Ok(uper_enc) => {
      println(
        "UPER (\{uper_enc.bytes.length()} bytes, \{uper_enc.total_bits} bits): \{@per.bytes_to_hex(uper_enc.bytes)}",
      )
      println(@per.format_trace_table(uper_enc.trace))
      match
        @per.decode_per_to_json(
          schema,
          "SignedMetric",
          uper_enc.bytes,
          @per.variant_uper(),
          budget,
        ) {
        Ok(dec_json) => println("UPER decoded JSON: \{dec_json}")
        Err(e) => println("decode error: \{e.to_display()}")
      }
    }
    Err(e) => println("UPER encode error: \{e.to_display()}")
  }
  match
    @per.encode_json_per(
      schema,
      "SignedMetric",
      payload,
      @per.variant_aper(),
      budget,
    ) {
    Ok(aper_enc) =>
      println(
        "APER (\{aper_enc.bytes.length()} bytes, \{aper_enc.total_bits} bits): \{@per.bytes_to_hex(aper_enc.bytes)}",
      )
    Err(e) => println("APER encode error: \{e.to_display()}")
  }
}
