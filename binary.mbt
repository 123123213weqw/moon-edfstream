///|
fn ascii(data : Bytes, offset : Int32, length : Int32) -> String raise EdfError {
  if offset < 0 || length < 0 || offset > data.length() - length {
    raise Invalid("truncated EDF header")
  }
  let builder = StringBuilder()
  for i in offset..<(offset + length) {
    let code = data[i].to_int()
    if code < 32 || code > 126 {
      raise Invalid("header requires printable ASCII")
    }
    builder.write_char(code.unsafe_to_char())
  }
  builder.to_string().trim().to_owned()
}

///|
fn integer(text : String) -> Int32 raise EdfError {
  @string.parse_int(text) catch {
    _ => raise Invalid("invalid EDF integer " + text)
  }
}

///|
fn number(text : String) -> Double raise EdfError {
  let value = @string.parse_double(text) catch {
    _ => raise Invalid("invalid calibration " + text)
  }
  if value != value || value - value != 0.0 {
    raise Invalid("nonfinite calibration")
  }
  value
}

///|
fn write_ascii(
  output : Array[Byte],
  text : String,
  width : Int32,
) -> Unit raise EdfError {
  let bytes = @utf8.encode(text)
  if bytes.length() > width {
    raise Invalid("EDF header field too wide " + text)
  }
  for byte in bytes {
    if byte.to_int() < 32 || byte.to_int() > 126 {
      raise Invalid("non-ASCII header field")
    }
    output.push(byte)
  }
  for _ in bytes.length()..<width {
    output.push(b' ')
  }
}

///|
fn read_sample(data : Bytes, offset : Int32) -> Int32 {
  let value = data[offset].to_int() | (data[offset + 1].to_int() << 8)
  if value >= 32768 {
    value - 65536
  } else {
    value
  }
}
