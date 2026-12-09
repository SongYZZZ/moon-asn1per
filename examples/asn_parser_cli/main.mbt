///|
fn main {
  let asn =
    #|CpdlcLite DEFINITIONS AUTOMATIC TAGS ::= BEGIN
    #|  AltitudeFt ::= INTEGER (0..60000)
    #|  Clearance ::= CHOICE {
    #|    climbTo AltitudeFt,
    #|    descendTo AltitudeFt,
    #|    maintain HeadingDeg
    #|  }
    #|  HeadingDeg ::= INTEGER (1..360)
    #|  AtcMsg ::= SEQUENCE {
    #|    msgId INTEGER (0..63),
    #|    clearance Clearance
    #|  }
    #|END
  let json = "{\"msgId\":17,\"clearance\":{\"climbTo\":35000}}"
  println(
    "=== Example 9: asn_parser_cli (ASN.1 module parsing + CLI JSON pipeline) ===",
  )
  println("validate-schema: \{@per.run_cli(["validate-schema", asn])}")
  println(
    "roundtrip UPER : \{@per.run_cli(["roundtrip", "--variant", "uper", asn, "AtcMsg", json])}",
  )
  println(
    "roundtrip APER : \{@per.run_cli(["roundtrip", "--variant", "aper", asn, "AtcMsg", json])}",
  )
}
