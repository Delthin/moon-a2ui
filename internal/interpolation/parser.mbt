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

///|
#derive(Debug)
pub(all) suberror ExpressionError {
  Invalid(String)
}

///|
priv struct Scanner {
  input : String
  mut pos : Int32
}

///|
fn Scanner::peek(s : Scanner, offset~ : Int32 = 0) -> Char {
  s.input.get_char(s.pos + offset).unwrap_or('\u{0}')
}

///|
fn Scanner::advance(s : Scanner) -> Char {
  let c = s.peek()
  s.pos += c.utf16_len()
  c
}

///|
fn Scanner::end(s : Scanner) -> Bool {
  s.pos >= s.input.length()
}

///|
fn Scanner::matches(s : Scanner, text : String) -> Bool {
  s.input[s.pos:].has_prefix(text)
}

///|
fn Scanner::slice(s : Scanner, start : Int32, end : Int32) -> String {
  s.input[start:end].to_owned()
}

///|
fn whitespace(c : Char) -> Bool {
  c == ' ' ||
  (c >= '\u{9}' && c <= '\u{d}') ||
  c == '\u{a0}' ||
  c == '\u{1680}' ||
  (c >= '\u{2000}' && c <= '\u{200a}') ||
  c == '\u{2028}' ||
  c == '\u{2029}' ||
  c == '\u{202f}' ||
  c == '\u{205f}' ||
  c == '\u{3000}' ||
  c == '\u{feff}'
}

///|
fn Scanner::skip_space(s : Scanner) -> Unit {
  while !s.end() && whitespace(s.peek()) {
    ignore(s.advance())
  }
}

///|
fn Scanner::extract(s : Scanner) -> String raise ExpressionError {
  let start = s.pos
  let mut braces = 1
  while !s.end() && braces > 0 {
    let c = s.advance()
    if c == '{' {
      braces += 1
    } else if c == '}' {
      braces -= 1
    } else if c == '\'' || c == '"' {
      while !s.end() {
        let q = s.advance()
        if q == '\\' {
          if !s.end() {
            ignore(s.advance())
          }
        } else if q == c {
          break
        }
      }
    }
  }
  if braces > 0 {
    raise Invalid("Unclosed interpolation: missing '}'")
  }
  s.slice(start, s.pos - 1)
}

///|
/// Parse a formatString template into literal values and A2UI dynamic nodes.
pub fn parse(template : String) -> Array[Json] raise ExpressionError {
  if template.length() > 10000 {
    raise Invalid("Expression template length exceeds maximum limit (10000)")
  }
  if template.is_empty() {
    return []
  }
  if !template.contains("${") {
    return [Json::string(template)]
  }
  let s = Scanner::{ input: template, pos: 0, }
  let parts : Array[Json] = []
  let mut count = 0
  while !s.end() {
    if count >= 1000 {
      raise Invalid("Expression parts count exceeds maximum limit (1000)")
    }
    count += 1
    if s.matches("${") {
      s.pos += 2
      let part = expression(s.extract(), 1)
      if part != Json::string("") {
        parts.push(part)
      }
    } else if s.matches("\\${") {
      s.pos += 3
      parts.push(Json::string("${"))
    } else {
      let start = s.pos
      while !s.end() && !s.matches("${") && !s.matches("\\${") {
        ignore(s.advance())
      }
      parts.push(Json::string(s.slice(start, s.pos)))
    }
  }
  parts
}

///|
fn expression(text : String, depth : Int32) -> Json raise ExpressionError {
  let bounds = Scanner::{ input: text, pos: 0, }
  bounds.skip_space()
  let start = bounds.pos
  let mut end = start
  while !bounds.end() {
    let c = bounds.advance()
    if !whitespace(c) {
      end = bounds.pos
    }
  }
  let s = Scanner::{ input: bounds.slice(start, end), pos: 0, }
  if s.end() {
    return Json::string("")
  }
  let result = expression_internal(s, depth)
  if !s.end() {
    raise Invalid(
      "Unexpected characters at end of expression: " +
      s.slice(s.pos, s.input.length()),
    )
  }
  result
}

