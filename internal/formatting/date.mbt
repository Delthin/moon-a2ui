///|
priv struct DateFields {
  year : Int32
  month : Int32
  day : Int32
  hour : Int32
  minute : Int32
  second : Int32
  millis : Int32
}

///|
fn floor_div(a : Int64, b : Int64) -> Int64 {
  let q = a / b
  if a % b < 0L {
    q - 1L
  } else {
    q
  }
}

///|
fn days_from_civil(year : Int32, month : Int32, day : Int32) -> Int64 {
  let y = year.to_int64() - (if month <= 2 { 1L } else { 0L })
  let era = floor_div(y, 400L)
  let yoe = y - era * 400L
  let m = month.to_int64() + (if month > 2 { -3L } else { 9L })
  let doy = (153L * m + 2L) / 5L + day.to_int64() - 1L
  era * 146097L + yoe * 365L + yoe / 4L - yoe / 100L + doy - 719468L
}

///|
fn fields_from_epoch(epoch_ms : Int64) -> DateFields {
  let days = floor_div(epoch_ms, 86400000L)
  let time = epoch_ms - days * 86400000L
  let z = days + 719468L
  let era = floor_div(z, 146097L)
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let d = doy - (153L * mp + 2L) / 5L + 1L
  let m = mp + (if mp < 10L { 3L } else { -9L })
  {
    year: (y + (if m <= 2L { 1L } else { 0L })).to_int(),
    month: m.to_int(),
    day: d.to_int(),
    hour: (time / 3600000L).to_int(),
    minute: (time / 60000L % 60L).to_int(),
    second: (time / 1000L % 60L).to_int(),
    millis: (time % 1000L).to_int(),
  }
}

///|
fn parse_timestamp(text : String) -> (DateFields, DateFields)? {
  let re = Some(
    @string.Regex::Regex(
      "^([+\\-]?[0-9]{4,6})-([0-9]{2})-([0-9]{2})(?:[T ]([0-9]{2}):([0-9]{2})(?::([0-9]{2})(?:[.]([0-9]+))?)?)?(Z|[+\\-][0-9]{2}:?[0-9]{2})?$",
    ),
  ) catch {
    _ => None
  }
  guard re is Some(re) && re.execute(text) is Some(m) else { return None }
  let parse_group = fn(i : Int32, default : Int32) -> Int32 {
    match m.group(i) {
      Some(s) => @string.parse_int(s) catch { _ => default }
      None => default
    }
  }
  guard m.group(1) is Some(year_text) else { return None }
  let year_text = year_text.to_owned()
  let signed = year_text.has_prefix("+") || year_text.has_prefix("-")
  let year_digits = year_text.length() - (if signed { 1 } else { 0 })
  if m.group(4) is Some(_) &&
    ((signed && year_digits != 6) || (!signed && year_digits != 4)) {
    return None
  }
  if year_text.has_prefix("-") && year_digits != 6 {
    return None
  }
  if year_text == "-000000" {
    return None
  }
  let year = parse_group(1, -1)
  let month = parse_group(2, -1)
  let day = parse_group(3, -1)
  let hour = parse_group(4, 0)
  let minute = parse_group(5, 0)
  let second = parse_group(6, 0)
  let millis = match m.group(7) {
    Some(s) =>
      @string.parse_int(s.to_owned().pad_end(3, '0')[:3]) catch {
        _ => 0
      }
    None => 0
  }
  if month < 1 ||
    month > 12 ||
    day < 1 ||
    day > 31 ||
    hour > 23 ||
    minute > 59 ||
    second > 59 {
    return None
  }
  let days = days_from_civil(year, month, day)
  let wall_ms = days * 86400000L +
    hour.to_int64() * 3600000L +
    minute.to_int64() * 60000L +
    second.to_int64() * 1000L +
    millis.to_int64()
  let wall = fields_from_epoch(wall_ms)
  if wall.year != year || wall.month != month || wall.day != day {
    return None
  }
  let offset = match m.group(8) {
    None | Some("Z") => 0
    Some(s) => {
      if m.group(4) is None {
        return None
      }
      let t = s.to_owned().replace(old=":", new="")
      let h = @string.parse_int(t[1:3]) catch { _ => 99 }
      let min = @string.parse_int(t[3:5]) catch { _ => 99 }
      if h > 23 || min > 59 {
        return None
      }
      let sign = if t.has_prefix("-") { -1 } else { 1 }
      sign * (h * 60 + min)
    }
  }
  let instant_ms = wall_ms - offset.to_int64() * 60000L
  if wall_ms.abs() > 8640000000000000L || instant_ms.abs() > 8640000000000000L {
    return None
  }
  Some((wall, fields_from_epoch(instant_ms)))
}

