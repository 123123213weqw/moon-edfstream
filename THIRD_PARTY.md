# Sources and attribution

Core implementation is independently written in MoonBit under Apache-2.0. MoonBit core provides byte, string, UTF-8 and JSON primitives. Node.js adapts file reads, atomic creation of a new output and process status.

EDF and EDF+ layouts, calibration and timekeeping derive from the published specifications maintained by their authors. The implemented format target and operational limits appear in README. [EDF specification](https://www.edfplus.info/specs/edf.html) · [EDF+ specification](https://www.edfplus.info/specs/edfplus.html)

`fixtures/test-generator.edf` is copied from PyEDFlib commit `870e42b20a3fd1cc4fa1bbbf60f8f934ee36e71d`. The fixture consists of synthetic calibration waveforms. Its hash and source are in `fixtures/provenance.json`, and the original BSD license is retained at `fixtures/PYEDFLIB-LICENSE`. [Pinned fixture](https://github.com/holgern/pyedflib/blob/870e42b20a3fd1cc4fa1bbbf60f8f934ee36e71d/pyedflib/data/test_generator.edf)

`edfio 0.4.18` and NumPy are independent test-only references. No Python reference is called by the MoonBit library or command line. The numerical comparison checks calibrated physical values with a tolerance because equivalent floating-point formulas can round differently. EDF+D binary timekeeping is verified separately because edfio's supported reading target covers continuous EDF. [edfio repository](https://github.com/the-siesta-group/edfio)

The bounded read-only ecology search on 2026-12-07 did not find an EDF semantic reader/writer among the inspected MoonCakes search results. This is a recorded search observation. The package's contribution is the calibrated record model, exact event timeline and file interchange workflow.
