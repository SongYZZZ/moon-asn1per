///|
/// Severity of a PER wire-compatibility difference between two schema versions.
pub(all) enum CompatSeverity {
  Info
  Compatible
  Breaking
}

///|
/// Convert `CompatSeverity` to a stable ASCII label.
pub fn CompatSeverity::to_string(self : CompatSeverity) -> String {
  match self {
    Info => "Info"
    Compatible => "Compatible"
    Breaking => "Breaking"
  }
}

///|
/// Single schema evolution finding produced by `diff_schemas`.
pub struct SchemaDiffItem {
  severity : CompatSeverity
  path : String
  detail : String
}

///|
/// Create a `SchemaDiffItem`.
pub fn SchemaDiffItem::new(
  severity : CompatSeverity,
  path : String,
  detail : String,
) -> SchemaDiffItem {
  { severity, path, detail }
}

///|
/// Report comparing an older (`v1`) schema against a newer (`v2`) schema
/// for ITU-T X.691 PER wire-level forward/backward compatibility.
pub struct SchemaDiffReport {
  v1_module : String
  v2_module : String
  items : Array[SchemaDiffItem]
}

///|
/// Return true when no `Breaking` wire-compatibility issues were found.
pub fn SchemaDiffReport::is_wire_compatible(self : SchemaDiffReport) -> Bool {
  for i = 0; i < self.items.length(); i = i + 1 {
    match self.items[i].severity {
      Breaking => return false
      _ => ()
    }
  }
  true
}

///|
/// Count findings with `Breaking` severity.
pub fn SchemaDiffReport::breaking_count(self : SchemaDiffReport) -> Int {
  let mut c = 0
  for i = 0; i < self.items.length(); i = i + 1 {
    match self.items[i].severity {
      Breaking => c = c + 1
      _ => ()
    }
  }
  c
}

///|
/// Format a `SchemaDiffReport` as a human-readable text summary.
pub fn SchemaDiffReport::to_display(self : SchemaDiffReport) -> String {
  let sb = StringBuilder::new()
  let status = if self.is_wire_compatible() { "COMPATIBLE" } else { "BREAKING" }
  sb.write_string(
    "SchemaDiff (\{self.v1_module} -> \{self.v2_module}): \{status} (\{self.items.length()} item(s))\n",
  )
  for i = 0; i < self.items.length(); i = i + 1 {
    let it = self.items[i]
    sb.write_string("  [\{it.severity.to_string()}] \{it.path}: \{it.detail}\n")
  }
  sb.to_string()
}

///|
/// Compare two schemas (`v1` -> `v2`) for ITU-T X.691 PER wire compatibility.
pub fn diff_schemas(
  v1 : Schema,
  v2 : Schema,
) -> Result[SchemaDiffReport, PerError] {
  try {
    validate_schema_inner(v1)
    validate_schema_inner(v2)
    let items : Array[SchemaDiffItem] = []
    for i = 0; i < v1.types.length(); i = i + 1 {
      let t1 = v1.types[i]
      match v2.find_type(t1.name) {
        None =>
          items.push(
            SchemaDiffItem::new(Breaking, t1.name, "type removed in v2 schema"),
          )
        Some(t2_body) => diff_type(t1.body, t2_body, t1.name, items)
      }
    }
    for i = 0; i < v2.types.length(); i = i + 1 {
      let t2 = v2.types[i]
      match v1.find_type(t2.name) {
        None =>
          items.push(
            SchemaDiffItem::new(Info, t2.name, "new type added in v2 schema"),
          )
        Some(_) => ()
      }
    }
    Ok({ v1_module: v1.module_name, v2_module: v2.module_name, items })
  } catch {
    e => Err(unwrap_per_error(e))
  }
}

///|
fn diff_size(
  s1 : SizeConstraint,
  s2 : SizeConstraint,
  path : String,
  items : Array[SchemaDiffItem],
) -> Unit {
  let eq = match (s1, s2) {
    (Unbounded, Unbounded) => true
    (Bounded(a1, b1, e1), Bounded(a2, b2, e2)) =>
      a1 == a2 && b1 == b2 && e1 == e2
    (SemiConstrained(a1, e1), SemiConstrained(a2, e2)) => a1 == a2 && e1 == e2
    _ => false
  }
  if !eq {
    items.push(
      SchemaDiffItem::new(
        Breaking,
        path,
        "SIZE constraint changed; PER length bit-width or extension bit differs",
      ),
    )
  }
}

