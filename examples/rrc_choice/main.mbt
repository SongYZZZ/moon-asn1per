///|
fn main {
  let asn =
    #|NrRrcLite DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  EstablishmentCause ::= ENUMERATED {
    #|    emergency(0),
    #|    highPriorityAccess(1),
    #|    mt-Access(2),
    #|    mo-Signalling(3),
    #|    mo-Data(4),
    #|    ...,
    #|    mps-PriorityAccess(8)
    #|  }
    #|  RrcSetupRequest ::= SEQUENCE {
    #|    ueIdentity BIT STRING (SIZE (39)),
    #|    establishmentCause EstablishmentCause,
    #|    spare BIT STRING (SIZE (1))
    #|  }
    #|  RrcReconfiguration ::= SEQUENCE {
    #|    rrcTransactionId INTEGER (0..3),
    #|    measGapActive BOOLEAN OPTIONAL,
    #|    ...
    #|  }
    #|  UlCcchMessage ::= CHOICE {
    #|    rrcSetupRequest RrcSetupRequest,
    #|    rrcReconfiguration RrcReconfiguration,
    #|    ...,
    #|    rrcResumeRequest INTEGER (0..1048575)
    #|  }
    #|END
  let schema = match @per.parse_asn1_module(asn) {
    Ok(s) => s
    Err(e) => {
      println("schema error: \{e.to_display()}")
      return
    }
  }
  let budget = @per.CodecBudget::default()
  let payloads = [
    "{\"rrcSetupRequest\":{\"ueIdentity\":\"101011001010110010101100101011001010110\",\"establishmentCause\":\"mo-Data\",\"spare\":\"0\"}}",
    "{\"rrcReconfiguration\":{\"rrcTransactionId\":2,\"measGapActive\":true}}", "{\"rrcResumeRequest\":524287}",
  ]
  println("=== Example 3: rrc_choice (5G NR RRC-style extensible CHOICE) ===")
  for i = 0; i < payloads.length(); i = i + 1 {
    let p = payloads[i]
    match
      @per.encode_json_per(
        schema,
        "UlCcchMessage",
        p,
        @per.variant_uper(),
        budget,
      ) {
      Ok(enc) => {
        println(
          "Case \{i + 1}: \{enc.total_bits} bits (\{enc.bytes.length()} bytes) hex=\{@per.bytes_to_hex(enc.bytes)}",
        )
        match
          @per.decode_per_to_json(
            schema,
            "UlCcchMessage",
            enc.bytes,
            @per.variant_uper(),
            budget,
          ) {
          Ok(dec) => println("  decoded: \{dec}")
          Err(e) => println("  decode error: \{e.to_display()}")
        }
      }
      Err(e) => println("encode error: \{e.to_display()}")
    }
  }
}
