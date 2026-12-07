"""Cross-check EDF read/write and record crops against independent edfio."""

from datetime import date, time
import hashlib
import json
import os
from pathlib import Path
import random
import subprocess
import sys
import tempfile

import edfio
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
MOON = os.environ.get("MOON_BIN", "moon")


def main():
    subprocess.run([MOON, "build", "--target", "js", "--deny-warn"], cwd=ROOT, check=True)
    cli = ROOT / "_build/js/debug/build/cmd/main/main.js"

    def run(*args, valid=True):
        result = subprocess.run(["node", str(cli), *map(str, args)], cwd=ROOT,
                                capture_output=True, text=True, encoding="utf-8", timeout=90)
        answer = json.loads(result.stdout)
        assert (result.returncode == 0) == valid, (args, answer, result.stderr)
        assert answer["ok"] == valid, answer
        return answer

    def compare(path):
        own = run("read", path)
        reference = edfio.read_edf(path)
        channels = [i for i, s in enumerate(own["signals"]) if s["label"] != "EDF Annotations"]
        assert len(channels) == reference.num_signals
        count = 0
        error = 0.0
        for index, reference_signal in zip(channels, reference.signals, strict=True):
            samples = np.concatenate([np.asarray(r["digital"][index]) for r in own["records"]])
            physical = np.concatenate([np.asarray(r["physical"][index]) for r in own["records"]])
            assert np.array_equal(samples, reference_signal.digital)
            difference = float(np.max(np.abs(physical - reference_signal.data)))
            assert difference < 1e-9, difference
            error = max(error, difference)
            count += len(samples)
        annotations = [
            (float(event["onset"]) - float(own["records"][0]["onset"]), None if event["duration"] is None else float(event["duration"]), text)
            for record in own["records"] for channel in record["annotations"]
            for event in channel for text in event["texts"]
        ]
        assert sorted(annotations) == sorted(tuple(a) for a in reference.annotations)
        return own, {"samples": count, "max_physical_error": error, "annotations": len(annotations)}

    provenance = json.loads((ROOT / "fixtures/provenance.json").read_text())
    public_path = ROOT / "fixtures/test-generator.edf"
    assert hashlib.sha256(public_path.read_bytes()).hexdigest() == provenance["sha256"]
    output = ROOT / "_build/verification"
    output.mkdir(parents=True, exist_ok=True)
    report = {"reference": f"edfio {edfio.__version__}", "public_fixture": provenance}
    with tempfile.TemporaryDirectory(prefix="edf-", dir=output) as directory:
        work = Path(directory)
        original, report["public_decode"] = compare(public_path)
        run("roundtrip", public_path, work / "public-roundtrip.edf")
        _, report["public_roundtrip"] = compare(work / "public-roundtrip.edf")
        crop = work / "cropped.edf"
        run("clip", public_path, crop, 12, 3, "0,4")
        cropped, report["public_crop"] = compare(crop)
        assert len(cropped["records"]) == 3
        assert cropped["header"]["start_time"] == "12.57.14"
        run("clip", public_path, crop, 0, 1, "0", valid=False)

        rng = random.Random(20261207)
        comparisons = []
        for case in range(12):
            rate = 8 + case
            digital = np.asarray([rng.randint(-30000, 30000) for _ in range(rate * 3)], dtype=np.int16)
            signals = [edfio.EdfSignal.from_digital(digital, rate, label=f"signal {case}",
                       physical_range=(-20.0, 70.0), digital_range=(-32768, 32767),
                       physical_dimension="uV", transducer_type="simulated")]
            slow = np.asarray([10, 20, -10, -20, 0, 11], dtype=np.int16)
            signals.append(edfio.EdfSignal.from_digital(slow, 2, label="slow", physical_range=(-10, 10)))
            reference = edfio.Edf(signals, starttime=time(23, 59, 59, 125000),
                recording=edfio.Recording(startdate=date(2024, 12, 31)), data_record_duration=1,
                annotations=[edfio.EdfAnnotation(0.25, 0.5, "校准✓"), edfio.EdfAnnotation(2.5, None, "stimulus")])
            path = work / f"reference-{case}.edf"
            reference.write(path)
            decoded, record = compare(path)
            rewritten = work / f"moon-{case}.edf"
            request = work / f"request-{case}.json"
            request.write_text(json.dumps(decoded, ensure_ascii=False), encoding="utf-8")
            run("write", request, rewritten)
            _, second = compare(rewritten)
            assert second == record
            comparisons.append(record)
        report["reference_written_cases"] = len(comparisons)
        report["reference_written_samples"] = sum(c["samples"] for c in comparisons)

        # Discontinuous model and exact TAL timestamps use an independent binary
        # check because edfio refuses EDF+D as a supported reading boundary.
        discontinuous = original
        discontinuous["header"]["reserved"] = "EDF+D custom instrument metadata"
        discontinuous["records"] = discontinuous["records"][:3]
        for index, record in enumerate(discontinuous["records"]):
            record["annotations"][-1] = [{"onset": f"+{index * 3}.000000001", "duration": None, "texts": []}]
        request = work / "gaps.json"
        request.write_text(json.dumps(discontinuous), encoding="utf-8")
        run("write", request, work / "gaps.edf")
        gaps = run("read", work / "gaps.edf")
        assert [r["onset"] for r in gaps["records"]] == ["+0.000000001", "+3.000000001", "+6.000000001"]
        run("clip", work / "gaps.edf", work / "gaps-clip.edf", 1, 2, "0")
        clipped = run("read", work / "gaps-clip.edf")
        assert [r["onset"] for r in clipped["records"]] == ["+0.000000001", "+3.000000001"]
        assert clipped["header"]["start_time"] == "12.57.05"
        raw = (work / "gaps-clip.edf").read_bytes()
        ns = int(raw[252:256]); header = int(raw[184:192])
        capacities = [int(raw[256 + 216 * ns + i * 8:256 + 216 * ns + (i + 1) * 8]) for i in range(ns)]
        record_size = sum(capacities) * 2
        annotation_offset = capacities[0] * 2
        for record in range(2):
            offset = header + record_size * record + annotation_offset
            expected = f"+{record * 3}.000000001".encode() + b"\x14\x14\0"
            assert raw[offset:offset + len(expected)] == expected
        report["discontinuous_exact_ns_and_clip"] = True

        mutations = [b"", public_path.read_bytes()[:-1], b"\xff" + public_path.read_bytes()[1:]]
        for index, mutation in enumerate(mutations):
            path = work / f"invalid-{index}.edf"
            path.write_bytes(mutation)
            run("inspect", path, valid=False)
        report["invalid_files_rejected"] = len(mutations)
    report["status"] = "passed"
    (output / "verification.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
