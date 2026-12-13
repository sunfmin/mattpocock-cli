///|
/// Every skill's steps, as audited at the digest recorded beside them.
let audit : FixedArray[(String, String, FixedArray[Step])] = []

///|
/// The audited steps of the skill `name`.
pub fn audit_of(name : String) -> FixedArray[Step]? {
  for entry in audit {
    if entry.0 == name {
      return Some(entry.2)
    }
  }
  None
}
