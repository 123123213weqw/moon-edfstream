# MoonEdfStream

MoonEdfStream is a pure MoonBit EDF and EDF+ signal-record interchange library. It decodes calibrated signals with different sample rates, preserves continuous and discontinuous record timelines, reads UTF-8 event annotations and exports independently readable EDF. Record and channel selection preserves sample integers, calibration, signal metadata and the selected records' event lists.

## Run the examples

Use MoonBit 0.10.15+943464bfa or newer and Node.js 22 or newer. Commands run at the repository root. Output directories must exist and output files must be new.

```sh
moon update
moon run cmd/main --target js -- inspect fixtures/test-generator.edf
moon run cmd/main --target js -- write examples/gapped-signals.json _build/gapped.edf
moon run cmd/main --target js -- clip _build/gapped.edf _build/selected.edf 1 2 0
moon run cmd/main --target js -- read _build/selected.edf
```

`read` returns header metadata, signal definitions, digital and calibrated physical samples, raw-header-relative record onsets and per-channel TALs. `inspect` omits sample arrays. `write` consumes the JSON schema produced by `read`. `roundtrip input.edf new.edf` exports a canonical EDF. `clip input.edf new.edf first count 0,2` selects whole records and signal indices in their original order. All annotation channels accompany the selected records. `none` selects annotation channels alone for EDF+.

The example records begin at 0, 2 and 4 seconds with a 0.5-second duration. Selecting records 1 and 2 advances the file start from 2024-12-31 23.59.59 to 2025-01-01 00.00.01, while retaining the gap, event text and nanosecond offsets. Annotations stored in selected records retain their original durations, including events whose onset lies outside that record.

## Use as a library

```sh
moon add 123123213weqw/moon_edfstream@0.1.0
```

Import `123123213weqw/moon_edfstream` as `@edf` in the consumer's `moon.pkg`.

```moonbit
fn select_record(bytes : Bytes) -> Bytes raise @edf.EdfError {
  let recording = @edf.read(bytes)
  let samples = recording.physical(0, 0)
  ignore(samples)
  recording.clip(0, 1, [0]).encode()
}
```

`create` accepts a header, signal definitions, per-record digital arrays and per-record/per-channel annotation lists. It validates and owns the resulting recording. Sample and annotation accessors return copies. `parse_seconds` and `format_seconds` exchange decimal seconds and exact `Int64` nanoseconds. EDF+ annotation and record onset values are relative to the integer-second header start. Some readers expose times relative to the first sample instead, so the verifier accounts for the first-record fractional onset when comparing annotations.

## Format and resource envelope

The codec handles EDF, EDF+C and EDF+D, 16-bit two's-complement samples, per-channel sampling rates and calibration, multiple annotation channels, annotation-only EDF+, UTF-8 TALs, unknown record count `-1`, and opaque reserved header fields. Encoding preserves model semantics and significant metadata with canonical whitespace and decimal time spelling.

Record times and event times have at most nine fractional decimal digits and an absolute bound of 1,000,000,000 seconds. Decimal values outside that precision are rejected. The file size limit is 64 MB, signal count 256, samples per signal record 1,000,000 and TAL count per annotation record 10,000. EDF+ records have the standard 61,440-byte limit. Calendar operations cover the EDF 1985–2084 date window. Cropping classic EDF to a fractional-second start is rejected because its header cannot retain that subsecond origin. EDF+ retains fractional origins through TAL timekeeping.

Operations load bounded complete recordings in memory. Input conversion covers EDF's 16-bit layout. BDF, compression, sample resampling and clinical interpretation are outside the format target. The public fixture contains generated calibration signals.

## Verification

```sh
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
python -m pip install -r scripts/requirements.txt
python scripts/verify.py
```

The independent `edfio 0.4.18` comparison checks 1,320,000 digital samples from the pinned public EDF, their calibrated physical values and annotations, exports the recording and opens it again in edfio. Twelve externally generated mixed-rate EDF+ recordings are imported and rewritten through JSON. The discontinuous nanosecond case is additionally checked directly against the emitted binary TALs. Verification writes `_build/verification/verification.json`. Four-backend CI includes Native execution on Linux.

[Format specifications](https://www.edfplus.info/specs/index.html) · [Third-party sources](THIRD_PARTY.md) · [Concise proposal](docs/proposal.md) · [Full proposal](docs/proposal-full.md)
