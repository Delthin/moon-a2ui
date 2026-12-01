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
fn unwrap(n : Node) -> Node {
  match n {
    Group(c) => unwrap(c)
    _ => n
  }
}

///|
fn nullable(n : Node) -> Bool {
  match n {
    Empty | Anchor(_) | Look(_, _) => true
    Set(_) => false
    Group(c) => nullable(c)
    Repeat(c, min, _) => min == 0 || nullable(c)
    Concat(items) => items.iter().all(nullable)
    Alt(items) => items.iter().any(nullable)
  }
}

///|
fn character_sets(n : Node, first_only : Bool) -> Array[(Int32, Int32)] {
  match n {
    Empty | Anchor(_) | Look(_, _) => []
    Set(rs) => rs.copy()
    Group(c) => character_sets(c, first_only)
    Repeat(c, _, max) =>
      if max is Some(0) {
        []
      } else {
        character_sets(c, first_only)
      }
    Concat(items) => {
      let result = []
      for item in items {
        result.append(character_sets(item, first_only))
        if first_only && !nullable(item) {
          break
        }
      }
      result
    }
    Alt(items) => {
      let result = []
      for item in items {
        result.append(character_sets(item, first_only))
      }
      result
    }
  }
}

///|
fn overlaps(a : Array[(Int32, Int32)], b : Array[(Int32, Int32)]) -> Bool {
  for (x, y) in a {
    for (u, v) in b {
      if x <= v && u <= y {
        return true
      }
    }
  }
  false
}

///|
fn unbounded(n : Node) -> Bool {
  match n {
    Empty | Set(_) | Anchor(_) => false
    Group(c) | Look(_, c) => unbounded(c)
    Repeat(c, _, max) => max is None || unbounded(c)
    Concat(items) | Alt(items) => items.iter().any(unbounded)
  }
}

///|
fn safety(n : Node) -> Unit raise RegexError {
  match n {
    Empty | Set(_) | Anchor(_) => ()
    Group(c) | Look(_, c) => safety(c)
    Repeat(c, _, max) => {
      if (max is None || (max is Some(m) && m > 1)) && unbounded(c) {
        raise Rejected(reason="NESTED_QUANTIFIER")
      }
      if max is None {
        match unwrap(c) {
          Alt(branches) =>
            for i in 0..<branches.length() {
              for j in (i + 1)..<branches.length() {
                if overlaps(
                    character_sets(unwrap(branches[i]), true),
                    character_sets(unwrap(branches[j]), true),
                  ) {
                  raise Rejected(reason="OVERLAPPING_ALTERNATION")
                }
              }
            }
          _ => ()
        }
      }
      safety(c)
    }
    Concat(items) => {
      for i in 0..<items.length() {
        match unwrap(items[i]) {
          Repeat(left, _, None) =>
            for j in (i + 1)..<items.length() {
              match unwrap(items[j]) {
                Repeat(right, _, None) =>
                  if overlaps(
                      character_sets(left, false),
                      character_sets(right, false),
                    ) {
                    raise Rejected(reason="ADJACENT_OVERLAP")
                  }
                _ => ()
              }
              if !nullable(items[j]) {
                break
              }
            }
          _ => ()
        }
      }
      for item in items {
        safety(item)
      }
    }
    Alt(items) =>
      for item in items {
        safety(item)
      }
  }
}
