///|
test "record count bounds are checked before nanosecond multiplication" {
  let baseline = example(Edf)
  let signals = [baseline.signal_values[0]]
  let data = Array::makei(185, fn(_) { [[-1000, -2, 0, 1000]] })
  let annotations : Array[Array[Array[Annotation]]] = Array::makei(185, fn(_) {
    [[]]
  })
  let header = { ..baseline.header_value, duration: "1", }
  let bytes = create(header, signals, data, annotations).encode().to_array()
  for i in 244..<252 {
    bytes[i] = b'9'
  }
  try read(Bytes::from_array(bytes[:])) |> ignore catch {
    Limit(_) => ()
    _ => fail("expected timeline limit")
  } noraise {
    _ => fail("overflowing timeline was accepted")
  }
  try
    create({ ..header, duration: "99999999", }, signals, data, annotations)
    |> ignore
  catch {
    Limit(_) => ()
    _ => fail("expected constructor timeline limit")
  } noraise {
    _ => fail("constructor accepted overflowing timeline")
  }
}

///|
test "record ends and rebased annotations retain the same exact bound" {
  assert_eq(record_end(999999999999999999L, 1L), timeline_limit)
  try record_end(999999999999999999L, 2L) |> ignore catch {
    Limit(_) => ()
    _ => fail("expected record end limit")
  } noraise {
    _ => fail("record end exceeded timeline limit")
  }
  let baseline = example(Discontinuous)
  let annotations = baseline.events.copy()
  annotations[1] = [
    [],
    [],
    [
      { onset_ns: 2000000000L, duration_ns: None, texts: [], },
      {
        onset_ns: -1000000000000000000L,
        duration_ns: None,
        texts: ["pre-record event"],
      },
    ],
  ]
  let recording = create(
    baseline.header_value,
    baseline.signal_values,
    baseline.data,
    annotations,
  )
  try recording.clip(1, 1, [0]) |> ignore catch {
    Limit(_) => ()
    _ => fail("expected shifted annotation limit")
  } noraise {
    _ => fail("clip accepted out-of-envelope annotation")
  }
}

///|
test "finite extreme calibrations retain a finite correct midpoint" {
  let baseline = example(Continuous)
  let signals = baseline.signal_values.copy()
  signals[0] = { ..signals[0], physical_min: "-1e308", physical_max: "1e308", }
  let recording = create(
    baseline.header_value,
    signals,
    baseline.data,
    baseline.events,
  )
  assert_eq(recording.physical(0, 0)[0], -1.0e308)
  assert_eq(recording.physical(0, 0)[2], 0.0)
  assert_eq(recording.physical(0, 0)[3], 1.0e308)
  signals[0] = { ..signals[0], physical_min: "1e308", physical_max: "-1e308", }
  let inverted = create(
    baseline.header_value,
    signals,
    baseline.data,
    baseline.events,
  )
  assert_eq(inverted.physical(0, 0)[2], 0.0)
  assert_eq(inverted.physical(0, 0)[0], 1.0e308)
}

///|
test "unrepresentable extrapolated physical samples fail explicitly" {
  let baseline = example(Continuous)
  let signals = baseline.signal_values.copy()
  signals[0] = { ..signals[0], physical_min: "-1e308", physical_max: "1e308", }
  let data = baseline.data.copy()
  data[0] = [[32767, 0, 0, 0], [42], []]
  let recording = create(baseline.header_value, signals, data, baseline.events)
  try recording.physical(0, 0) |> ignore catch {
    Invalid(_) => ()
    _ => fail("expected finite physical range diagnostic")
  } noraise {
    _ => fail("nonfinite physical samples were returned")
  }
}
