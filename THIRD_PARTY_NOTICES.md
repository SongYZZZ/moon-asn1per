# Third-Party Notices

`SongYZZZ/moon-asn1per` is a pure MoonBit library with **zero runtime third-party dependencies** beyond the official MoonBit standard library (`moonbitlang/core`, Apache-2.0).

## External Development & Verification Tools

The following third-party software is **not bundled or linked** into `moon-asn1per`, and is used exclusively in optional local/CI differential verification scripts:

- **`asn1tools` (v0.169.0)** — MIT License, Copyright (c) Erik Moqvist (`https://github.com/eerimoq/asn1tools`). Used strictly as an independent external oracle in `scripts/diff_asn1tools.py` to cross-verify UPER and APER wire output byte-for-byte.

## Standards Referenced

- **ITU-T Recommendation X.691 (02/2021) / ISO/IEC 8825-2**: *Information technology — ASN.1 encoding rules: Specification of Packed Encoding Rules (PER)*.
- **ITU-T Recommendation X.680 (02/2021) / ISO/IEC 8824-1**: *Information technology — Abstract Syntax Notation One (ASN.1): Specification of basic notation*.
- **ITU-T Recommendation X.697 (02/2021) / ISO/IEC 8825-8**: *JSON Encoding Rules (JER)* — referenced for canonical JSON mapping conventions.
