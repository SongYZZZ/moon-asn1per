# Ecosystem Deduplication & Positioning Review (`docs/ECOSYSTEM_REVIEW.md`)

## Dual-Registry Deduplication Audit (2026-12-09 initial, 2026-12-20 re-verified)

Prior to implementation and again on 2026-12-20, both the **Mooncakes registry** (`moon search`) and **GitHub MoonBit repositories** were audited for existing ASN.1 Packed Encoding Rules (ITU-T X.691 / UPER / APER) implementations.

- **Search queries**: `x691`, `x.691`, `uper`, `aper`, `asn1per`, `packed encoding rules`, `asn.1`, `asn1`.
- **X.691 / UPER / APER hits**: **0** on Mooncakes (`0 / 4,353`) and **0** on GitHub.

## Comparison with Nearest Existing MoonBit ASN.1 Neighbors

All existing ASN.1-related MoonBit projects implement **ITU-T X.690 (BER / DER)** byte-aligned Tag-Length-Value (TLV) encoding rather than bit-level constraint-driven **ITU-T X.691 (UPER / APER)**:

| Project | Encoding Family | Granularity | Schema-Driven Bit Compaction | Extensibility (`...` / Open Type) | Relationship to `moon-asn1per` |
|---------|-----------------|-------------|------------------------------|-----------------------------------|--------------------------------|
| `hbYlj/moonldap` | X.690 BER (LDAP subset) | Byte TLV | None | None | Domain-specific LDAP BER codec; no X.691 PER |
| `oilleelssq-wq/MoonBit-PKI` | X.690 DER (X.509/PKI) | Byte TLV | None | None | Certificate/signature DER serialization; no UPER/APER |
| `lindividual/der` | X.690 DER | Byte TLV | None | None | Generic DER encoder/decoder; no `.asn` parser or PER |
| **`SongYZZZ/moon-asn1per`** | **ITU-T X.691 UPER & APER** | **Bit-level (MSB-first)** | **Constrained int, SIZE, `FROM(...)` alphabet, 16K–64K frag** | **Full `...` and `[[ ... ]]` Open Type skipping** | **First pure MoonBit X.691 UPER/APER runtime & toolchain** |

## Summary

`SongYZZZ/moon-asn1per` fills a clear, verified gap in the MoonBit ecosystem by delivering bit-level ITU-T X.691 UPER and APER support tailored for V2X (SAE J2735 / ETSI ITS), telecom (5G NR RRC / S1AP), aviation (CPDLC), and bandwidth-constrained IoT protocols across `native`, `js`, and `wasm-gc`.
