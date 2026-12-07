///|
fn encode_fields(
  header : Header,
  signals : Array[Signal],
  data : Array[Array[Array[Int32]]],
  events : Array[Array[Array[Annotation]]],
) -> Bytes raise EdfError {
  if signals.is_empty() ||
    signals.length() > 256 ||
    data.length() != events.length() {
    raise Invalid("invalid recording shape")
  }
  if header.format is Edf {
    check_record_span(data.length(), duration_ns(header))
  }
  let output : Array[Byte] = []
  write_ascii(output, "0", 8)
  write_ascii(output, header.patient, 80)
  write_ascii(output, header.recording, 80)
  write_ascii(output, header.start_date, 8)
  write_ascii(output, header.start_time, 8)
  write_ascii(output, (256 + signals.length() * 256).to_string(), 8)
  write_ascii(output, header.reserved, 44)
  write_ascii(output, data.length().to_string(), 8)
  write_ascii(output, header.duration, 8)
  write_ascii(output, signals.length().to_string(), 4)
  let fields : Array[(Int32, (Signal) -> String)] = [
    (16, fn(s) { s.label }),
    (80, fn(s) { s.transducer }),
    (8, fn(s) { s.dimension }),
    (8, fn(s) { s.physical_min }),
    (8, fn(s) { s.physical_max }),
    (8, fn(s) { s.digital_min.to_string() }),
    (8, fn(s) { s.digital_max.to_string() }),
    (80, fn(s) { s.prefilter }),
    (8, fn(s) { s.samples_per_record.to_string() }),
    (32, fn(s) { s.reserved }),
  ]
  let mut expected_size = output.length() + 256 * signals.length()
  for signal in signals {
    if signal.samples_per_record < 1 || signal.samples_per_record > 1000000 {
      raise Limit("samples per record limit")
    }
    let addition = data.length().to_int64() *
      signal.samples_per_record.to_int64() *
      2L
    if addition > 64000000L {
      raise Limit("encoded recording exceeds 64 MB")
    }
    expected_size += addition.to_int()
    if expected_size > 64000000 {
      raise Limit("encoded recording exceeds 64 MB")
    }
  }
  for (width, get) in fields {
    for signal in signals {
      write_ascii(output, get(signal), width)
    }
  }
  for record, channels in data {
    if channels.length() != signals.length() ||
      events[record].length() != signals.length() {
      raise Invalid("invalid channel count in record")
    }
    for channel, signal in signals {
      if annotation_signal(header, signal) {
        for
          byte in write_tals(
            events[record][channel],
            signal.samples_per_record * 2,
          ) {
          output.push(byte)
        }
      } else {
        if channels[channel].length() != signal.samples_per_record ||
          !events[record][channel].is_empty() {
          raise Invalid("invalid samples or annotations in numeric channel")
        }
        for sample in channels[channel] {
          if sample < -32768 || sample > 32767 {
            raise Invalid("sample outside signed 16-bit range")
          }
          output.push((sample & 255).to_byte())
          output.push(((sample >> 8) & 255).to_byte())
        }
      }
    }
  }
  Bytes::from_array(output[:])
}

///|
pub fn Recording::encode(self : Recording) -> Bytes raise EdfError {
  encode_fields(self.header_value, self.signal_values, self.data, self.events)
}

///|
/// All inputs are validated and copied through the same decoding path.
pub fn create(
  header : Header,
  signals : Array[Signal],
  data : Array[Array[Array[Int32]]],
  annotations : Array[Array[Array[Annotation]]],
) -> Recording raise EdfError {
  read(encode_fields(header, signals, data, annotations))
}
