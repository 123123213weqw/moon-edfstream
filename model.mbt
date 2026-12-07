///|
pub(all) suberror EdfError {
  Invalid(String)
  Limit(String)
} derive(Debug)

///|
pub(all) enum Format {
  Edf
  Continuous
  Discontinuous
} derive(Eq, Debug)

///|
pub(all) struct Header {
  patient : String
  recording : String
  start_date : String
  start_time : String
  reserved : String
  duration : String
  format : Format
} derive(Eq, Debug)

///|
pub(all) struct Signal {
  label : String
  transducer : String
  dimension : String
  physical_min : String
  physical_max : String
  digital_min : Int
  digital_max : Int
  prefilter : String
  samples_per_record : Int
  reserved : String
} derive(Eq, Debug)

///|
pub(all) struct Annotation {
  onset_ns : Int64
  duration_ns : Int64?
  texts : Array[String]
} derive(Eq, Debug)

///|
pub struct Recording {
  priv header_value : Header
  priv signal_values : Array[Signal]
  priv data : Array[Array[Array[Int]]]
  priv events : Array[Array[Annotation]]
  priv onsets : Array[Int64]
}

///|
pub fn Recording::header(self : Recording) -> Header { self.header_value }

///|
pub fn Recording::signals(self : Recording) -> Array[Signal] { self.signal_values.copy() }

///|
pub fn Recording::record_count(self : Recording) -> Int { self.data.length() }

///|
pub fn Recording::record_onsets_ns(self : Recording) -> Array[Int64] { self.onsets.copy() }
