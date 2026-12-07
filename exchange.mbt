///|
fn field(json : Json, name : String) -> Json raise EdfError {
  guard json is Object(object) else { raise Invalid("expected JSON object") }
  guard object.get(name) is Some(value) else {
    raise Invalid("missing field " + name)
  }
  value
}

///|
fn text(json : Json) -> String raise EdfError {
  guard json is String(value) else { raise Invalid("expected JSON string") }
  value
}

///|
fn array(json : Json) -> Array[Json] raise EdfError {
  guard json is Array(value) else { raise Invalid("expected JSON array") }
  value
}

///|
fn json_int(json : Json) -> Int32 raise EdfError {
  guard json is Number(value, ..) else {
    raise Invalid("expected JSON integer")
  }
  if value < -2147483648.0 ||
    value > 2147483647.0 ||
    value.to_int().to_double() != value {
    raise Invalid("JSON integer out of range")
  }
  value.to_int()
}

///|
pub fn Recording::to_json(
  self : Recording,
  samples~ : Bool = true,
) -> Json raise EdfError {
  let header = self.header_value
  let signals = self.signal_values.map(fn(s) {
    Json::object({
      "label": Json(s.label),
      "transducer": Json(s.transducer),
      "dimension": Json(s.dimension),
      "physical_min": Json(s.physical_min),
      "physical_max": Json(s.physical_max),
      "digital_min": Json(s.digital_min),
      "digital_max": Json(s.digital_max),
      "prefilter": Json(s.prefilter),
      "samples_per_record": Json(s.samples_per_record),
      "reserved": Json(s.reserved),
    })
  })
  let records = self.data.mapi(fn(record, channels) raise EdfError {
    let annotations = self.events[record].map(fn(events) {
      Json(
        events.map(fn(e) {
          Json::object({
            "onset": Json(format_seconds(e.onset_ns, signed=true)),
            "duration": match e.duration_ns {
              Some(value) => Json(format_seconds(value))
              None => Json::null()
            },
            "texts": Json(e.texts),
          })
        }),
      )
    })
    let physical : Array[Json] = []
    if samples {
      for i, signal in self.signal_values {
        physical.push(
          if annotation_signal(header, signal) {
            Json::null()
          } else {
            Json(self.physical(i, record))
          },
        )
      }
    }
    Json::object({
      "onset": Json(format_seconds(self.onsets[record], signed=true)),
      "digital": if samples {
        Json(channels)
      } else {
        Json::null()
      },
      "physical": Json(physical),
      "annotations": Json(annotations),
    })
  })
  Json::object({
    "ok": Json(true),
    "header": Json::object({
      "patient": Json(header.patient),
      "recording": Json(header.recording),
      "start_date": Json(header.start_date),
      "start_time": Json(header.start_time),
      "reserved": Json(header.reserved),
      "duration": Json(header.duration),
    }),
    "signals": Json(signals),
    "records": Json(records),
  })
}

///|
pub fn from_json(source : Json) -> Recording raise EdfError {
  let h = field(source, "header")
  let reserved = text(field(h, "reserved"))
  let format = if reserved.has_prefix("EDF+C") {
    Continuous
  } else if reserved.has_prefix("EDF+D") {
    Discontinuous
  } else {
    Edf
  }
  let header : Header = {
    patient: text(field(h, "patient")),
    recording: text(field(h, "recording")),
    start_date: text(field(h, "start_date")),
    start_time: text(field(h, "start_time")),
    reserved,
    duration: text(field(h, "duration")),
    format,
  }
  let signals = array(field(source, "signals")).map(fn(s) raise EdfError {
    Signal::{
      label: text(field(s, "label")),
      transducer: text(field(s, "transducer")),
      dimension: text(field(s, "dimension")),
      physical_min: text(field(s, "physical_min")),
      physical_max: text(field(s, "physical_max")),
      digital_min: json_int(field(s, "digital_min")),
      digital_max: json_int(field(s, "digital_max")),
      prefilter: text(field(s, "prefilter")),
      samples_per_record: json_int(field(s, "samples_per_record")),
      reserved: text(field(s, "reserved")),
    }
  })
  let records = array(field(source, "records"))
  let data = records.map(fn(r) raise EdfError {
    array(field(r, "digital")).map(fn(c) raise EdfError {
      array(c).map(fn(v) raise EdfError { json_int(v) })
    })
  })
  let events = records.map(fn(r) raise EdfError {
    array(field(r, "annotations")).map(fn(c) raise EdfError {
      array(c).map(fn(e) raise EdfError {
        let d = field(e, "duration")
        Annotation::{
          onset_ns: parse_seconds(text(field(e, "onset"))),
          duration_ns: if d is Null {
            None
          } else {
            Some(parse_seconds(text(d)))
          },
          texts: array(field(e, "texts")).map(fn(t) raise EdfError { text(t) }),
        }
      })
    })
  })
  create(header, signals, data, events)
}