///|
fn date_array_string(value : Json) -> String {
  match value {
    String(s) => s
    Number(n, ..) => if n == 0.0 { "0" } else { n.to_string() }
    True => "true"
    False => "false"
    Null => ""
    Object(_) => "[object Object]"
    Array(values) => values.map(date_array_string).join(",")
  }
}

///|
fn format_date(args : Map[String, Json]) -> String raise FormattingError {
  let value = match args.get("value") {
    Some(String(s)) => parse_timestamp(s)
    Some(Array(values)) =>
      parse_timestamp(values.map(date_array_string).join(","))
    _ => None
  }
  guard value is Some((wall, instant)) else { return "" }
  let pattern = match args.get("format") {
    Some(String(s)) if s != "" => s
    None | Some(String(_)) => "yyyy-MM-dd"
    _ => raise Invalid("expected string: format")
  }
  if pattern == "ISO" {
    let year = if instant.year < 0 {
      "-" + (-instant.year).to_string().pad_start(6, '0')
    } else if instant.year > 9999 {
      "+" + instant.year.to_string().pad_start(6, '0')
    } else {
      instant.year.to_string().pad_start(4, '0')
    }
    return "\{year}-\{pad2(instant.month)}-\{pad2(instant.day)}T\{pad2(instant.hour)}:\{pad2(instant.minute)}:\{pad2(instant.second)}.\{instant.millis.to_string().pad_start(3, '0')}Z"
  }
  render_date(wall, pattern)
}

///|
fn pad2(n : Int32) -> String {
  n.to_string().pad_start(2, '0')
}

///|
fn render_date(f : DateFields, pattern : String) -> String {
  let months = [
    "January", "February", "March", "April", "May", "June", "July", "August", "September",
    "October", "November", "December",
  ]
  let weekdays = [
    "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday",
  ]
  let wd = ((days_from_civil(f.year, f.month, f.day) + 4L) % 7L + 7L) % 7L
  let weekday = weekdays[wd.to_int()]
  let month = months[f.month - 1]
  let h12 = if f.hour % 12 == 0 { 12 } else { f.hour % 12 }
  let year = f.year.to_string()
  let short_year = if year.length() > 2 {
    year[year.length() - 2:].to_owned()
  } else {
    year
  }
  let tokens = [
    "yyyy", "yy", "MMMM", "MMM", "MM", "M", "EEEE", "E", "dd", "d", "HH", "H", "hh",
    "h", "mm", "ss", "a",
  ]
  let values = [
    year,
    short_year,
    month,
    month[:3].to_owned(),
    pad2(f.month),
    f.month.to_string(),
    weekday,
    weekday[:3].to_owned(),
    pad2(f.day),
    f.day.to_string(),
    pad2(f.hour),
    f.hour.to_string(),
    pad2(h12),
    h12.to_string(),
    pad2(f.minute),
    pad2(f.second),
    if f.hour < 12 {
      "AM"
    } else {
      "PM"
    },
  ]
  let out = StringBuilder()
  let mut i = 0
  while i < pattern.length() {
    let mut found = false
    for j in 0..<tokens.length() {
      if pattern[i:].has_prefix(tokens[j]) {
        out.write_string(values[j])
        i += tokens[j].length()
        found = true
        break
      }
    }
    if !found {
      let c = pattern.get_char(i).unwrap()
      out.write_string("\{c}")
      i += if c.to_int() > 65535 { 2 } else { 1 }
    }
  }
  out.to_string()
}
