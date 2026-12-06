# Native analytical review contracts

This maintained folder retains the native DS/PDS/EPO contracts from the earlier
chemometrics opportunity review. It contains `NativeReviewContractsTest` and
its small `+plsreview` data/path/RNG helpers. Inputs are deterministic generated
numeric matrices. No external PLS_Toolbox or DataSet engine,
measured company data or downloaded dataset is needed.

The tests participate in normal recursive discovery through
`runPATworksTests` and the release quality gates. For a focused report:

```matlab
addpath('tools')
report = runPLSReview;
```

The historical runner name remains, but `Mode="native"` is now its default
and only supported mode. `Mode="vendor"` raises `patworks:review:NativeOnly` before
changing caller state. The native runner checks strict case discovery,
analysis errors, source hashes, JUnit results and explicit incomplete/failure
counts. It restores the caller's path, folder, figures and exact random stream
handle/state. Callable-path isolation is distinct from physically uninstalling
products.

## Independent mathematical contracts

| Contract | Independent oracle |
| --- | --- |
| Direct standardization | A known instrument map reconstructs unseen source spectra. Calibration row order leaves predictions unchanged, and the unfitted template remains unchanged. |
| Training-only application | New spectra cannot change the learned transfer map or calibration statistics. |
| Piecewise direct standardization | Known affine paired spectra recover held-out truth in both dense/band storage and both supported scaling modes. |
| External parameter orthogonalization | A known nuisance direction is removed while an orthogonal signal and calibration mean are preserved. |

These are bounded contracts for the native transfer implementations, not
proof of every possible option, chemistry or instrument-transfer use case.
Fit transfer maps on justified paired standards, retain input axes/order and
reserve independent evaluation rows. Applying a calibrated map does not
recalibrate it on new samples.

## Earlier review history

The original 13 November 2026 suite also contained vendor-only sample-selection,
GLSW, MCR, contribution and interval-search comparisons. Those test classes,
the `+plsreview/vendor.m` provider helper and obsolete developer probes/builders
are retired outside maintained test discovery under
`artifacts/migration_r2026b/retired_vendor`. Earlier sealed releases and research
reports retain their original source identities and measured results.

Current native GLSW, mixtures, contributions, interval selection,
robust models, N-PLS and MLPCA have separate implementation/test guides; see
[release status](../../docs/history/RELEASE.md). Historical external-engine parity does
not establish the current native algorithm's numerical behavior, convergence
or held-out performance.
