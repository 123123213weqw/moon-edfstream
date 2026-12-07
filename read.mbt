///|
fn annotation_signal(header : Header, signal : Signal) -> Bool {
  !(header.format is Edf) && signal.label == "EDF Annotations"
}

///|
pub fn read(bytes : Bytes) -> Recording raise EdfError {
  let (header, signals, count) = read_header(bytes)
  let data : Array[Array[Array[Int32]]] = []
  let events : Array[Array[Array[Annotation]]] = []
  let onsets : Array[Int64] = []
  let duration = duration_ns(header)
  if header.format is Edf {
    check_record_span(count, duration)
  }
  let mut position = 256 + signals.length() * 256
  for record in 0..<count {
    let channels : Array[Array[Int32]] = []
    let annotations : Array[Array[Annotation]] = []
    let mut onset : Int64? = None
    for signal in signals {
      let length = signal.samples_per_record * 2
      if annotation_signal(header, signal) {
        let tals = read_tals(bytes[position:position + length].to_owned())
        if onset is None {
          if tals.is_empty() ||
            !tals[0].texts.is_empty() ||
            tals[0].duration_ns is Some(_) {
            raise Invalid("first annotation signal lacks timekeeping TAL")
          }
          onset = Some(tals[0].onset_ns)
        }
        channels.push([])
        annotations.push(tals)
      } else {
        channels.push(
          Array::makei(signal.samples_per_record, fn(i) {
            read_sample(bytes, position + 2 * i)
          }),
        )
        annotations.push([])
      }
      position += length
    }
    let time = match onset {
      Some(value) => value
      None => record.to_int64() * duration
    }
    if record == 0 && (time < 0L || time >= second) {
      raise Invalid("first record onset must be within first second")
    }
    if record > 0 {
      let expected = record_end(onsets[record - 1], duration)
      if time < expected || (header.format is Continuous && time != expected) {
        raise Invalid("records overlap or EDF+C has a gap")
      }
    }
    ignore(record_end(time, duration))
    onsets.push(time)
    data.push(channels)
    events.push(annotations)
  }
  { header_value: header, signal_values: signals, data, events, onsets, }
}

///|
fn Recording::check_record(
  self : Recording,
  signal : Int32,
  record : Int32,
) -> Unit raise EdfError {
  if signal < 0 ||
    signal >= self.signal_values.length() ||
    record < 0 ||
    record >= self.data.length() {
    raise Invalid("signal or record index outside recording")
  }
  if annotation_signal(self.header_value, self.signal_values[signal]) {
    raise Invalid("annotation signal has TALs, not numeric samples")
  }
}

///|
pub fn Recording::digital(
  self : Recording,
  signal : Int32,
  record : Int32,
) -> Array[Int32] raise EdfError {
  self.check_record(signal, record)
  self.data[record][signal].copy()
}

///|
pub fn Recording::physical(
  self : Recording,
  signal : Int32,
  record : Int32,
) -> Array[Double] raise EdfError {
  self.check_record(signal, record)
  let definition = self.signal_values[signal]
  let minimum = number(definition.physical_min)
  let maximum = number(definition.physical_max)
  self.data[record][signal].map(fn(value) raise EdfError {
    let fraction = (value - definition.digital_min).to_double() /
      (definition.digital_max - definition.digital_min).to_double()
    let calibrated = minimum * (1.0 - fraction) + maximum * fraction
    if calibrated != calibrated || calibrated - calibrated != 0.0 {
      raise Invalid("calibrated sample exceeds finite floating-point range")
    }
    calibrated
  })
}

///|
pub fn Recording::annotations(
  self : Recording,
  record : Int32,
) -> Array[Annotation] raise EdfError {
  if record < 0 || record >= self.data.length() {
    raise Invalid("record index outside recording")
  }
  let result : Array[Annotation] = []
  for channel in self.events[record] {
    for event in channel {
      if !event.texts.is_empty() {
        result.push({ ..event, texts: event.texts.copy(), })
      }
    }
  }
  result
}
