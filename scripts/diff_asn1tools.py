#!/usr/bin/env python3
"""
External differential oracle test comparing SongYZZZ/moon-asn1per (UPER & APER)
byte-for-byte against Python asn1tools (0.169.0).

For every test case, this script:
  1. Encodes the payload with asn1tools ('uper' or 'per') -> oracle_hex
  2. Encodes the same ASN.1 module + JSON payload with moon-asn1per CLI -> moon_hex
  3. Asserts moon_hex == oracle_hex (exact byte-for-byte match)
  4. Decodes oracle_hex with moon-asn1per CLI -> moon_decoded
  5. Re-encodes moon_decoded with moon-asn1per CLI -> moon_re_hex and verifies moon_re_hex == oracle_hex
  6. Writes full reproducible verification results to docs/interop-results.json
"""

from __future__ import annotations

import json
import os
import platform
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

import asn1tools

ROOT = Path(__file__).resolve().parent.parent


def find_moon_binary() -> str:
    env_bin = os.environ.get("MOON_BIN")
    if env_bin and Path(env_bin).is_file():
        return env_bin
    if platform.system() == "Windows":
        known = Path(r"D:\Moonbit\bin\moon.exe")
        if known.is_file():
            return str(known)
        found = shutil.which("moon.exe")
        if found:
            return found
    found = shutil.which("moon")
    if found:
        return found
    raise RuntimeError("Could not locate moon / moon.exe binary")


def build_native_cli(moon_bin: str) -> list[str]:
    env = os.environ.copy()
    if platform.system() == "Windows" and Path(r"D:\Moonbit").is_dir():
        env.setdefault("MOON_HOME", r"D:\Moonbit")
    res = subprocess.run(
        [moon_bin, "build", "--target", "native", "--release", "cmd/main"],
        cwd=str(ROOT),
        env=env,
        capture_output=True,
        text=True,
    )
    if res.returncode != 0:
        raise RuntimeError(f"moon build failed:\n{res.stdout}\n{res.stderr}")
    exe_name = "main.exe" if platform.system() == "Windows" else "main"
    candidate = ROOT / "_build" / "native" / "release" / "build" / "cmd" / "main" / exe_name
    if candidate.is_file():
        return [str(candidate)]
    return [moon_bin, "run", "--target", "native", "cmd/main", "--"]