///|
fn diff_int_constraint(
  c1 : IntConstraint,
  c2 : IntConstraint,
  path : String,
  items : Array[SchemaDiffItem],
) -> Unit {
  let eq = match (c1, c2) {
    (Unconstrained, Unconstrained) => true
    (SemiConstrained(l1, e1), SemiConstrained(l2, e2)) => l1 == l2 && e1 == e2
    (Constrained(l1, u1, e1), Constrained(l2, u2, e2)) =>
      l1 == l2 && u1 == u2 && e1 == e2
    _ => false
  }
  if !eq {
    items.push(
      SchemaDiffItem::new(
        Breaking,
        path,
        "INTEGER constraint changed; PER bit-width or extension bit differs",
      ),
    )
  }
}

///|
fn diff_seq_field(
  f1 : SeqField,
  f2 : SeqField,
  path : String,
  items : Array[SchemaDiffItem],
) -> Unit {
  if f1.name != f2.name {
    items.push(
      SchemaDiffItem::new(
        Info,
        path,
        "field renamed '\{f1.name}' -> '\{f2.name}' (wire layout unchanged if type matches)",
      ),
    )
  }
  if f1.has_presence_bit() != f2.has_presence_bit() {
    items.push(
      SchemaDiffItem::new(
        Breaking,
        "\{path}.\{f1.name}",
        "OPTIONAL/DEFAULT presence-bit status changed",
      ),
    )
  }
  diff_type(f1.field_type, f2.field_type, "\{path}.\{f1.name}", items)
}

