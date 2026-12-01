// Copyright 2024 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     https://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//
// Ported from A2UI typescript/core/web_core/src/common/regex_subset.ts.

///|
#derive(Debug)
pub(all) suberror RegexError {
  Rejected(reason~ : String)
}

///|
priv enum Node {
  Empty
  Set(Array[(Int32, Int32)])
  Group(Node)
  Look(Bool, Node)
  Anchor(Int32)
  Concat(Array[Node])
  Alt(Array[Node])
  Repeat(Node, Int32, Int32?)
}

///|
priv struct Parser {
  cps : Array[Int32]
  mut pos : Int32
}

///|
fn Parser::peek(p : Parser, offset~ : Int32 = 0) -> Int32 {
  p.cps.get(p.pos + offset).unwrap_or(-1)
}

///|
fn Parser::take(p : Parser) -> Int32 raise RegexError {
  let c = p.peek()
  if c < 0 {
    raise Rejected(reason="UNSUPPORTED_SYNTAX")
  }
  p.pos += 1
  c
}

///|
fn Parser::eat(p : Parser, c : Int32) -> Bool {
  if p.peek() == c {
    p.pos += 1
    true
  } else {
    false
  }
}

///|
fn digit(c : Int32) -> Bool {
  c >= 48 && c <= 57
}

///|
fn hex(c : Int32) -> Int32 {
  if digit(c) {
    c - 48
  } else if c >= 65 && c <= 70 {
    c - 55
  } else if c >= 97 && c <= 102 {
    c - 87
  } else {
    -1
  }
}

///|
fn complement(rs : Array[(Int32, Int32)]) -> Array[(Int32, Int32)] {
  let result : Array[(Int32, Int32)] = [(0, 0xd7ff), (0xe000, 0x10ffff)]
  for (a, b) in rs {
    let old = result.copy()
    result.clear()
    for (x, y) in old {
      if b < x || a > y {
        result.push((x, y))
      } else {
        if x < a {
          result.push((x, a - 1))
        }
        if b < y {
          result.push((b + 1, y))
        }
      }
    }
  }
  result
}

///|
fn class_ranges(c : Int32) -> Array[(Int32, Int32)]? {
  let base = match c {
    100 | 68 => [(48, 57)]
    119 | 87 => [(48, 57), (65, 90), (95, 95), (97, 122)]
    115 | 83 =>
      [
        (9, 13),
        (32, 32),
        (0xa0, 0xa0),
        (0x1680, 0x1680),
        (0x2000, 0x200a),
        (0x2028, 0x2029),
        (0x202f, 0x202f),
        (0x205f, 0x205f),
        (0x3000, 0x3000),
        (0xfeff, 0xfeff),
      ]
    _ => return None
  }
  Some(if c == 68 || c == 87 || c == 83 { complement(base) } else { base })
}

///|
fn Parser::escape(p : Parser, in_class : Bool) -> Node raise RegexError {
  let c = p.take()
  if c == 98 {
    return if in_class { Set([(8, 8)]) } else { Anchor(2) }
  }
  if c == 66 && !in_class {
    return Anchor(3)
  }
  if class_ranges(c) is Some(rs) {
    return Set(rs)
  }
  let value = match c {
    116 => 9
    110 => 10
    118 => 11
    102 => 12
    114 => 13
    48 => {
      if digit(p.peek()) {
        raise Rejected(reason="UNSUPPORTED_SYNTAX")
      }
      0
    }
    120 | 117 => {
      let braced = c == 117 && p.eat(123)
      let mut n = 0
      let mut count = 0
      let limit = if c == 120 { 2 } else { 4 }
      while (if braced {
              p.peek() != 125 && p.peek() >= 0
            } else {
              count < limit
            }) {
        let d = hex(p.take())
        if d < 0 || n > 0x10ffff / 16 {
          raise Rejected(reason="UNSUPPORTED_SYNTAX")
        }
        n = n * 16 + d
        count += 1
      }
      if (braced && (count == 0 || !p.eat(125))) ||
        n > 0x10ffff ||
        (n >= 0xd800 && n <= 0xdfff) {
        raise Rejected(reason="UNSUPPORTED_SYNTAX")
      }
      n
    }
    _ =>
      if c == 94 ||
        c == 36 ||
        c == 92 ||
        c == 46 ||
        c == 42 ||
        c == 43 ||
        c == 63 ||
        c == 40 ||
        c == 41 ||
        c == 91 ||
        c == 93 ||
        c == 123 ||
        c == 125 ||
        c == 124 ||
        c == 47 ||
        (in_class && c == 45) {
        c
      } else {
        raise Rejected(reason="UNSUPPORTED_SYNTAX")
      }
  }
  Set([(value, value)])
}

