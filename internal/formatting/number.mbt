///|
fn digits_of(value : Double) -> (Array[Int32], Int32) raise FormattingError {
  let text = value.abs().to_string().to_lower()
  let (mantissa, exponent) = match text.split_once("e") {
    Some((m, e)) => {
      let exp = @string.parse_int(e) catch {
        _ => raise Invalid("invalid numeric exponent")
      }
      (m.to_owned(), exp)
    }
    None => (text, 0)
  }
  let parts = mantissa.split_once(".")
  let (whole, fraction) = match parts {
    Some((a, b)) => (a.to_owned(), b.to_owned())
    None => (mantissa, "")
  }
  let digits : Array[Int32] = []
  for c in whole + fraction {
    let d = @string.parse_int("\{c}") catch {
      _ => raise Invalid("invalid numeric digits")
    }
    digits.push(d)
  }
  (digits, whole.length() + exponent)
}

///|
fn render_number(
  value : Double,
  min_decimals : Int32,
  max_decimals : Int32,
  grouping : Bool,
) -> String raise FormattingError {
  let (source, point) = digits_of(value)
  let whole_len = if point > 0 { point } else { 1 }
  let digits : Array[Int32] = []
  for i in 0..<(whole_len + max_decimals + 1) {
    let index = if point > 0 { i } else { i - 1 + point }
    digits.push(
      if index >= 0 && index < source.length() {
        source[index]
      } else {
        0
      },
    )
  }
  let round_up = digits.pop().unwrap() >= 5
  if round_up {
    let mut i = digits.length() - 1
    while i >= 0 && digits[i] == 9 {
      digits[i] = 0
      i -= 1
    }
    if i >= 0 {
      digits[i] += 1
    } else {
      digits.insert(0, 1)
    }
  }
  let mut fraction_len = max_decimals
  while fraction_len > min_decimals && digits[digits.length() - 1] == 0 {
    ignore(digits.pop())
    fraction_len -= 1
  }
  let integer_len = digits.length() - fraction_len
  let result = StringBuilder()
  if value < 0.0 || (value == 0.0 && value.reinterpret_as_int64() < 0L) {
    result.write_string("-")
  }
  for i in 0..<digits.length() {
    if i == integer_len {
      result.write_string(".")
    }
    if grouping && i > 0 && i < integer_len && (integer_len - i) % 3 == 0 {
      result.write_string(",")
    }
    result.write_string(digits[i].to_string())
  }
  result.to_string()
}

///|
fn format_number(
  args : Map[String, Json],
  currency : Bool,
) -> String raise FormattingError {
  let value = number_arg(args, "value")
  let code = if currency { string_arg(args, "currency").to_upper() } else { "" }
  let symbol = if currency { currency_symbol(code) } else { "" }
  let default_digits = if currency { 2 } else { 3 }
  let decimals = match args.get("decimals") {
    None => None
    Some(Number(n, ..)) if n.is_finite() && n >= 0.0 && n <= 100.0 =>
      Some(n.trunc().to_int())
    _ => raise Invalid("invalid decimals")
  }
  let grouping = match args.get("grouping") {
    None => true
    Some(True) => true
    Some(False) => false
    _ => raise Invalid("invalid grouping")
  }
  let min_digits = match decimals {
    Some(n) => n
    None => if currency { default_digits } else { 0 }
  }
  let max_digits = decimals.unwrap_or(default_digits)
  let number = render_number(value, min_digits, max_digits, grouping)
  if !currency {
    return number
  }
  if number.has_prefix("-") {
    "-" + symbol + number[1:].to_owned()
  } else {
    symbol + number
  }
}
