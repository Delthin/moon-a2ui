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
// Adapted from A2UI typescript/core/web_core/src/common/basic_functions.ts.

///|
#derive(Debug)
pub(all) suberror FormattingError {
  Invalid(String)
}

///|
fn number_arg(
  args : Map[String, Json],
  key : String,
) -> Double raise FormattingError {
  match args.get(key) {
    Some(Number(n, ..)) if n.is_finite() => n
    _ => raise Invalid("expected number: " + key)
  }
}

///|
fn string_arg(
  args : Map[String, Json],
  key : String,
) -> String raise FormattingError {
  match args.get(key) {
    Some(String(s)) => s
    _ => raise Invalid("expected string: " + key)
  }
}

///|
fn pluralize(args : Map[String, Json]) -> String raise FormattingError {
  let n = number_arg(args, "value")
  let other = string_arg(args, "other")
  let category = if n == 0.0 && args.contains("zero") {
    "zero"
  } else if n == 1.0 && args.contains("one") {
    "one"
  } else if n == 2.0 && args.contains("two") {
    "two"
  } else if n.abs() >= 0.9995 && n.abs() < 1.0005 {
    "one"
  } else {
    "other"
  }
  match args.get(category) {
    Some(String(s)) => s
    None => other
    _ => raise Invalid("expected string: " + category)
  }
}

///|
pub fn evaluate(name : String, args : Json) -> Json raise FormattingError {
  guard args is Object(fields) else {
    raise Invalid("expected argument object")
  }
  let result = match name {
    "pluralize" => pluralize(fields)
    "formatNumber" => format_number(fields, false)
    "formatCurrency" => format_number(fields, true)
    "formatDate" => format_date(fields)
    _ => raise Invalid("unknown formatting function: " + name)
  }
  Json::string(result)
}
