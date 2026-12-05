# Mixture composition and net analyte signal

Two questions come up when reference assays are scarce. **How much of each known ingredient is in this blend?** Direct and indirect iterative optimization technology (IOT and IIOT) estimate its composition. **How much of the target signal survives interference from the formulation?** Net analyte signal (NAS) isolates that spectral direction. NAS-SE compares the signed response along it with the error measured on independent blanks.

Run `demoMixtureSelectivity` in the development checkout for both workflows on the same synthetic blends. Spectra are rows throughout. These features were added after the packaged 0.14.0 release.

## Direct and indirect IOT

Let `S` hold one representative spectrum per ingredient and `X` hold mixture spectra in the same units and wavelength order. For every spectrum the solver minimizes the squared reconstruction error in `X = C*S + E` subject to nonnegative fractions that sum to one. These constraints apply during optimization. Normalizing an unconstrained fit afterward can give a different result. Direct IOT uses a measured library. Indirect IOT estimates the library by least squares from the known composition of calibration blends, then retains it. [Rish et al., sections 2.1–2.2](https://doi.org/10.1016/j.ijpharm.2025.125419)

```matlab
meta = struct('XAxis',wavelength,'XAxisUnits',"nm");
direct = patworks.regression.CLS(Algorithm="iot",PureSpectra=S,NJobs=1);
direct = direct.fit(S,Metadata=meta);
[fraction,detail] = direct.predict(Xtest,Metadata=meta);
predictedPercent = 100*fraction;
residualSpectra = detail.Residuals;

indirect = patworks.regression.CLS(Algorithm="iot",NJobs=1);
indirect = indirect.fit(Xcal,Ccal,Metadata=meta);
[fractionTest,detailTest] = indirect.predict(Xtest,Metadata=meta);
```

Use fractions on the 0–1 scale for `Ccal`. Each row must describe the complete recipe. A verified binary system with one reported percentage `p` can use `[p,100-p]/100`. For several excipients, substituting one remainder assumes its internal composition and spectral behavior are sufficiently stable. Indirect IOT requires a full-column-rank composition design. In both modes the spectra must have independent contrasts between components.

All spectra must share the same representation. A fixed linear wavelength transform preserves linear mixing. Row-wise normalization or SNV can change the relationship between fitted spectral weights and mass fractions. Check that relationship on weighed blends. Inspect residual spectra and `detail.QResiduals` alongside the composition. Closure returns fractions even for an unrepresented material, and a small residual alone cannot establish accuracy.

For indirect IOT or PLS, train within each calibration fold and keep repeat scans of a preparation together. For direct IOT, choose representative pure spectra independently of the final test blends. Compare errors at the intended reporting unit and concentration range. In a raw full-spectrum check using the Rish study's supplied partitions, RMSEP on high-loading test scans was 4.74 percentage points for direct IOT, 2.36 for indirect IOT and 2.27 for a one-component PLS baseline. At low loading the values were 3.65, 4.16 and 1.47. Both fitted methods used the same mixtures at each loading. These are raw-data baselines using all 1,001 wavelengths. The paper evaluates additional preprocessing and wavelength choices. [Study and supplementary data](https://doi.org/10.1016/j.ijpharm.2025.125419)

## NAS and the signal-to-error indicator

Collect four sets in the same spectral representation. The analyte-bearing reference fixes the unit signal. Background blanks define the interferent subspace. Separately acquired evaluation blanks estimate the error along the fitted direction. New samples supply the signals of interest. The two blank sets should represent the future sources of variation.

```matlab
m = patworks.detection.fitNetAnalyteSignal(reference,background, ...
    EvaluationBlanks=evaluationBlanks,Metadata=meta);
r = patworks.detection.applyNetAnalyteSignal(m,Xtest, ...
    Metadata=meta,ReturnNetSpectra=true);
perScan = table(r.Signal,r.SignalToError,VariableNames=["Signal","SignalToError"]);
plot(wavelength,m.NetReferenceSpectrum)
```

The fit uses an SVD of the uncentered background. It projects the mean reference onto the orthogonal complement to obtain the net vector `v`. The coefficient `b = v' / (v*v')` for row-vector `v` gives the reference a response of one. Each row's signal is `X*b`. The blank error is `sqrt(mean((evaluationBlanks*b).^2))`, retaining both blank offset and scatter. The ratio of the two is dimensionless. If the reference is a low-dose mixture, a score of one corresponds to its mean signal under this calibration. A concentration estimate needs additional evidence for linearity and scale. [Lorber, Faber and Kowalski on NAS](https://doi.org/10.1021/ac960862b) · [Skibsted et al. on the SE indicator](https://doi.org/10.1366/000370204322886591)

By default all numerically resolved background directions are removed. Set `NumBackgroundComponents` to a fixed rank when replicate noise would otherwise consume analyte information. Choose rank, preprocessing and wavelength windows using development preparations. Apply the selected settings to new blank lots and independently prepared positives. `ReferenceNetFraction` shows the fraction of the reference spectral norm left after projection, and `EvaluationBlankScores` lets you inspect systematic blank offset. A zero or numerically unresolved blank RMS gives `NaN` for SE. The signed signal remains available. A reference indistinguishable from the background raises an explicit error.

**Next experiment.** Challenge the same calibrated models across lots, probe presentations and several low concentration levels. Compare NAS-SE with false-positive and detection rates from independent preparations. Converting one SE value into a limit of detection or quantification assumes a response model and error behavior that need their own data. If mixture residual spectra repeatedly track a measured process condition, extended IOT adds explicit interference terms and is a sensible follow-on. [Detection performance](DETECTION_PERFORMANCE.md) · [Shi, Hermiller and García Muñoz on EIOT](https://doi.org/10.1002/aic.16417)
