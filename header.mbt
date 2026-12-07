///|
fn signal_field(
  data : Bytes,
  signals : Int32,
  index : Int32,
  before : Int32,
  width : Int32,
) -> String raise EdfError {
  ascii(data, 256 + before * signals + index * width, width)
}

///|
fn read_header(data : Bytes) -> (Header, Array[Signal], Int32) raise EdfError {
  if data.length() < 256 || data.length() > 64000000 {
    raise Limit("file must be 256 bytes to 64 MB")
  }
  if ascii(data, 0, 8) != "0" {
    raise Invalid("expected EDF version 0 (16-bit samples)")
  }
  let ns = integer(ascii(data, 252, 4))
  if ns < 1 || ns > 256 {
    raise Limit("signal count must be 1..256")
  }
  if integer(ascii(data, 184, 8)) != 256 + ns * 256 {
    raise Invalid("inconsistent EDF header length")
  }
  let reserved = ascii(data, 192, 44)
  let format = if reserved.has_prefix("EDF+C") {
    Continuous
  } else if reserved.has_prefix("EDF+D") {
    Discontinuous
  } else {
    Edf
  }
  let header : Header = {
    patient: ascii(data, 8, 80),
    recording: ascii(data, 88, 80),
    start_date: ascii(data, 168, 8),
    start_time: ascii(data, 176, 8),
    reserved,
    duration: ascii(data, 244, 8),
    format,
  }
  if header.start_date.length() != 8 || header.start_time.length() != 8 {
    raise Invalid("EDF date and time require eight characters")
  }
  ignore(shifted_header(header, 0L))
  let duration = duration_ns(header)
  let signals : Array[Signal] = []
  let mut bytes_per_record = 0
  let mut ordinary = false
  let mut annotations = false
  for i in 0..<ns {
    let signal : Signal = {
      label: signal_field(data, ns, i, 0, 16),
      transducer: signal_field(data, ns, i, 16, 80),
      dimension: signal_field(data, ns, i, 96, 8),
      physical_min: signal_field(data, ns, i, 104, 8),
      physical_max: signal_field(data, ns, i, 112, 8),
      digital_min: integer(signal_field(data, ns, i, 120, 8)),
      digital_max: integer(signal_field(data, ns, i, 128, 8)),
      prefilter: signal_field(data, ns, i, 136, 80),
      samples_per_record: integer(signal_field(data, ns, i, 216, 8)),
      reserved: signal_field(data, ns, i, 224, 32),
    }
    if signal.samples_per_record < 1 || signal.samples_per_record > 1000000 {
      raise Limit("samples per signal record must be 1..1000000")
    }
    if signal.digital_min < -32768 ||
      signal.digital_max > 32767 ||
      signal.digital_min >= signal.digital_max {
      raise Invalid("digital calibration requires ordered 16-bit endpoints")
    }
    if number(signal.physical_min) == number(signal.physical_max) {
      raise Invalid("equal physical calibration endpoints")
    }
    if signal.label == "EDF Annotations" {
      if !(format is Edf) &&
        (signal.digital_min != -32768 || signal.digital_max != 32767) {
        raise Invalid(
          "EDF+ annotation digital endpoints must be -32768 and 32767",
        )
      }
      annotations = true
    } else {
      ordinary = true
      if duration == 0L && signal.samples_per_record != 1 {
        raise Invalid("zero-duration record has multisample signal")
      }
    }
    bytes_per_record += signal.samples_per_record * 2
    signals.push(signal)
  }
  match format {
    Edf =>
      if duration == 0L {
        raise Invalid("classic EDF record duration must be positive")
      }
    _ => {
      if !annotations {
        raise Invalid("EDF+ requires an annotation signal")
      }
      if bytes_per_record > 61440 {
        raise Limit("EDF+ record exceeds 61440 bytes")
      }
      if duration == 0L && ordinary && !(format is Discontinuous) {
        raise Invalid("zero-duration ordinary signals require EDF+D")
      }
    }
  }
  let header_size = 256 + ns * 256
  if header_size > data.length() ||
    (data.length() - header_size) % bytes_per_record != 0 {
    raise Invalid("truncated signal header or data record")
  }
  let declared = integer(ascii(data, 236, 8))
  let count = (data.length() - header_size) / bytes_per_record
  if declared != -1 && declared != count {
    raise Invalid("declared data-record count disagrees with file length")
  }
  (header, signals, count)
}
