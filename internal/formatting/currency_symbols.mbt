// Unicode CLDR 48.0, English currency symbols; see UNICODE-LICENSE.
// Source: https://github.com/unicode-org/cldr-json/blob/48.0.0/cldr-json/cldr-numbers-full/main/en/currencies.json

///|
fn currency_symbol(code : String) -> String {
  match code {
    "AUD" => "A$"
    "BRL" => "R$"
    "CAD" => "CA$"
    "CNY" => "CN¥"
    "EUR" => "€"
    "GBP" => "£"
    "HKD" => "HK$"
    "ILS" => "₪"
    "INR" => "₹"
    "JPY" => "¥"
    "KRW" => "₩"
    "MXN" => "MX$"
    "NZD" => "NZ$"
    "PHP" => "₱"
    "TWD" => "NT$"
    "USD" => "$"
    "VND" => "₫"
    "XAF" => "FCFA "
    "XCD" => "EC$"
    "XCG" => "Cg. "
    "XOF" => "F CFA "
    "XPF" => "CFPF "
    "XXX" => "¤"
    _ => code + " "
  }
}
