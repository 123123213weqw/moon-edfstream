///|
fn example(format : Format) -> Recording raise EdfError {
  let reserved = match format {
    Edf => "vendor metadata"
    Continuous => "EDF+C instrument=demo"
    Discontinuous => "EDF+D instrument=demo"
  }
  let header : Header = {
    patient: "X X X X",
    recording: "Startdate 31-DEC-2024 X X demo",
    start_date: "31.12.24",
    start_time: "23.59.59",
    reserved,
    duration: "0.5",
    format,
  }
  let first : Signal = {
    label: "ECG demo",
    transducer: "synthetic",
    dimension: "mV",
    physical_min: "-2",
    physical_max: "2",
    digital_min: -1000,
    digital_max: 1000,
    prefilter: "none",
    samples_per_record: 4,
    reserved: "device opaque",
  }
  let second : Signal = {
    ..first,
    label: "temperature",
    dimension: "degC",
    samples_per_record: 1,
  }
  let annotation : Signal = {
    ..first,
    label: "EDF Annotations",
    digital_min: -32768,
    digital_max: 32767,
    samples_per_record: 64,
  }
  let signals = if format is Edf {
    [first, second]
  } else {
    [first, second, annotation]
  }
  let records : Array[Array[Array[Int32]]] = []
  let events : Array[Array[Array[Annotation]]] = []
  for r in 0..<3 {
    let onset = if format is Discontinuous {
      r.to_int64() * 2000000000L
    } else {
      r.to_int64() * 500000000L
    }
    records.push(
      if format is Edf {
        [[-1000, -2, 0, 1000], [42]]
      } else {
        [[-1000, -2, 0, 1000], [42], []]
      },
    )
    events.push(
      if format is Edf {
        [[], []]
      } else {
        [
          [],
          [],
          [
            { onset_ns: onset, duration_ns: None, texts: [], },
            {
              onset_ns: onset + 1L,
              duration_ns: Some(100000001L),
              texts: ["校准✓", "stimulus"],
            },
          ],
        ]
      },
    )
  }
  create(header, signals, records, events)
}

///|
test "exact decimal timing and signed extreme formatting" {
  assert_eq(parse_seconds("+123.000000001"), 123000000001L)
  assert_eq(format_seconds(-1L, signed=true), "-0.000000001")
  assert_eq(format_seconds(-9223372036854775807L - 1L), "-9223372036.854775808")
  assert_eq(format_seconds(1000000000L), "1")
  try parse_seconds("1.0000000001") |> ignore catch {
    Limit(_) => ()
    _ => fail("expected Limit")
  } noraise {
    _ => fail("precision must be explicit")
  }
}

///|
test "continuous calibration, independent rates and metadata roundtrip" {
  let file = example(Continuous)
  let decoded = read(file.encode())
  for i, expected in [-2.0, -0.004, 0.0, 2.0] {
    assert_true((decoded.physical(0, 0)[i] - expected).abs() < 1.0e-12)
  }
  assert_eq(decoded.digital(1, 2), [42])
  assert_eq(decoded.signals()[0].reserved, "device opaque")
  assert_eq(decoded.record_onsets_ns(), [0L, 500000000L, 1000000000L])
  assert_eq(decoded.annotations(1)[0].texts, ["校准✓", "stimulus"])
  assert_eq(decoded.annotations(1)[0].onset_ns, 500000001L)
  assert_eq(decoded.encode(), file.encode())
}

///|
test "discontinuous clip rebases calendar and preserves gap and annotation duration" {
  let file = example(Discontinuous)
  let clipped = file.clip(1, 2, [1])
  assert_eq(clipped.header().start_date, "01.01.25")
  assert_eq(clipped.header().start_time, "00.00.01")
  assert_eq(clipped.record_onsets_ns(), [0L, 2000000000L])
  assert_eq(clipped.signals().length(), 2)
  assert_eq(clipped.annotations(0)[0].onset_ns, 1L)
  assert_eq(clipped.annotations(0)[0].duration_ns, Some(100000001L))
  assert_eq(clipped.digital(0, 1), [42])
}

///|
test "classic EDF and unknown record count remain readable" {
  let original = example(Edf)
  let bytes = original.encode().to_array()
  bytes[236] = b'-'
  bytes[237] = b'1'
  let reloaded = read(Bytes::from_array(bytes[:]))
  assert_eq(reloaded.record_count(), 3)
  assert_eq(reloaded.clip(2, 1, [0]).record_onsets_ns(), [0L])
  try reloaded.clip(1, 1, [0]) |> ignore catch {
    Invalid(_) => ()
    _ => fail("expected Invalid")
  } noraise {
    _ => fail("classic fractional origin cannot be represented")
  }
}

///|
test "truncation, duplicate signal selection and wrong timing fail cleanly" {
  let file = example(Continuous)
  let bytes = file.encode()
  try read(bytes[:bytes.length() - 1].to_owned()) |> ignore catch {
    Invalid(_) => ()
    _ => fail("expected Invalid")
  } noraise {
    _ => fail("truncated file accepted")
  }
  try file.clip(0, 1, [0, 0]) |> ignore catch {
    Invalid(_) => ()
    _ => fail("expected Invalid")
  } noraise {
    _ => fail("duplicate signal accepted")
  }
  let changed = file.events.copy()
  changed[1] = [
    [],
    [],
    [{ onset_ns: 600000000L, duration_ns: None, texts: [], }],
  ]
  try
    create(file.header_value, file.signal_values, file.data, changed) |> ignore
  catch {
    Invalid(_) => ()
    _ => fail("expected Invalid")
  } noraise {
    _ => fail("EDF+C gap accepted")
  }
}

///|
test "TAL padding, UTF8 and annotation capacity are validated" {
  try read_tals(b"+0\x14x\x14\x00\x01") |> ignore catch {
    Invalid(_) => ()
    _ => fail("expected Invalid")
  } noraise {
    _ => fail("bad padding accepted")
  }
  try read_tals(b"+0\x14\xFF\x14\x00") |> ignore catch {
    Invalid(_) => ()
    _ => fail("expected Invalid")
  } noraise {
    _ => fail("bad UTF8 accepted")
  }
  try
    write_tals([{ onset_ns: 0L, duration_ns: Some(-1L), texts: ["test"], }], 64)
    |> ignore
  catch {
    Invalid(_) => ()
    _ => fail("expected Invalid")
  } noraise {
    _ => fail("negative duration accepted")
  }
  try
    write_tals([{ onset_ns: 0L, duration_ns: None, texts: ["test"], }], 3)
    |> ignore
  catch {
    Limit(_) => ()
    _ => fail("expected Limit")
  } noraise {
    _ => fail("overcapacity accepted")
  }
}

///|
test "caller mutation of accessors cannot alter stored samples or TALs" {
  let file = example(Continuous)
  let samples = file.digital(0, 0)
  samples[0] = 77
  let events = file.annotations(0)
  events[0].texts[0] = "changed"
  assert_eq(file.digital(0, 0)[0], -1000)
  assert_eq(file.annotations(0)[0].texts[0], "校准✓")
  let copy = from_json(file.to_json())
  assert_eq(copy.encode(), file.encode())
}

///|
test "a shared timekeeping and stimulus TAL retains exact capacity" {
  let bytes = b"+0\x14\x14stimulus\x14\x00"
  let decoded = read_tals(bytes)
  assert_eq(decoded.length(), 2)
  assert_true(decoded[0].texts.is_empty())
  assert_eq(decoded[1].texts, ["stimulus"])
  assert_eq(write_tals(decoded, bytes.length()), bytes)
}
