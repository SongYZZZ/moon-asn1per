# Standards & Technical References (`docs/REFERENCES.md`)

1. **ITU-T Recommendation X.691 (02/2021) / ISO/IEC 8825-2**: *Information technology — ASN.1 encoding rules: Specification of Packed Encoding Rules (PER)*. Authoritative specification for UPER and APER encoding rules implemented by `moon-asn1per`.
2. **ITU-T Recommendation X.680 (02/2021) / ISO/IEC 8824-1**: *Information technology — Abstract Syntax Notation One (ASN.1): Specification of basic notation*. Reference for module headers, constraints (`SIZE`, `FROM`), `ENUMERATED`, `SEQUENCE`, `CHOICE`, `OPTIONAL`, `DEFAULT`, and extension markers (`...`, `[[ ... ]]`).
3. **ITU-T Recommendation X.697 (02/2021) / ISO/IEC 8825-8**: *Information technology — ASN.1 encoding rules: Specification of JSON Encoding Rules (JER)*. Reference for canonical JSON value representation (`CHOICE` single-key object, `OCTET STRING` hex string).
4. **ETSI EN 302 637-2**: *Intelligent Transport Systems (ITS); Vehicular Communications; Basic Set of Applications; Part 2: Specification of Cooperative Awareness Basic Service (CAM)*. Domain inspiration for synthetic V2X examples and benchmarks.
5. **3GPP TS 38.331**: *NR; Radio Resource Control (RRC) protocol specification*. Domain inspiration for synthetic 5G NR UPER `CHOICE` and `ENUMERATED` examples.
6. **Erik Moqvist, `asn1tools` (v0.169.0)**: `https://github.com/eerimoq/asn1tools` (MIT License). Independent Python reference oracle used in `scripts/diff_asn1tools.py`.
7. **MoonBit Language & Toolchain Documentation**: `https://docs.moonbitlang.com/` (`moonc v0.10.9+6e6c44045`).
