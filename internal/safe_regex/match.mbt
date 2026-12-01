///|
fn word(c : Int32) -> Bool {
  (c >= 48 && c <= 57) ||
  (c >= 65 && c <= 90) ||
  c == 95 ||
  (c >= 97 && c <= 122)
}

///|
fn add_unique(
  result : Array[Int32],
  seen : Map[Int32, Bool],
  value : Int32,
) -> Unit {
  if !seen.contains(value) {
    seen[value] = true
    result.push(value)
  }
}

///|
fn run(n : Node, input : Array[Int32], pos : Int32) -> Array[Int32] {
  match n {
    Empty => [pos]
    Set(rs) => {
      if pos < input.length() {
        let c = input[pos]
        for (a, b) in rs {
          if c >= a && c <= b {
            return [pos + 1]
          }
        }
      }
      []
    }
    Group(child) => run(child, input, pos)
    Look(neg, child) =>
      if run(child, input, pos).is_empty() == neg {
        [pos]
      } else {
        []
      }
    Anchor(kind) => {
      let ok = match kind {
        0 => pos == 0
        1 => pos == input.length()
        _ => {
          let left = pos > 0 && word(input[pos - 1])
          let right = pos < input.length() && word(input[pos])
          if kind == 2 {
            left != right
          } else {
            left == right
          }
        }
      }
      if ok {
        [pos]
      } else {
        []
      }
    }
    Alt(items) => {
      let result = []
      let seen = Map([])
      for item in items {
        for end in run(item, input, pos) {
          add_unique(result, seen, end)
        }
      }
      result
    }
    Concat(items) => {
      let mut positions = [pos]
      for item in items {
        let next = []
        let seen = Map([])
        for start in positions {
          for end in run(item, input, start) {
            add_unique(next, seen, end)
          }
        }
        positions = next
        if positions.is_empty() {
          break
        }
      }
      positions
    }
    Repeat(child, min, max) => {
      let result = []
      let seen_result = Map([])
      let mut positions = [pos]
      let mut count = 0
      for ;; {
        if count >= min {
          for end in positions {
            add_unique(result, seen_result, end)
          }
        }
        if positions.is_empty() || (max is Some(m) && count >= m) {
          break
        }
        let next = []
        let seen_next = Map([])
        for start in positions {
          for end in run(child, input, start) {
            add_unique(next, seen_next, end)
          }
        }
        count += 1
        let same = positions.length() == next.length() &&
          positions.iter().all(x => seen_next.contains(x))
        positions = next
        if same {
          if count <= min && (max is None || (max is Some(m) && min <= m)) {
            for end in positions {
              add_unique(result, seen_result, end)
            }
          }
          break
        }
      }
      result
    }
  }
}

///|
/// Search a value using the A2UI 1.0 regex dialect and safety rules.
pub fn matches(pattern : String, value : String) -> Bool raise RegexError {
  let cps : Array[Int32] = []
  for c in pattern {
    cps.push(c.to_int())
  }
  if cps.length() > 256 {
    raise Rejected(reason="PATTERN_TOO_LONG")
  }
  let parser = Parser::{ cps, pos: 0, }
  let tree = parser.disjunction()
  if parser.peek() >= 0 {
    raise Rejected(reason="UNSUPPORTED_SYNTAX")
  }
  safety(tree)
  let input : Array[Int32] = []
  for c in value {
    input.push(c.to_int())
    if input.length() > 4096 {
      return false
    }
  }
  for pos in 0..<=input.length() {
    if !run(tree, input, pos).is_empty() {
      return true
    }
  }
  false
}
