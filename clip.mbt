///|
fn padded(value : Int32, width : Int32) -> String {
  let text = value.to_string()
  let output = StringBuilder()
  for _ in text.length()..<width {
    output.write_char('0')
  }
  output.write_string(text)
  output.to_string()
}

///|
fn days_in_month(year : Int32, month : Int32) -> Int32 {
  if month == 2 {
    if year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) {
      29
    } else {
      28
    }
  } else if month == 4 || month == 6 || month == 9 || month == 11 {
    30
  } else {
    31
  }
}

///|
fn shifted_header(header : Header, seconds : Int64) -> Header raise EdfError {
  let date = header.start_date.split(".").to_array()
  let time = header.start_time.split(".").to_array()
  if date.length() != 3 || time.length() != 3 {
    raise Invalid("invalid calendar date or time")
  }
  let mut day = integer(date[0].to_owned())
  let mut month = integer(date[1].to_owned())
  let yy = integer(date[2].to_owned())
  let mut year = if yy >= 85 { 1900 + yy } else { 2000 + yy }
  let hour = integer(time[0].to_owned())
  let minute = integer(time[1].to_owned())
  let second = integer(time[2].to_owned())
  if yy < 0 ||
    yy > 99 ||
    month < 1 ||
    month > 12 ||
    day < 1 ||
    day > days_in_month(year, month) ||
    hour < 0 ||
    hour > 23 ||
    minute < 0 ||
    minute > 59 ||
    second < 0 ||
    second > 59 {
    raise Invalid("invalid Gregorian EDF start date")
  }
  let total = (hour * 3600 + minute * 60 + second).to_int64() + seconds
  if total < 0L || total > 1000086400L {
    raise Limit("shifted calendar outside supported interval")
  }
  let mut remaining_days = (total / 86400L).to_int()
  while remaining_days > 0 {
    let remaining_month = days_in_month(year, month) - day
    if remaining_days <= remaining_month {
      day += remaining_days
      remaining_days = 0
    } else {
      remaining_days -= remaining_month + 1
      day = 1
      month += 1
      if month == 13 {
        month = 1
        year += 1
      }
    }
  }
  if year > 2084 {
    raise Limit("clip start date exceeds EDF 1985..2084 date window")
  }
  let clock = (total % 86400L).to_int()
  let months = [
    "JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV",
    "DEC",
  ]
  let recording = if header.recording.has_prefix("Startdate ") &&
    header.recording.length() >= 21 &&
    header.recording[10] >= '0' &&
    header.recording[10] <= '9' &&
    header.recording[12] == '-' &&
    header.recording[16] == '-' {
    "Startdate " +
    padded(day, 2) +
    "-" +
    months[month - 1] +
    "-" +
    year.to_string() +
    header.recording[21:].to_owned()
  } else {
    header.recording
  }
  {
    ..header,
    recording,
    start_date: padded(day, 2) +
    "." +
    padded(month, 2) +
    "." +
    padded(year % 100, 2),
    start_time: padded(clock / 3600, 2) +
    "." +
    padded(clock / 60 % 60, 2) +
    "." +
    padded(clock % 60, 2),
  }
}

///|
/// Select whole records and numeric channels; retain all annotation channels.
/// TALs stored in selected records retain duration and text, with a new origin.
pub fn Recording::clip(
  self : Recording,
  first : Int32,
  count : Int32,
  signals : Array[Int32],
) -> Recording raise EdfError {
  if first < 0 || count < 1 || first > self.data.length() - count {
    raise Invalid("clip record range outside recording")
  }
  let selected : Map[Int32, Bool] = Map([])
  for signal in signals {
    if signal < 0 ||
      signal >= self.signal_values.length() ||
      selected.get(signal) is Some(_) {
      raise Invalid("invalid or repeated selected signal")
    }
    selected[signal] = true
  }
  let indices : Array[Int32] = []
  let definitions : Array[Signal] = []
  for index, signal in self.signal_values {
    if selected.get(index) is Some(_) ||
      annotation_signal(self.header_value, signal) {
      indices.push(index)
      definitions.push(signal)
    }
  }
  if indices.is_empty() {
    raise Invalid("clip must retain at least one signal")
  }
  let onset = self.onsets[first]
  if self.header_value.format is Edf && onset % second != 0L {
    raise Invalid(
      "classic EDF clip begins at fractional second; EDF+ is required to express it",
    )
  }
  let shift = onset / second * second
  let header = shifted_header(self.header_value, shift / second)
  let records : Array[Array[Array[Int32]]] = []
  let events : Array[Array[Array[Annotation]]] = []
  for record in first..<(first + count) {
    records.push(indices.map(fn(i) { self.data[record][i].copy() }))
    events.push(
      indices.map(fn(i) raise EdfError {
        self.events[record][i].map(fn(event) raise EdfError {
          {
            ..event,
            onset_ns: shifted_onset(event.onset_ns, shift),
            texts: event.texts.copy(),
          }
        })
      }),
    )
  }
  create(header, definitions, records, events)
}