///|
fn diff_type(
  t1 : AsnType,
  t2 : AsnType,
  path : String,
  items : Array[SchemaDiffItem],
) -> Unit {
  match (t1, t2) {
    (Boolean, Boolean) | (Null, Null) => ()
    (TypeRef(a), TypeRef(b)) =>
      if a != b {
        items.push(
          SchemaDiffItem::new(
            Breaking,
            path,
            "TypeRef changed from '\{a}' to '\{b}'",
          ),
        )
      }
    (Integer(c1), Integer(c2)) => diff_int_constraint(c1, c2, path, items)
    (BitString(s1), BitString(s2)) => diff_size(s1, s2, path, items)
    (OctetString(s1), OctetString(s2)) => diff_size(s1, s2, path, items)
    (RestrictedString(k1, s1, p1), RestrictedString(k2, s2, p2)) =>
      if k1.to_string() != k2.to_string() {
        items.push(
          SchemaDiffItem::new(
            Breaking,
            path,
            "string kind changed \{k1.to_string()} -> \{k2.to_string()}",
          ),
        )
      } else {
        diff_size(s1, s2, path, items)
        if p1 != p2 {
          items.push(
            SchemaDiffItem::new(
              Breaking,
              path,
              "FROM(...) permitted alphabet changed; character bit-width/index map may differ",
            ),
          )
        }
      }
    (Enumerated(r1, e1, x1), Enumerated(r2, e2, x2)) => {
      if e1 != e2 {
        items.push(
          SchemaDiffItem::new(
            Breaking,
            path,
            "ENUMERATED extensibility marker '...' toggled",
          ),
        )
      }
      let sr1 = sorted_enum_root(r1)
      let sr2 = sorted_enum_root(r2)
      if sr1.length() != sr2.length() {
        items.push(
          SchemaDiffItem::new(
            Breaking,
            path,
            "ENUMERATED root count changed (\{sr1.length()} -> \{sr2.length()})",
          ),
        )
      } else {
        for i = 0; i < sr1.length(); i = i + 1 {
          if sr1[i].value != sr2[i].value {
            items.push(
              SchemaDiffItem::new(
                Breaking,
                path,
                "ENUMERATED root value at index \{i} changed (\{sr1[i].value} -> \{sr2[i].value})",
              ),
            )
          }
        }
      }
      if x2.length() > x1.length() && e1 && e2 {
        items.push(
          SchemaDiffItem::new(
            Compatible,
            path,
            "ENUMERATED appended \{x2.length() - x1.length()} extension item(s)",
          ),
        )
      } else if x2.length() < x1.length() {
        items.push(
          SchemaDiffItem::new(
            Breaking,
            path,
            "ENUMERATED removed extension item(s) (\{x1.length()} -> \{x2.length()})",
          ),
        )
      }
    }
    (SequenceOf(el1, s1), SequenceOf(el2, s2)) => {
      diff_size(s1, s2, path, items)
      diff_type(el1, el2, "\{path}[]", items)
    }
    (Sequence(r1, e1, x1), Sequence(r2, e2, x2)) => {
      if e1 != e2 {
        items.push(
          SchemaDiffItem::new(
            Breaking,
            path,
            "SEQUENCE extensibility marker '...' toggled (changes 1-bit extension header)",
          ),
        )
      }
      if r1.length() != r2.length() {
        items.push(
          SchemaDiffItem::new(
            Breaking,
            path,
            "SEQUENCE root field count changed (\{r1.length()} -> \{r2.length()})",
          ),
        )
      } else {
        for i = 0; i < r1.length(); i = i + 1 {
          diff_seq_field(r1[i], r2[i], path, items)
        }
      }
      if x2.length() < x1.length() {
        items.push(
          SchemaDiffItem::new(
            Breaking,
            path,
            "SEQUENCE removed extension addition(s) (\{x1.length()} -> \{x2.length()})",
          ),
        )
      } else {
        for i = 0; i < x1.length(); i = i + 1 {
          match (x1[i], x2[i]) {
            (Single(f1), Single(f2)) => diff_seq_field(f1, f2, path, items)
            (Group(g1), Group(g2)) =>
              if g1.length() != g2.length() {
                items.push(
                  SchemaDiffItem::new(
                    Breaking,
                    "\{path}.[[ext_\{i}]]",
                    "extension group field count changed (\{g1.length()} -> \{g2.length()})",
                  ),
                )
              } else {
                for j = 0; j < g1.length(); j = j + 1 {
                  diff_seq_field(g1[j], g2[j], "\{path}.[[ext_\{i}]]", items)
                }
              }
            _ =>
              items.push(
                SchemaDiffItem::new(
                  Breaking,
                  "\{path}.ext_\{i}",
                  "extension addition kind changed between Single and Group",
                ),
              )
          }
        }
        if x2.length() > x1.length() && e1 && e2 {
          items.push(
            SchemaDiffItem::new(
              Compatible,
              path,
              "SEQUENCE appended \{x2.length() - x1.length()} forward-compatible Open Type extension(s)",
            ),
          )
        }
      }
    }
    (Choice(r1, e1, x1), Choice(r2, e2, x2)) => {
      if e1 != e2 {
        items.push(
          SchemaDiffItem::new(
            Breaking,
            path,
            "CHOICE extensibility marker '...' toggled",
          ),
        )
      }
      if r1.length() != r2.length() {
        items.push(
          SchemaDiffItem::new(
            Breaking,
            path,
            "CHOICE root alternative count changed (\{r1.length()} -> \{r2.length()})",
          ),
        )
      } else {
        for i = 0; i < r1.length(); i = i + 1 {
          diff_type(
            r1[i].alt_type,
            r2[i].alt_type,
            "\{path}.\{r1[i].name}",
            items,
          )
        }
      }
      if x2.length() < x1.length() {
        items.push(
          SchemaDiffItem::new(
            Breaking,
            path,
            "CHOICE removed extension alternative(s)",
          ),
        )
      } else {
        for i = 0; i < x1.length(); i = i + 1 {
          diff_type(
            x1[i].alt_type,
            x2[i].alt_type,
            "\{path}.\{x1[i].name}",
            items,
          )
        }
        if x2.length() > x1.length() && e1 && e2 {
          items.push(
            SchemaDiffItem::new(
              Compatible,
              path,
              "CHOICE appended \{x2.length() - x1.length()} Open Type extension alternative(s)",
            ),
          )
        }
      }
    }
    _ =>
      items.push(
        SchemaDiffItem::new(
          Breaking,
          path,
          "ASN.1 type kind changed incompatibly",
        ),
      )
  }
}
