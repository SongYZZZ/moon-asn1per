///|
fn main {
  let asn =
    #|DirectoryRecord DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  Envelope { Payload } ::= SEQUENCE {
    #|    seqNo INTEGER (0..255),
    #|    body Payload
    #|  }
    #|  Permissions ::= BIT STRING { read(0), write(1), exec(2), admin(3) }
    #|  Profile ::= SET {
    #|    active [2] BOOLEAN,
    #|    code [0] INTEGER (0..15),
    #|    title [1] BMPString (SIZE (1..8)),
    #|    badge [3] UniversalString (SIZE (1..4)) OPTIONAL,
    #|    perms [4] Permissions,
    #|    tags [5] SET (SIZE (1..6)) OF INTEGER (0..15),
    #|    issuedAt [6] GeneralizedTime,
    #|    validOn [7] DATE-TIME
    #|  }
    #|  RecordFrame ::= Envelope { Profile }
    #|END
  let schema = match @per.parse_asn1_module(asn) {
    Ok(s) => s
    Err(e) => {
      println("schema error: \{e.to_display()}")
      return
    }
  }
  let payload = "{\"seqNo\":7,\"body\":{\"active\":true,\"code\":9,\"title\":\"终端A\",\"badge\":\"🚀OK\",\"perms\":[\"read\",\"exec\"],\"tags\":[12,3,9],\"issuedAt\":\"20261211063000Z\",\"validOn\":\"2026-12-11T06:30:00\"}}"
  let budget = @per.CodecBudget::default()
  println(
    "=== Example 12: set_and_strings (SET tag sort, Canonical SET OF, BMP/UniversalString, Time & Parameterized Type) ===",
  )
  match
    @per.encode_json_per(
      schema,
      "RecordFrame",
      payload,
      @per.variant_uper(),
      budget,
    ) {
    Ok(basic_res) =>
      println(
        "Basic UPER (\{basic_res.bytes.length()}B, \{basic_res.total_bits}b): \{@per.bytes_to_hex(basic_res.bytes)}",
      )
    Err(e) => println("Basic UPER error: \{e.to_display()}")
  }
  match
    @per.encode_json_per(
      schema,
      "RecordFrame",
      payload,
      @per.variant_cuper(),
      budget,
    ) {
    Ok(canon_res) => {
      println(
        "Canonical UPER (\{canon_res.bytes.length()}B, \{canon_res.total_bits}b): \{@per.bytes_to_hex(canon_res.bytes)}",
      )
      match
        @per.decode_per_to_json(
          schema,
          "RecordFrame",
          canon_res.bytes,
          @per.variant_cuper(),
          budget,
        ) {
        Ok(dec_json) =>
          println("Decoded Canonical JSON (tags sorted): \{dec_json}")
        Err(e) => println("Canonical decode error: \{e.to_display()}")
      }
    }
    Err(e) => println("Canonical UPER error: \{e.to_display()}")
  }
}
