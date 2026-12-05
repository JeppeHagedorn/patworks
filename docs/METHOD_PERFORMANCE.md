# Assess an analytical procedure

Start with the result you intend to report. A single scan, the mean of three scans of one preparation, and the mean of three independently prepared specimens have different precision. PATworks 0.15 assesses scan means on one preparation and keeps the original observations behind each result.

## Try a complete study

```matlab
d = demoMethodPerformance;
d.Assessment.TestedLevels
d.Assessment.Components
patworks.validation.methodPerformanceApp(d.Study,Units="mg/mL", ...
    SignalUnits="AU",IndependentUnit="Lab",ScansPerResult=3, ...
    Scope="intermediate",ProjectedErrorLimit=.9,BiasLimit=.3, ...
    LinearityLimit=.2,CheckLimit=.25);
```

Four simulated laboratories measure five reference concentrations. The fitted agreement slope is one and the mean signed error is zero. The low and high levels read 0.36 mg/mL high, and the center reads 0.36 mg/mL low. The residual plot exposes this curvature. Switch the precision scope or scans averaged in the app, then select **Apply**. The projected error interval changes. The actual report means and their errors stay tied to the scans that were acquired. One of two routine control measurements exceeds its ±0.25 mg/mL limit. The study, limits and signal are illustrative.

## Use your own results

```matlab
T = readtable("study.csv",TextType="string");
mapping = struct('Reference',"HPLC",'Result',"PAT",'ReportID',"SampleResult");
a = patworks.validation.assessMethodPerformance(T,ColumnMap=mapping, ...
    IndependentUnit="Batch",Units="mg/mL",Scope="intermediate", ...
    ScansPerResult=3,ErrorLimit=.8,PrecisionLimit=.25);
a.TestedLevels                         % Which tested levels meet the criteria?
a.Criteria                             % Which evidence and limits decided each row?
a.Design.Notes                         % Which effects need another experiment?
f = patworks.validation.plotMethodPerformance(a);
r = patworks.validation.writeMethodPerformanceReport(a,"results/study-01");
web(r.HTMLFile)
```

Use the same arguments with `patworks.validation.methodPerformanceApp` to explore the study. Calling the app with no arguments opens a file chooser. In a checkout, add the `examples` folder before running the demo. The assessment works on a table or table filename and uses base MATLAB. For model validation, supply external predictions or one appropriately held-out prediction per physical scan. Repeated CV appearances of the same scan do not constitute a replication experiment.

| Study field | Meaning |
| --- | --- |
| `Result`, `Reference` | One numeric PAT result and accepted reference per input row in the same units. Result is required. Use NaN for a missing value. For a precision-only study, supply a material `Level` in place of missing references. |
| `ScanID`, `ReportID` | ScanID is globally unique. Rows sharing a ReportID are averaged with equal weight. Reports receive equal weight in agreement analysis. Without ReportID each row is one reported result. A missing scan result leaves the report incomplete. |
| `Preparation`, `Day`, `Analyst`, `Instrument`, `Lab` | Supply the factors that were varied. Every ID must mean the same physical entity throughout the study. Encode nested IDs explicitly, e.g. “LabA-Day1” and “LabB-Day1”. Reuse an ID across groups only for a genuinely shared entity. A ReportID stays within a single set of these conditions. |
| `Level`, `Condition` | Level identifies common homogeneous material or equivalent material at a common target for precision contrasts. The default uses matching numeric references. An explicit material ID is valuable when distinct specimens at the same concentration can differ. Condition separates whole assessments, for example static and moving acquisition. |
| `Role`, `Signal` | Roles are `validation` (default), `low-level`, `blank` and `system-check`. Signal is an optional scalar instrument response in declared signal units, distinct from the reported concentration. |
| Independent unit | Set `IndependentUnit` to a named study column such as Batch, Lab or ReportID only when those units are independent for the intended claim. The same identifier must hold within a report. In mapped data use the canonical name after renaming. |

## Read precision at the right scope

The **Components** table gives the number of distinct factor levels, estimated variance and SD. The **Precision** table combines those contributions for the stated number of scans from one preparation.

| Precision scope | Variation represented |
| --- | --- |
| Scan | Repeat acquisition of the same prepared material under fixed conditions. |
| Repeatability | Fresh preparations under the same operating conditions and scan variation. |
| Intermediate | Repeatability plus studied within-laboratory changes in day, analyst and/or instrument. |
| Reproducibility | Variation across laboratories, together with the studied within-laboratory contributions. |

The model groups contrasts within material level and acquisition condition. For two scans, half the expected squared difference equals scan variance plus the variance of every random factor whose identity differs. The native estimator fits these averages by nonnegative least squares, weighting each pair-pattern mean by its pair count in the squared-error objective. It obtains the counts and sums through grouped contrasts without building a scan-by-scan matrix. The design can be crossed, nested or unbalanced. Additive independent effects and homogeneous within-scope variances are assumptions. Interactions and serially correlated scan errors require a different model. Absolute differences between deliberately different materials should never be treated as measurement error.

