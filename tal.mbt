///|
fn read_tals(bytes : Bytes) -> Array[Annotation] raise EdfError {
  let result : Array[Annotation] = []
  let mut begin = 0
  while begin < bytes.length() {
    if bytes[begin] == b'\x00' {
      for i in begin..<bytes.length() {
        if bytes[i] != b'\x00' {
          raise Invalid("nonzero bytes after TAL padding")
        }
      }
      break
    }
    let mut end = begin
    while end < bytes.length() && bytes[end] != b'\x00' {
      end += 1
    }
    if end == bytes.length() {
      raise Invalid("unterminated annotation TAL")
    }
    let text = @utf8.decode(bytes[begin:end]) catch {
      _ => raise Invalid("invalid UTF-8 TAL")
    }
    let fields = text.split("\u0014").to_array()
    for i in begin..<end {
      let c = bytes[i].to_int()
      if c < 32 && c != 9 && c != 10 && c != 13 && c != 20 && c != 21 {
        raise Invalid("invalid control character in annotation TAL")
      }
    }
    if fields.length() < 2 || fields[fields.length() - 1] != "" {
      raise Invalid("TAL lacks trailing annotation separator")
    }
    let time = fields[0].split("\u0015").to_array()
    if time.length() < 1 ||
      time.length() > 2 ||
      (!time[0].has_prefix("+") && !time[0].has_prefix("-")) {
      raise Invalid("TAL onset requires explicit sign")
    }
    let onset_ns = parse_seconds(time[0].to_owned())
    let duration_ns = if time.length() == 2 {
      let value = parse_seconds(time[1].to_owned())
      if value < 0L || time[1].has_prefix("+") || time[1].has_prefix("-") {
        raise Invalid("TAL duration must be unsigned")
      }
      Some(value)
    } else {
      None
    }
    let texts : Array[String] = []
    for i in 1..<(fields.length() - 1) {
      if fields[i].contains("\u0015") {
        raise Invalid("duration separator inside annotation text")
      }
      if !fields[i].is_empty() {
        texts.push(fields[i].to_owned())
      }
    }
    if fields.length() > 3 && fields[1].is_empty() && !texts.is_empty() {
      result.push({ onset_ns, duration_ns: None, texts: [], })
    }
    result.push({ onset_ns, duration_ns, texts, })
    if result.length() > 10000 {
      raise Limit("more than 10000 TALs in one signal record")
    }
    begin = end + 1
  }
  result
}

///|
fn write_tals(
  events : Array[Annotation],
  capacity : Int32,
) -> Bytes raise EdfError {
  let output : Array[Byte] = []
  let mut index = 0
  while index < events.length() {
    let event = events[index]
    index += 1
    let timekeeping = event.texts.is_empty()
    let texts = if timekeeping &&
      event.duration_ns is None &&
      index < events.length() &&
      events[index].onset_ns == event.onset_ns &&
      events[index].duration_ns is None &&
      !events[index].texts.is_empty() {
      let values = events[index].texts
      index += 1
      values
    } else {
      event.texts
    }
    if event.onset_ns < -1000000000000000000L ||
      event.onset_ns > 1000000000000000000L {
      raise Limit("TAL onset exceeds 1e9 seconds")
    }
    if event.duration_ns is Some(value) &&
      (value < 0L || value > 1000000000000000000L) {
      raise Invalid("TAL duration must be nonnegative and bounded")
    }
    let time = format_seconds(event.onset_ns, signed=true) +
      (match event.duration_ns {
        Some(value) => "\u0015" + format_seconds(value)
        None => ""
      })
    for byte in @utf8.encode(time) {
      output.push(byte)
    }
    output.push(b'\x14')
    if timekeeping {
      output.push(b'\x14')
    }
    for text in texts {
      if text.is_empty() ||
        text.contains("\u0000") ||
        text.contains("\u0014") ||
        text.contains("\u0015") {
        raise Invalid("invalid annotation text separator")
      }
      for c in text {
        if c.to_int() < 32 && c != '\t' && c != '\n' && c != '\r' {
          raise Invalid("invalid control character in annotation text")
        }
      }
      for byte in @utf8.encode(text) {
        output.push(byte)
      }
      output.push(b'\x14')
    }
    output.push(b'\x00')
  }
  if output.length() > capacity {
    raise Limit("TALs exceed annotation record capacity")
  }
  for _ in output.length()..<capacity {
    output.push(b'\x00')
  }
  Bytes::from_array(output[:])
}