///|
fn Parser::class_atom(
  p : Parser,
) -> (Array[(Int32, Int32)], Int32?) raise RegexError {
  if p.eat(92) {
    let n = p.escape(true)
    match n {
      Set(rs) =>
        if rs.length() == 1 && rs[0].0 == rs[0].1 {
          (rs, Some(rs[0].0))
        } else {
          (rs, None)
        }
      _ => raise Rejected(reason="UNSUPPORTED_SYNTAX")
    }
  } else {
    if p.peek() == 91 || (p.peek() == 38 && p.peek(offset=1) == 38) {
      raise Rejected(reason="UNSUPPORTED_SYNTAX")
    }
    let c = p.take()
    ([(c, c)], Some(c))
  }
}

///|
fn Parser::character_class(p : Parser) -> Node raise RegexError {
  let neg = p.eat(94)
  let rs : Array[(Int32, Int32)] = []
  while p.peek() >= 0 && p.peek() != 93 {
    let (first, single) = p.class_atom()
    if p.peek() == 45 && p.peek(offset=1) != 93 {
      ignore(p.take())
      if p.peek() == 45 {
        raise Rejected(reason="UNSUPPORTED_SYNTAX")
      }
      let (_, second) = p.class_atom()
      match (single, second) {
        (Some(a), Some(b)) if a <= b => rs.push((a, b))
        _ => raise Rejected(reason="UNSUPPORTED_SYNTAX")
      }
    } else {
      rs.append(first)
    }
  }
  if !p.eat(93) || rs.is_empty() {
    raise Rejected(reason="UNSUPPORTED_SYNTAX")
  }
  Set(if neg { complement(rs) } else { rs })
}

///|
fn quant(c : Int32) -> Bool {
  c == 42 || c == 43 || c == 63 || c == 123
}

///|
fn Parser::number(p : Parser) -> Int32 raise RegexError {
  if !digit(p.peek()) {
    raise Rejected(reason="UNSUPPORTED_SYNTAX")
  }
  let mut n = 0
  while digit(p.peek()) {
    n = n * 10 + p.take() - 48
    if n > 65535 {
      raise Rejected(reason="UNSUPPORTED_SYNTAX")
    }
  }
  n
}

///|
fn Parser::term(p : Parser) -> Node raise RegexError {
  let c = p.take()
  let atom = match c {
    94 => Anchor(0)
    36 => Anchor(1)
    46 => Set(complement([(10, 10), (13, 13), (0x2028, 0x2029)]))
    91 => p.character_class()
    92 => p.escape(false)
    40 => {
      let mut modifier = 0
      if p.eat(63) {
        modifier = p.take()
        if modifier != 58 && modifier != 61 && modifier != 33 {
          raise Rejected(reason="UNSUPPORTED_SYNTAX")
        }
      }
      let child = p.disjunction()
      if !p.eat(41) {
        raise Rejected(reason="UNSUPPORTED_SYNTAX")
      }
      if modifier == 61 || modifier == 33 {
        Look(modifier == 33, child)
      } else {
        Group(child)
      }
    }
    123 | 125 | 93 | 42 | 43 | 63 => raise Rejected(reason="UNSUPPORTED_SYNTAX")
    _ => Set([(c, c)])
  }
  if !quant(p.peek()) {
    return atom
  }
  match atom {
    Anchor(_) | Look(_, _) => raise Rejected(reason="UNSUPPORTED_SYNTAX")
    _ => ()
  }
  let q = p.take()
  let (min, max) = match q {
    42 => (0, None)
    43 => (1, None)
    63 => (0, Some(1))
    _ => {
      let n = p.number()
      if p.eat(125) {
        (n, Some(n))
      } else {
        if !p.eat(44) {
          raise Rejected(reason="UNSUPPORTED_SYNTAX")
        }
        if p.eat(125) {
          (n, None)
        } else {
          let m = p.number()
          if !p.eat(125) || m < n {
            raise Rejected(reason="UNSUPPORTED_SYNTAX")
          }
          (n, Some(m))
        }
      }
    }
  }
  ignore(p.eat(63))
  if quant(p.peek()) {
    raise Rejected(reason="UNSUPPORTED_SYNTAX")
  }
  Repeat(atom, min, max)
}

///|
fn Parser::disjunction(p : Parser) -> Node raise RegexError {
  let branches : Array[Node] = []
  for ;; {
    let items : Array[Node] = []
    while p.peek() >= 0 && p.peek() != 124 && p.peek() != 41 {
      items.push(p.term())
    }
    branches.push(
      if items.is_empty() {
        Empty
      } else if items.length() == 1 {
        items[0]
      } else {
        Concat(items)
      },
    )
    if !p.eat(124) {
      break
    }
  }
  if branches.length() == 1 {
    branches[0]
  } else {
    Alt(branches)
  }
}