The number of averaged scans divides **only the scan variance**. An alias check evaluates each requested variance or sum against the observed design. If analyst and day always change together, their combined effect can still contribute to intermediate precision. Separate contributions require a crossed study, such as the same analysts measuring common material on multiple days. A one-lab study has no between-lab estimate. Missing factor IDs exclude the affected scan from precision, with counts recorded. A fitted component of zero is a boundary estimate. An unidentifiable component is NaN.

`NumSimulations` defaults to 200. The approximate precision intervals use percentile parametric bootstrap refits at the observed design with independent Gaussian effects and a local reproducible seed. More draws reduce Monte Carlo noise. Few independent laboratories or days still give weak uncertainty estimates. Zero-variance targets receive unavailable bounds. Use `NumSimulations=0` for point estimates alone. Use `PrecisionByLevel=true` to estimate precision independently at each tested reference level and use those estimates in projected error intervals. Pooling across levels otherwise assumes constant variance.

## Bias, accuracy and linearity

- **Bias** is reported result minus accepted reference, in result units. **Recovery** is 100 times mean result divided by reference and is undefined at zero. RMSE measures error magnitude. Each level also shows observed report SD, relative SD and counts. Relative measures are unstable near zero.
- **Agreement** fits reported result against reference by ordinary least squares. Slope, intercept, maximum absolute departure of the level means from the line, and the residual plot expose different issues. With independent replicated levels, a classical lack-of-fit F compares deviations of level means to pure error. It assumes independent, approximately normal observations with common error variance.
- **Reference uncertainty** matters. OLS treats reference concentrations as fixed. If both procedures have appreciable error, supply an independently justified `VarianceRatio` (PAT result error variance divided by reference error variance) for an additional Deming slope and intercept. Estimates assume a constant variance ratio and uncorrelated method errors. PAT-minus-reference errors include the uncertainty of the comparator.
- **Uncertainty of the mean.** Confidence intervals for level bias and the OLS coefficients use cluster sums, a finite-sample sandwich correction and a t critical value with independent-unit degrees of freedom. Coefficient intervals require at least three independent units and residual degrees of freedom. The effective evidence is the number of independent units, even when there are many scans.
- **Error of an individual result.** `FutureLower` and `FutureUpper` use a two-sided normal-theory t prediction interval including uncertainty in the mean. At each level, this requires at least two independent reports with one report per independent unit. It applies to the reporting protocol and population actually sampled. `ProjectedLower` and `ProjectedUpper` instead use the observed level bias plus or minus a normal coverage factor times the estimated SD for the chosen scope and scan count. These plug-in limits omit parameter-estimation uncertainty. Changing the projected protocol assumes its bias stays the same. Neither interval is a tolerance interval with an additional confidence guarantee.
- **Suitability.** Supply only criteria agreed for the study. `BiasLimit`, `ErrorLimit`, `ProjectedErrorLimit` and `CheckLimit` are symmetric absolute-error allowances. `PrecisionLimit` is a maximum SD. `LinearityLimit` applies to observed maximum level-mean departure (at least three concentrations). `SlopeLimits` and `InterceptLimits` are two-sided OLS bounds. A confidence interval overlapping a criterion boundary yields insufficient evidence. An individual-error criterion explicitly requires the entire error interval inside the allowance. `TestedLevels` identifies limiting characteristics at measured concentrations. Extending a claim between levels or beyond them requires scientific justification.

## Sensitivity, low concentrations and routine checks

Supply a measured `Signal` to quantify response per unit concentration. `Sensitivity.Slope` fits signal against reference using validation and low-level standards. `SignalResponse` gives the signal mean, dispersion and slope to the preceding concentration. A concentration-agreement slope near one answers a different question.

Independent blank reports supply signal SD. With a nonzero signal slope and positive blank SD, the preliminary DL and QL are 3.3 and 10 times that SD divided by absolute slope. Check the linear response and noise model near the lower limit. For quantitation, inspect `LowLevels` for actual low-level bias, precision and error. For multivariate estimator-domain sensitivity or classification detection probability, use the existing PATworks detection methods. [Detection performance](DETECTION_PERFORMANCE.md) · [Mixture and NAS guide](MIXTURE_SELECTIVITY.md)

`SystemChecks` retains each routine check, target, result, signed error and individual verdict. `SystemSuitability` summarizes missing and failed checks per condition. The method assessment and routine check decisions are reported separately. The HTML export includes the observed evidence, figures, settings and machine-readable tables. The MAT snapshot retains the full input observations and assessment.

The terminology and study design guidance follow the [ICH Q2(R2) guideline](https://database.ich.org/sites/default/files/ICH_Q2%28R2%29_Guideline_2023_1130_ErrorCorrection_2025.pdf), [NIST measurement variability guidance](https://www.itl.nist.gov/div898/handbook/mpc/section4/mpc44.htm) and [IUPAC definition of sensitivity](https://goldbook.iupac.org/terms/view/08124). The numerical estimators and example criteria above are PATworks implementation choices.
