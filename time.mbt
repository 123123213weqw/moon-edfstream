///|
let second : Int64 = 1000000000L

///|
/// Parse fixed-point seconds exactly within +/- 1,000,000,000 seconds.
pub fn parse_seconds(text : String) -> Int64 raise EdfError {
  let chars = text.to_array()
  if chars.is_empty() { raise Invalid("empty decimal time") }
  let negative = chars[0] == '-'
  let begin = if negative || chars[0] == '+' { 1 } else { 0 }
  let mut whole = 0L
  let mut fraction = 0L
  let mut digits = 0
  let mut decimal = false
  let mut whole_digits = 0
  for i in begin..<chars.length() {
    let c = chars[i]
    if c == '.' && !decimal {
      decimal = true
    } else {
      if c < '0' || c > '9' { raise Invalid("nondecimal time " + text) }
      let value = (c.to_int() - 48).to_int64()
      if decimal {
        digits += 1
        if digits > 9 { raise Limit("time precision exceeds nanoseconds") }
        fraction = fraction * 10L + value
      } else {
        whole_digits += 1
        whole = whole * 10L + value
        if whole > 1000000000L { raise Limit("time exceeds 1e9 seconds") }
      }
    }
  }
  if whole_digits == 0 || (decimal && digits == 0) { raise Invalid("incomplete decimal time") }
  for _ in digits..<9 { fraction *= 10L }
  let result = whole * second + fraction
  if negative { -result } else { result }
}

///|
pub fn format_seconds(value : Int64, signed? : Bool = false) -> String {
  let negative = value < 0L
  let absolute = if negative { -value } else { value }
  let prefix = if negative { "-" } else if signed { "+" } else { "" }
  let whole = (absolute / second).to_string()
  let rem = absolute % second
  if rem == 0L { return prefix + whole }
  let fraction = (second + rem).to_string()[1:].to_owned()
  let mut stop = fraction.length()
  while fraction[stop - 1] == '0' { stop -= 1 }
  prefix + whole + "." + fraction[:stop].to_owned()
}

///|
fn duration_ns(header : Header) -> Int64 raise EdfError {
  let value = parse_seconds(header.duration)
  if value < 0L { raise Invalid("negative record duration") }
  value
}
