///|
fn main {
  let asn =
    #|EtsiItsCamLite DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  StationType ::= ENUMERATED {
    #|    unknown(0),
    #|    pedestrian(1),
    #|    cyclist(2),
    #|    passengerCar(5),
    #|    bus(6),
    #|    ...,
    #|    roadSideUnit(15)
    #|  }
    #|  CamHeader ::= SEQUENCE {
    #|    protocolVersion INTEGER (0..255),
    #|    messageId INTEGER (0..255),
    #|    stationId INTEGER (0..4294967295)
    #|  }
    #|  BasicPosition ::= SEQUENCE {
    #|    latitude INTEGER (-900000000..900000001),
    #|    longitude INTEGER (-1800000000..1800000001),
    #|    altitude INTEGER (-100000..800001)
    #|  }
    #|  CamMessage ::= SEQUENCE {
    #|    header CamHeader,
    #|    generationDeltaTime INTEGER (0..65535),
    #|    stationType StationType,
    #|    position BasicPosition,
    #|    speed INTEGER (0..16383),
    #|    heading INTEGER (0..3601),
    #|    driveDirection ENUMERATED { forward(0), backward(1), unavailable(2) },
    #|    ...
    #|  }
    #|END
  let json = "{\"header\":{\"protocolVersion\":2,\"messageId\":2,\"stationId\":90817263},\"generationDeltaTime\":42105,\"stationType\":\"passengerCar\",\"position\":{\"latitude\":312304160,\"longitude\":1214737010,\"altitude\":1250},\"speed\":1850,\"heading\":912,\"driveDirection\":\"forward\"}"
  let schema = match @per.parse_asn1_module(asn) {
    Ok(s) => s
    Err(e) => {
      println("schema error: \{e.to_display()}")
      return
    }
  }
  let budget = @per.CodecBudget::default()
  match
    @per.encode_json_per(
      schema,
      "CamMessage",
      json,
      @per.variant_uper(),
      budget,
    ) {
    Ok(enc) => {
      let json_bytes = json.length()
      let uper_bytes = enc.bytes.length()
      let saved_pct = (json_bytes - uper_bytes) * 100 / json_bytes
      println("=== Example 2: v2x_cam (ETSI ITS CAM-style UPER) ===")
      println("JSON size: \{json_bytes} bytes")
      println(
        "UPER size: \{uper_bytes} bytes (\{enc.total_bits} bits) -> saved ~\{saved_pct}%",
      )
      println("UPER hex : \{@per.bytes_to_hex(enc.bytes)}")
      match
        @per.decode_per_to_json(
          schema,
          "CamMessage",
          enc.bytes,
          @per.variant_uper(),
          budget,
        ) {
        Ok(dec) => println("Round-trip match: \{dec == json}")
        Err(e) => println("decode error: \{e.to_display()}")
      }
    }
    Err(e) => println("encode error: \{e.to_display()}")
  }
}
