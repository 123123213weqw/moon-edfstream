///|
let second : Int64 = 1000000000L

///|
let timeline_limit : Int64 = 1000000000000000000L

///|
fn check_record_span(count : Int32, duration : Int64) -> Unit raise EdfError {
  // Check the division bound before multiplying a caller's record count.
  if duration > 0L && count.to_int64() > timeline_limit / duration {
    raise Limit("record timeline exceeds 1e9 seconds")
  }
}

///|
fn record_end(onset : Int64, duration : Int64) -> Int64 raise EdfError {
  if onset < 0L || duration < 0L || onset > timeline_limit - duration {
    raise Limit("record timeline exceeds 1e9 seconds")
  }
  onset + duration
}

///|
fn shifted_onset(onset : Int64, shift : Int64) -> Int64 raise EdfError {
  // Validated TAL onsets and nonnegative shifts are each bounded by 1e18 ns,
  // so this subtraction cannot overflow Int64. Check the format bound as well.
  let value = onset - shift
  if value < -timeline_limit || value > timeline_limit {
    raise Limit("rebased TAL onset exceeds 1e9 seconds")
  }
  value
}

///|
/// Parse fixed-point seconds exactly within +/- 1,000,000,000 seconds.
pub fn parse_seconds(text : String) -> Int64 raise EdfError {
  let chars = text.to_array()
  if chars.is_empty() {
    raise Invalid("empty decimal time")
  }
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
      if c < '0' || c > '9' {
        raise Invalid("nondecimal time " + text)
      }
      let value = (c.to_int() - 48).to_int64()
      if decimal {
        digits += 1
        if digits > 9 {
          raise Limit("time precision exceeds nanoseconds")
        }
        fraction = fraction * 10L + value
      } else {
        whole_digits += 1
        whole = whole * 10L + value
        if whole > 1000000000L {
          raise Limit("time exceeds 1e9 seconds")
        }
      }
    }
  }
  if whole_digits == 0 || (decimal && digits == 0) {
    raise Invalid("incomplete decimal time")
  }
  for _ in digits..<9 {
    fraction *= 10L
  }
  let result = whole * second + fraction
  if result > 1000000000000000000L {
    raise Limit("time exceeds 1e9 seconds")
  }
  if negative {
    -result
  } else {
    result
  }
}

///|
pub fn format_seconds(value : Int64, signed~ : Bool = false) -> String {
  let negative = value < 0L
  let raw = value.to_string()
  let absolute = if negative { raw[1:].to_owned() } else { raw }
  let prefix = if negative { "-" } else if signed { "+" } else { "" }
  let split = absolute.length() - 9
  let whole = if split > 0 { absolute[:split].to_owned() } else { "0" }
  let fraction = if split > 0 {
    absolute[split:].to_owned()
  } else {
    let builder = StringBuilder()
    for _ in 0..<-split {
      builder.write_char('0')
    }
    builder.write_string(absolute)
    builder.to_string()
  }
  let mut stop = fraction.length()
  while stop > 0 && fraction[stop - 1] == '0' {
    stop -= 1
  }
  if stop == 0 {
    return prefix + whole
  }
  prefix + whole + "." + fraction[:stop].to_owned()
}

///|
fn duration_ns(header : Header) -> Int64 raise EdfError {
  let value = parse_seconds(header.duration)
  if value < 0L {
    raise Invalid("negative record duration")
  }
  value
}