def run_moon_cli(cli_cmd: list[str], args: list[str]) -> dict[str, Any]:
    env = os.environ.copy()
    if platform.system() == "Windows" and Path(r"D:\Moonbit").is_dir():
        env.setdefault("MOON_HOME", r"D:\Moonbit")
    res = subprocess.run(
        cli_cmd + args,
        cwd=str(ROOT),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    out = res.stdout.strip()
    if not out:
        raise RuntimeError(f"Empty CLI output (rc={res.returncode}): {res.stderr}")
    last_line = out.splitlines()[-1]
    return json.loads(last_line)


def build_cases() -> list[dict[str, Any]]:
    """Build 40 diverse schemas/payloads, each tested in BOTH UPER and APER (80 differential runs)."""
    bs_16k = bytes([(i * 17 + 3) & 0xFF for i in range(2048)])
    bs_20k = bytes([(i * 17 + 3) & 0xFF for i in range(2500)])
    bs_35k = bytes([(i * 23 + 7) & 0xFF for i in range(4375)])

    base_cases: list[dict[str, Any]] = [
        # 1-2: Primitives
        {
            "id": "bool_true",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BOOLEAN END",
            "root": "B",
            "py_val": True,
            "json_val": True,
        },
        {
            "id": "seq_with_null",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { a BOOLEAN, n NULL, b BOOLEAN } END",
            "root": "S",
            "py_val": {"a": True, "n": None, "b": False},
            "json_val": {"a": True, "n": None, "b": False},
        },
        # 3-9: Integers (single, 1-bit, negative, 255/256/65536/>65536, extensible, unconstrained)
        {
            "id": "int_single_and_bool",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { a INTEGER (42..42), b BOOLEAN } END",
            "root": "S",
            "py_val": {"a": 42, "b": True},
            "json_val": {"a": 42, "b": True},
        },
        {
            "id": "int_negative_range",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { a BOOLEAN, x INTEGER (-900000000..900000001) } END",
            "root": "S",
            "py_val": {"a": True, "x": -123456789},
            "json_val": {"a": True, "x": -123456789},
        },
        {
            "id": "int_aper_alignment_255_256_65536",
            "asn": (
                "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN "
                "S ::= SEQUENCE { p BOOLEAN, a INTEGER (0..254), b INTEGER (0..255), "
                "c INTEGER (0..65535), d INTEGER (0..1000000) } END"
            ),
            "root": "S",
            "py_val": {"p": True, "a": 170, "b": 200, "c": 4660, "d": 74565},
            "json_val": {"p": True, "a": 170, "b": 200, "c": 4660, "d": 74565},
        },
        {
            "id": "int_32bit_unsigned_station_id",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, id INTEGER (0..4294967295) } END",
            "root": "S",
            "py_val": {"f": True, "id": 305419896},
            "json_val": {"f": True, "id": 305419896},
        },
        {
            "id": "int_extensible_in_root",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER (-20..50, ...) END",
            "root": "I",
            "py_val": 17,
            "json_val": 17,
        },
        {
            "id": "int_extensible_out_of_root",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN I ::= INTEGER (-20..50, ...) END",
            "root": "I",
            "py_val": -50000,
            "json_val": -50000,
        },
        {
            "id": "int_unconstrained_mixed_signs",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, a INTEGER, b INTEGER, c INTEGER, d INTEGER } END",
            "root": "S",
            "py_val": {"f": False, "a": 0, "b": -129, "c": 128, "d": 1000000000},
            "json_val": {"f": False, "a": 0, "b": -129, "c": 128, "d": 1000000000},
        },
        # 10-12: ENUMERATED
        {
            "id": "enum_unsorted_root",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= ENUMERATED { hi(100), neg(-5), mid(0) } END",
            "root": "E",
            "py_val": "hi",
            "json_val": "hi",
        },
        {
            "id": "enum_extensible_root",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= ENUMERATED { a(0), b(5), c(10), ..., d(20), e(15) } END",
            "root": "E",
            "py_val": "b",
            "json_val": "b",
        },
        {
            "id": "enum_extensible_ext_item",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN E ::= ENUMERATED { a(0), b(5), c(10), ..., d(20), e(15) } END",
            "root": "E",
            "py_val": "e",
            "json_val": "e",
        },
        # 13-18: BIT STRING (fixed, variable, unbounded, 16K/20K/32K fragmentation!)
        {
            "id": "bitstring_fixed_16_and_17",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, b16 BIT STRING (SIZE (16)), b17 BIT STRING (SIZE (17)) } END",
            "root": "S",
            "py_val": {"f": True, "b16": (b"\xaa\x55", 16), "b17": (b"\xde\xad\x80", 17)},
            "json_val": {"f": True, "b16": "1010101001010101", "b17": "11011110101011011"},
        },
        {
            "id": "bitstring_variable_nonempty",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, v BIT STRING (SIZE (0..16)) } END",
            "root": "S",
            "py_val": {"f": True, "v": (b"\xb3\x60", 11)},
            "json_val": {"f": True, "v": "10110011011"},
        },
        {
            "id": "bitstring_unbounded_short",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, b BIT STRING } END",
            "root": "S",
            "py_val": {"f": True, "b": (b"\x9a\xc0", 10)},
            "json_val": {"f": True, "b": "1001101011"},
        },
        {
            "id": "bitstring_fragmented_16384",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BIT STRING END",
            "root": "B",
            "py_val": (bs_16k, 16384),
            "json_val": {"hex": bs_16k.hex(), "bit_len": 16384},
        },
        {
            "id": "bitstring_fragmented_20000",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, b BIT STRING } END",
            "root": "S",
            "py_val": {"f": True, "b": (bs_20k, 20000)},
            "json_val": {"f": True, "b": {"hex": bs_20k.hex(), "bit_len": 20000}},
        },
        {
            "id": "bitstring_fragmented_35000_32k_chunk",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN B ::= BIT STRING END",
            "root": "B",
            "py_val": (bs_35k, 35000),
            "json_val": {"hex": bs_35k.hex(), "bit_len": 35000},
        },
        # 19-22: OCTET STRING
        {
            "id": "octet_fixed_2_and_3",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, o2 OCTET STRING (SIZE (2)), o3 OCTET STRING (SIZE (3)) } END",
            "root": "S",
            "py_val": {"f": True, "o2": b"\xaa\x55", "o3": b"\x01\x02\x03"},
            "json_val": {"f": True, "o2": "aa55", "o3": "010203"},
        },
        {
            "id": "octet_variable_nonempty",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, v OCTET STRING (SIZE (0..32)) } END",
            "root": "S",
            "py_val": {"f": True, "v": b"\xde\xad\xbe\xef"},
            "json_val": {"f": True, "v": "deadbeef"},
        },
        {
            "id": "octet_extensible_out",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN O ::= OCTET STRING (SIZE (1..3, ...)) END",
            "root": "O",
            "py_val": b"\x01\x02\x03\x04\x05\x06",
            "json_val": "010203040506",
        },
        {
            "id": "octet_unbounded_200_bytes",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, o OCTET STRING } END",
            "root": "S",
            "py_val": {"f": True, "o": bytes([i & 0xFF for i in range(200)])},
            "json_val": {"f": True, "o": bytes([i & 0xFF for i in range(200)]).hex()},
        },
        # 23-28: Character Strings + Permitted Alphabets + UTF8String
        {
            "id": "str_ia5_fixed_var",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, s2 IA5String (SIZE (2)), s3 IA5String (SIZE (3)), v IA5String (SIZE (0..10)) } END",
            "root": "S",
            "py_val": {"f": True, "s2": "AB", "s3": "XYZ", "v": "Hello!"},
            "json_val": {"f": True, "s2": "AB", "s3": "XYZ", "v": "Hello!"},
        },
        {
            "id": "str_visible_and_printable",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { v VisibleString (SIZE (1..8)), p PrintableString (SIZE (1..16)) } END",
            "root": "S",
            "py_val": {"v": "Test~1", "p": "A-Z 09 '()+/:=?"},
            "json_val": {"v": "Test~1", "p": "A-Z 09 '()+/:=?"},
        },
        {
            "id": "str_numeric_align_boundaries",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, n4 NumericString (SIZE (4)), n5 NumericString (SIZE (5)), v NumericString (SIZE (1..4)) } END",
            "root": "S",
            "py_val": {"f": True, "n4": "0123", "n5": " 9876", "v": "42"},
            "json_val": {"f": True, "n4": "0123", "n5": " 9876", "v": "42"},
        },
        {
            "id": "str_from_hex_and_dna",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { h IA5String (FROM (\"0\"..\"9\" | \"A\"..\"F\")) (SIZE (8)), d VisibleString (FROM (\"ACGT\")) (SIZE (6)) } END",
            "root": "S",
            "py_val": {"h": "DEADBEEF", "d": "ACGTCA"},
            "json_val": {"h": "DEADBEEF", "d": "ACGTCA"},
        },
        {
            "id": "str_from_5char_uper_vs_aper",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, code IA5String (FROM (\"ABCDE\")) (SIZE (1..6)) } END",
            "root": "S",
            "py_val": {"f": True, "code": "ECBA"},
            "json_val": {"f": True, "code": "ECBA"},
        },
        {
            "id": "str_utf8_multibyte",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { f BOOLEAN, u UTF8String } END",
            "root": "S",
            "py_val": {"f": True, "u": "MoonBit-X691-中文"},
            "json_val": {"f": True, "u": "MoonBit-X691-中文"},
        },
        # 29-32: SEQUENCE OPTIONAL, DEFAULT, extensions, extension groups
        {
            "id": "seq_optional_default",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { id INTEGER (0..15), opt1 BOOLEAN OPTIONAL, opt2 INTEGER (0..7) OPTIONAL, def1 INTEGER (0..7) DEFAULT 3, def2 BOOLEAN DEFAULT TRUE } END",
            "root": "S",
            "py_val": {"id": 9, "opt2": 6, "def1": 3, "def2": False},
            "json_val": {"id": 9, "opt2": 6, "def1": 3, "def2": False},
        },
        {
            "id": "seq_ext_none_present",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { a BOOLEAN, b INTEGER (0..7), ..., e1 BOOLEAN OPTIONAL } END",
            "root": "S",
            "py_val": {"a": True, "b": 5},
            "json_val": {"a": True, "b": 5},
        },
        {
            "id": "seq_ext_single_additions",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { a BOOLEAN, ..., e1 INTEGER (0..15) OPTIONAL, e2 IA5String (SIZE (1..8)) OPTIONAL, e3 BOOLEAN OPTIONAL } END",
            "root": "S",
            "py_val": {"a": False, "e2": "EXT-OK"},
            "json_val": {"a": False, "e2": "EXT-OK"},
        },
        {
            "id": "seq_ext_group_brackets",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { id INTEGER (0..255), ..., tag BOOLEAN OPTIONAL, [[ x INTEGER (0..1023), y OCTET STRING (SIZE (2)) OPTIONAL ]] } END",
            "root": "S",
            "py_val": {"id": 77, "tag": True, "x": 900, "y": b"\xca\xfe"},
            "json_val": {"id": 77, "tag": True, "x": 900, "y": "cafe"},
        },
        # 33-34: SEQUENCE OF
        {
            "id": "seq_of_fixed_and_var",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN S ::= SEQUENCE { fix SEQUENCE (SIZE (3)) OF BOOLEAN, var SEQUENCE (SIZE (0..8)) OF INTEGER (-10..10) } END",
            "root": "S",
            "py_val": {"fix": [True, False, True], "var": [-10, 0, 7, 10]},
            "json_val": {"fix": [True, False, True], "var": [-10, 0, 7, 10]},
        },
        {
            "id": "seq_of_extensible_out",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN L ::= SEQUENCE (SIZE (1..2, ...)) OF INTEGER (0..7) END",
            "root": "L",
            "py_val": [1, 3, 5, 7],
            "json_val": [1, 3, 5, 7],
        },
        # 35-36: CHOICE root & extensible
        {
            "id": "choice_root",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN C ::= CHOICE { a NULL, b INTEGER (0..31), c IA5String (SIZE (1..8)), ..., d OCTET STRING (SIZE (2)) } END",
            "root": "C",
            "py_val": ("c", "HELLO"),
            "json_val": {"c": "HELLO"},
        },
        {
            "id": "choice_ext_open_type",
            "asn": "M DEFINITIONS AUTOMATIC TAGS ::= BEGIN C ::= CHOICE { a NULL, b INTEGER (0..31), c IA5String (SIZE (1..8)), ..., d OCTET STRING (SIZE (2)) } END",
            "root": "C",
            "py_val": ("d", b"\xbe\xef"),
            "json_val": {"d": "beef"},
        },
        # 37-40: Realistic domain protocols (V2X CAM, 5G NR RRC, S1AP, Aviation CPDLC)
        {
            "id": "domain_v2x_cam",
            "asn": (
                "EtsiCam DEFINITIONS AUTOMATIC TAGS ::= BEGIN "
                "StationType ::= ENUMERATED { unknown(0), pedestrian(1), passengerCar(5), ..., rsu(15) } "
                "Cam ::= SEQUENCE { "
                "  protocolVersion INTEGER (0..255), "
                "  stationId INTEGER (0..4294967295), "
                "  stationType StationType, "
                "  latitude INTEGER (-900000000..900000001), "
                "  longitude INTEGER (-1800000000..1800000001), "
                "  speed INTEGER (0..16383), "
                "  heading INTEGER (0..3601), "
                "  plate IA5String (FROM (\"A\"..\"Z\" | \"0\"..\"9\" | \"-\")) (SIZE (1..10)) OPTIONAL, "
                "  ... "
                "} END"
            ),
            "root": "Cam",
            "py_val": {
                "protocolVersion": 2,
                "stationId": 90817263,
                "stationType": "passengerCar",
                "latitude": 312304160,
                "longitude": 1214737010,
                "speed": 1850,
                "heading": 912,
                "plate": "SH-A12345",
            },
            "json_val": {
                "protocolVersion": 2,
                "stationId": 90817263,
                "stationType": "passengerCar",
                "latitude": 312304160,
                "longitude": 1214737010,
                "speed": 1850,
                "heading": 912,
                "plate": "SH-A12345",
            },
        },
        {
            "id": "domain_5g_rrc",
            "asn": (
                "NrRrc DEFINITIONS AUTOMATIC TAGS ::= BEGIN "
                "Cause ::= ENUMERATED { emergency(0), highPriority(1), mtAccess(2), moData(4), ..., mps(8) } "
                "SetupReq ::= SEQUENCE { ueId BIT STRING (SIZE (39)), cause Cause, spare BIT STRING (SIZE (1)) } "
                "UlCcch ::= CHOICE { setupReq SetupReq, ..., resumeId INTEGER (0..1048575) } "
                "END"
            ),
            "root": "UlCcch",
            "py_val": ("setupReq", {"ueId": (b"\xac\xac\xac\xac\xac", 39), "cause": "moData", "spare": (b"\x00", 1)}),
            "json_val": {
                "setupReq": {
                    "ueId": "101011001010110010101100101011001010110",
                    "cause": "moData",
                    "spare": "0",
                }
            },
        },
        {
            "id": "domain_s1ap_init_ue",
            "asn": (
                "S1apLite DEFINITIONS AUTOMATIC TAGS ::= BEGIN "
                "Cause ::= CHOICE { radioNetwork INTEGER (0..35), transport INTEGER (0..1), nas INTEGER (0..3), ..., misc INTEGER (0..255) } "
                "InitUe ::= SEQUENCE { "
                "  enbUeId INTEGER (0..16777215), "
                "  nasPdu OCTET STRING (SIZE (1..256)), "
                "  plmn NumericString (SIZE (5..6)), "
                "  cause Cause OPTIONAL, "
                "  ..., "
                "  [[ sliceId INTEGER (0..255), sliceDesc IA5String (FROM (\"A\"..\"Z\" | \"0\"..\"9\")) (SIZE (1..8)) OPTIONAL ]] "
                "} END"
            ),
            "root": "InitUe",
            "py_val": {
                "enbUeId": 1048575,
                "nasPdu": b"\x07\x41\x71\x08\x09",
                "plmn": "46000",
                "cause": ("misc", 99),
                "sliceId": 7,
                "sliceDesc": "EMBB01",
            },
            "json_val": {
                "enbUeId": 1048575,
                "nasPdu": "0741710809",
                "plmn": "46000",
                "cause": {"misc": 99},
                "sliceId": 7,
                "sliceDesc": "EMBB01",
            },
        },
        {
            "id": "domain_cpdlc_atc",
            "asn": (
                "Cpdlc DEFINITIONS AUTOMATIC TAGS ::= BEGIN "
                "Alt ::= INTEGER (0..60000) "
                "Clearance ::= CHOICE { climbTo Alt, descendTo Alt, maintain INTEGER (1..360), ..., directTo IA5String (FROM (\"A\"..\"Z\")) (SIZE (5)) } "
                "AtcMsg ::= SEQUENCE { msgId INTEGER (0..63), urgent BOOLEAN DEFAULT FALSE, clearance Clearance, ... } "
                "END"
            ),
            "root": "AtcMsg",
            "py_val": {"msgId": 29, "urgent": True, "clearance": ("directTo", "SHANG")},
            "json_val": {"msgId": 29, "urgent": True, "clearance": {"directTo": "SHANG"}},
        },
    ]

    expanded: list[dict[str, Any]] = []
    for c in base_cases:
        for variant, oracle_codec in [("uper", "uper"), ("aper", "per")]:
            expanded.append(
                {
                    "id": f"{c['id']}_{variant}",
                    "variant": variant,
                    "oracle_codec": oracle_codec,
                    "asn": c["asn"],
                    "root": c["root"],
                    "py_val": c["py_val"],
                    "json_val": c["json_val"],
                }
            )
    return expanded


def main() -> int:
    moon_bin = find_moon_binary()
    cli_cmd = build_native_cli(moon_bin)
    ver_res = run_moon_cli(cli_cmd, ["version"])
    moon_ver = ver_res.get("version", "unknown")

    cases = build_cases()
    results = []
    passed = 0
    failed = 0

    for c in cases:
        cid = c["id"]
        variant = c["variant"]
        oracle_codec = c["oracle_codec"]
        spec = asn1tools.compile_string(c["asn"], oracle_codec)
        oracle_bytes = spec.encode(c["root"], c["py_val"])
        oracle_hex = oracle_bytes.hex()

        json_str = json.dumps(c["json_val"], ensure_ascii=False, separators=(",", ":"))
        enc_res = run_moon_cli(
            cli_cmd, ["encode", "--variant", variant, c["asn"], c["root"], json_str]
        )
        if not enc_res.get("ok"):
            failed += 1
            results.append(
                {
                    "id": cid,
                    "variant": variant,
                    "status": "FAIL_ENCODE",
                    "oracle_hex": oracle_hex[:64],
                    "error": enc_res.get("error"),
                }
            )
            print(f"[FAIL] {cid}: moon encode error: {enc_res}")
            continue

        moon_hex = enc_res["hex"]
        if moon_hex != oracle_hex:
            failed += 1
            results.append(
                {
                    "id": cid,
                    "variant": variant,
                    "status": "FAIL_MISMATCH",
                    "oracle_hex": oracle_hex[:128],
                    "moon_hex": moon_hex[:128],
                    "oracle_bytes": len(oracle_bytes),
                    "moon_bytes": enc_res["bytes"],
                }
            )
            print(
                f"[FAIL] {cid}: byte mismatch!\n  oracle ({len(oracle_bytes)}B): {oracle_hex[:120]}\n  moon   ({enc_res['bytes']}B): {moon_hex[:120]}"
            )
            continue

        dec_res = run_moon_cli(
            cli_cmd, ["decode", "--variant", variant, c["asn"], c["root"], oracle_hex]
        )
        if not dec_res.get("ok"):
            failed += 1
            results.append(
                {
                    "id": cid,
                    "variant": variant,
                    "status": "FAIL_DECODE",
                    "error": dec_res.get("error"),
                }
            )
            print(f"[FAIL] {cid}: moon decode error: {dec_res}")
            continue

        re_json = json.dumps(dec_res["value"], ensure_ascii=False, separators=(",", ":"))
        re_enc = run_moon_cli(
            cli_cmd, ["encode", "--variant", variant, c["asn"], c["root"], re_json]
        )
        if not re_enc.get("ok") or re_enc["hex"] != oracle_hex:
            failed += 1
            results.append(
                {
                    "id": cid,
                    "variant": variant,
                    "status": "FAIL_REENCODE",
                    "oracle_hex": oracle_hex[:128],
                    "re_hex": re_enc.get("hex", "")[:128],
                }
            )
            print(f"[FAIL] {cid}: re-encode mismatch!")
            continue

        passed += 1
        results.append(
            {
                "id": cid,
                "variant": variant,
                "status": "PASS",
                "wire_bytes": len(oracle_bytes),
                "wire_bits": enc_res["bits"],
                "hex_preview": oracle_hex[:32] + ("..." if len(oracle_hex) > 32 else ""),
            }
        )

    summary = {
        "oracle": f"asn1tools {asn1tools.__version__}",
        "library": "SongYZZZ/moon-asn1per",
        "library_version": moon_ver,
        "total_cases": len(cases),
        "uper_cases": sum(1 for c in cases if c["variant"] == "uper"),
        "aper_cases": sum(1 for c in cases if c["variant"] == "aper"),
        "passed": passed,
        "failed": failed,
        "match_rate_pct": round(passed * 100.0 / len(cases), 2) if cases else 0.0,
        "documented_oracle_quirks": [
            "asn1tools 0.169.0 raises NotImplementedError on extensible BIT STRING SIZE constraints",
            "asn1tools 0.169.0 encodes semi-constrained INTEGER (lb..MAX) as unconstrained without subtracting lb (deviating from ITU-T X.691 §13.2.3/§11.7)",
            "asn1tools 0.169.0 emits 0 bytes for top-level NULL instead of a single 0x00 octet (ITU-T X.691 §11.1)",
            "asn1tools 0.169.0 unconditionally aligns APER variable-size BIT/OCTET STRING even when length == 0 (X.691 §10.9.3.3 specifies zero-length bit-fields add no alignment padding)",
        ],
        "results": results,
    }

    out_path = ROOT / "docs" / "interop-results.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(summary, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    print(
        f"Differential Oracle Summary (asn1tools {asn1tools.__version__} vs moon-asn1per {moon_ver}): "
        f"{passed}/{len(cases)} passed, {failed} failed ({summary['match_rate_pct']}%)"
    )
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
