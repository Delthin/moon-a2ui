///|
test "number and currency formatting" {
  json_inspect(
    @formatting.evaluate("formatCurrency", {
      "value": 1234.56,
      "currency": "brl",
    }),
    content="R$1,234.56",
  )
  json_inspect(
    @formatting.evaluate("formatCurrency", {
      "value": 1234.56,
      "currency": "xyz",
    }),
    content="XYZ 1,234.56",
  )
  json_inspect(
    @formatting.evaluate("formatCurrency", {
      "value": 1234.56,
      "currency": "XAF",
    }),
    content="FCFA 1,234.56",
  )
  json_inspect(
    @formatting.evaluate("formatCurrency", {
      "value": 1234.56,
      "currency": "KWD",
    }),
    content="KWD 1,234.56",
  )
  json_inspect(
    @formatting.evaluate("formatNumber", { "value": 1234.56, "decimals": 1 }),
    content="1,234.6",
  )
  json_inspect(
    @formatting.evaluate("formatNumber", { "value": 1234.5678 }),
    content="1,234.568",
  )
  json_inspect(
    @formatting.evaluate("formatNumber", { "value": 0.01234, "decimals": 3 }),
    content="0.012",
  )
  json_inspect(
    @formatting.evaluate("formatCurrency", {
      "value": 1234.56,
      "currency": "USD",
    }),
    content="$1,234.56",
  )
  json_inspect(
    @formatting.evaluate("formatCurrency", {
      "value": 1234.56,
      "currency": "JPY",
    }),
    content="¥1,234.56",
  )
  json_inspect(
    @formatting.evaluate("formatCurrency", {
      "value": -1234.56,
      "currency": "INVALID-CURRENCY",
    }),
    content="-INVALID-CURRENCY 1,234.56",
  )
  json_inspect(
    @formatting.evaluate("formatNumber", {
      "value": -12.35,
      "decimals": 1,
      "grouping": false,
    }),
    content="-12.4",
  )
  json_inspect(
    @formatting.evaluate("formatNumber", { "value": 1.0e-7, "decimals": 7 }),
    content="0.0000001",
  )
  json_inspect(
    @formatting.evaluate("formatNumber", { "value": 1.0e21 }),
    content="1,000,000,000,000,000,000,000",
  )
}

///|
test "date and plural formatting" {
  json_inspect(
    @formatting.evaluate("formatDate", {
      "value": ["2025-01-01"],
      "format": "yyyy",
    }),
    content="2025",
  )
  json_inspect(
    @formatting.evaluate("formatDate", {
      "value": "2025-01-01+05:00",
      "format": "yyyy",
    }),
    content="",
  )
  json_inspect(
    @formatting.evaluate("formatDate", {
      "value": "+012345-01-02T03:04:05Z",
      "format": "ISO",
    }),
    content="+012345-01-02T03:04:05.000Z",
  )
  json_inspect(
    @formatting.evaluate("formatDate", {
      "value": "-000001-12-31T23:00:00Z",
      "format": "ISO",
    }),
    content="-000001-12-31T23:00:00.000Z",
  )
  json_inspect(
    @formatting.evaluate("formatDate", {
      "value": "+2025-01-01T12:00:00Z",
      "format": "yyyy",
    }),
    content="",
  )
  json_inspect(
    @formatting.evaluate("formatDate", {
      "value": "2025-03-09T15:05:06",
      "format": "yyyy yy MMMM MMM MM M EEEE E dd d HH H hh h mm ss a",
    }),
    content="2025 25 March Mar 03 3 Sunday Sun 09 9 15 15 03 3 05 06 PM",
  )
  json_inspect(
    @formatting.evaluate("formatDate", {
      "value": "2025-03-09T07:05:00",
      "format": "EEEE MMMM d yyyy HH:mm:ss",
    }),
    content="Sunday March 9 2025 07:05:00",
  )
  json_inspect(
    @formatting.evaluate("formatDate", {
      "value": "2025-01-01T12:00:00+02:00",
      "format": "ISO",
    }),
    content="2025-01-01T10:00:00.000Z",
  )
  json_inspect(
    @formatting.evaluate("formatDate", {
      "value": "2025-02-30",
      "format": "yyyy",
    }),
    content="",
  )
  json_inspect(
    @formatting.evaluate("formatDate", {
      "value": "2025-01-01T23:30:00+05:30",
      "format": "yyyy-MM-dd HH:mm",
    }),
    content="2025-01-01 23:30",
  )
  json_inspect(
    @formatting.evaluate("formatDate", { "value": -1, "format": "ISO" }),
    content="",
  )
  json_inspect(
    @formatting.evaluate("formatDate", { "value": 0, "format": "ISO" }),
    content="",
  )
  json_inspect(
    @formatting.evaluate("pluralize", {
      "value": 0,
      "zero": "",
      "other": "cats",
    }),
    content="",
  )
  json_inspect(
    @formatting.evaluate("pluralize", {
      "value": -1,
      "one": "cat",
      "other": "cats",
    }),
    content="cat",
  )
  json_inspect(
    @formatting.evaluate("pluralize", {
      "value": 1.0004,
      "one": "cat",
      "other": "cats",
    }),
    content="cat",
  )
}