///|
fn expression_internal(
  s : Scanner,
  depth : Int32,
) -> Json raise ExpressionError {
  if depth > 100 {
    raise Invalid("Max recursion depth reached in parse")
  }
  s.skip_space()
  if s.end() {
    return Json::string("")
  }
  if s.matches("${") {
    s.pos += 2
    return expression(s.extract(), depth + 1)
  }
  if s.peek() == '\'' || s.peek() == '"' {
    return Json::string(string_literal(s))
  }
  let c = s.peek()
  let offset = if c == '+' || c == '-' { 1 } else { 0 }
  if s.peek(offset~).is_ascii_digit() ||
    (s.peek(offset~) == '.' && s.peek(offset=offset + 1).is_ascii_digit()) {
    return number_literal(s)
  }
  for keyword in ["true", "false", "null"] {
    if s.matches(keyword) &&
      !@xid.is_xid_continue(s.peek(offset=keyword.length())) {
      s.pos += keyword.length()
      return match keyword {
        "true" => Json::boolean(true)
        "false" => Json::boolean(false)
        _ => Json::string("")
      }
    }
  }
  let start = s.pos
  if c == '@' {
    let next = s.peek(offset=1)
    if !next.is_ascii_alphabetic() && next != '_' {
      raise Invalid("Invalid identifier starting with @ in expression")
    }
    ignore(s.advance())
    while s.peek().is_ascii_alphabetic() ||
          s.peek().is_ascii_digit() ||
          s.peek() == '_' {
      ignore(s.advance())
    }
  } else {
    while !s.end() &&
          (
            @xid.is_xid_continue(s.peek()) ||
            s.peek() == '/' ||
            s.peek() == '.' ||
            s.peek() == '-'
          ) {
      ignore(s.advance())
    }
  }
  let token = s.slice(start, s.pos)
  s.skip_space()
  if s.peek() == '(' {
    return function_call(s, token, depth)
  }
  if token.has_prefix("@") {
    raise Invalid("Expected ( after function name " + token)
  }
  if token.is_empty() {
    return Json::string("")
  }
  Json::object({ "@path": Json::string(token) })
}

///|
fn function_call(
  s : Scanner,
  name : String,
  depth : Int32,
) -> Json raise ExpressionError {
  ignore(s.advance())
  s.skip_space()
  let args : Map[String, Json] = Map([])
  while !s.end() && s.peek() != ')' {
    let start = s.pos
    while !s.end() && @xid.is_xid_continue(s.peek()) {
      ignore(s.advance())
    }
    let key = s.slice(start, s.pos)
    s.skip_space()
    if s.peek() != ':' {
      raise Invalid(
        "Expected : after argument name " + key + " in function " + name,
      )
    }
    ignore(s.advance())
    s.skip_space()
    args[key] = expression_internal(s, depth + 1)
    s.skip_space()
    if s.peek() == ',' {
      ignore(s.advance())
      s.skip_space()
    }
  }
  if s.peek() != ')' {
    raise Invalid("Expected ) after function arguments for " + name)
  }
  ignore(s.advance())
  Json::object({ "@call": Json::string(name), "args": Json::object(args) })
}

///|
fn string_literal(s : Scanner) -> String raise ExpressionError {
  let quote = s.advance()
  let result = StringBuilder()
  while !s.end() {
    let c = s.advance()
    if c == quote {
      return result.to_string()
    }
    if c == '\\' {
      if s.end() {
        break
      }
      let next = s.advance()
      result.write_char(
        match next {
          'n' => '\n'
          't' => '\t'
          'r' => '\r'
          _ => next
        },
      )
    } else {
      result.write_char(c)
    }
  }
  raise Invalid("Unclosed string literal")
}

///|
fn number_literal(s : Scanner) -> Json raise ExpressionError {
  let start = s.pos
  if s.peek() == '+' || s.peek() == '-' {
    ignore(s.advance())
  }
  let mut digits = 0
  let mut dots = 0
  while s.peek().is_ascii_digit() || s.peek() == '.' {
    if s.peek() == '.' {
      dots += 1
    } else {
      digits += 1
    }
    ignore(s.advance())
  }
  let mut exponent_digits = 0
  let mut exponent = false
  if s.peek() == 'e' || s.peek() == 'E' {
    exponent = true
    ignore(s.advance())
    if s.peek() == '+' || s.peek() == '-' {
      ignore(s.advance())
    }
    while s.peek().is_ascii_digit() {
      exponent_digits += 1
      ignore(s.advance())
    }
  }
  let text = s.slice(start, s.pos)
  if dots > 1 || digits == 0 || (exponent && exponent_digits == 0) {
    raise Invalid("Invalid number literal: " + text)
  }
  let value = @string.parse_double(text) catch {
    _ => raise Invalid("Invalid number literal: " + text)
  }
  if !value.is_finite() {
    raise Invalid("Number literal is out of range: " + text)
  }
  Json::number(if value == 0.0 { 0.0 } else { value })
}
