///|
pub(all) suberror EdfError {
  Invalid(String)
  Limit(String)
}

///|
pub(all) enum Format {
  Edf
  Continuous
  Discontinuous
}

///|
pub(all) struct Header {
  patient : String
  recording : String
  start_date : String
  start_time : String
  reserved : String
  duration : String
  format : Format
}

///|
pub(all) struct Signal {
  label : String
  transducer : String
  dimension : String
  physical_min : String
  physical_max : String
  digital_min : Int32
  digital_max : Int32
  prefilter : String
  samples_per_record : Int32
  reserved : String
}

///|
pub(all) struct Annotation {
  onset_ns : Int64
  duration_ns : Int64?
  texts : Array[String]
}

///|
pub struct Recording {
  priv header_value : Header
  priv signal_values : Array[Signal]
  priv data : Array[Array[Array[Int32]]]
  priv events : Array[Array[Array[Annotation]]]
  priv onsets : Array[Int64]
}

///|
pub fn Recording::header(self : Recording) -> Header {
  self.header_value
}

///|
pub fn Recording::signals(self : Recording) -> Array[Signal] {
  self.signal_values.copy()
}

///|
pub fn Recording::record_count(self : Recording) -> Int32 {
  self.data.length()
}

///|
pub fn Recording::record_onsets_ns(self : Recording) -> Array[Int64] {
  self.onsets.copy()
}
