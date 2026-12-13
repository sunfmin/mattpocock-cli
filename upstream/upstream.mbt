///|
/// Where the pinned files come from.
pub let repository : String = "https://github.com/mattpocock/skills"

///|
/// One file of the upstream at the pinned revision.
#derive(Eq, Debug)
pub(all) struct File {
  /// Its path in the upstream repository, such as
  /// `skills/productivity/grilling/SKILL.md`.
  path : String
  /// Its git blob id: what `git ls-tree` names it by.
  blob : String
  /// Its whole text.
  text : String
}

///|
/// The pinned file at `path`, if the upstream has one there.
pub fn find(path : String) -> File? {
  for file in files {
    if file.path == path {
      return Some(file)
    }
  }
  None
}

///|
/// The git blob id of `text`: the SHA-1 of `blob <bytes>\0` and its UTF-8
/// bytes, as `git hash-object` names a file.
pub fn blob_id(text : String) -> String {
  let body = @utf8.encode(text)
  let head = @utf8.encode("blob \{body.length()}")
  let bytes : Array[Byte] = []
  for b in head {
    bytes.push(b)
  }
  bytes.push(b'\x00')
  for b in body {
    bytes.push(b)
  }
  sha1(bytes)
}

///|
/// SHA-1 of `message`, in lowercase hex.
fn sha1(message : Array[Byte]) -> String {
  let length = message.length().to_uint64() * 8UL
  let padded = message.copy()
  padded.push(b'\x80')
  while padded.length() % 64 != 56 {
    padded.push(b'\x00')
  }
  for i = 7; i >= 0; i = i - 1 {
    padded.push((length >> (i * 8)).to_byte())
  }
  let h = [0x67452301U, 0xEFCDAB89U, 0x98BADCFEU, 0x10325476U, 0xC3D2E1F0U]
  let w = FixedArray::make(80, 0U)
  for chunk = 0; chunk < padded.length(); chunk = chunk + 64 {
    for i in 0..<16 {
      let at = chunk + i * 4
      w[i] = (padded[at].to_uint() << 24) |
        (padded[at + 1].to_uint() << 16) |
        (padded[at + 2].to_uint() << 8) |
        padded[at + 3].to_uint()
    }
    for i in 16..<80 {
      w[i] = rotate(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1)
    }
    let mut a = h[0]
    let mut b = h[1]
    let mut c = h[2]
    let mut d = h[3]
    let mut e = h[4]
    for i in 0..<80 {
      let (f, k) = if i < 20 {
        ((b & c) | (b.lnot() & d), 0x5A827999U)
      } else if i < 40 {
        (b ^ c ^ d, 0x6ED9EBA1U)
      } else if i < 60 {
        ((b & c) | (b & d) | (c & d), 0x8F1BBCDCU)
      } else {
        (b ^ c ^ d, 0xCA62C1D6U)
      }
      let t = rotate(a, 5) + f + e + k + w[i]
      e = d
      d = c
      c = rotate(b, 30)
      b = a
      a = t
    }
    h[0] = h[0] + a
    h[1] = h[1] + b
    h[2] = h[2] + c
    h[3] = h[3] + d
    h[4] = h[4] + e
  }
  let out = StringBuilder()
  let digits = "0123456789abcdef"
  for word in h {
    for i = 7; i >= 0; i = i - 1 {
      out.write_char(
        digits[((word >> (i * 4)) & 0xFU).reinterpret_as_int()].unsafe_to_char(),
      )
    }
  }
  out.to_string()
}

///|
fn rotate(x : UInt32, n : Int32) -> UInt32 {
  (x << n) | (x >> (32 - n))
}

///|
/// `a` against `b` as a dictionary orders them, character by character:
/// MoonBit's own `compare` on strings puts a shorter one first.
pub fn lexical(a : String, b : String) -> Int32 {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  for i in 0..<n {
    if a[i] != b[i] {
      return a[i].to_int() - b[i].to_int()
    }
  }
  a.length() - b.length()
}
