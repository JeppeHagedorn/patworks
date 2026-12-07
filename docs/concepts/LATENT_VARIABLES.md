# Reading a latent-variable model

**The idea.** PLS and PCR do not regress the response on hundreds of
correlated wavelengths directly. They first compress the spectra into a few
*latent variables* (LVs), and the prediction is a linear function of those.
Each part of a fitted model answers a different question:

| Part | Size | Answers |
| --- | --- | --- |
| Scores `XScores` (T) | samples × LVs | Where is each sample along each LV? Groups, trends, outliers |
| Loadings `XLoadings` (P) | variables × LVs | Which spectral shape does each LV stand for? |
| Weights `XWeights` (W) | variables × LVs | Which combination of variables was chosen to covary with the response? |
| Response loadings `YLoadings` (q) | responses × LVs | How much of the response each LV carries |
| Regression vector `Coef` (b) | responses × variables | The net effect of every variable on the prediction |

The prediction runs through the scores: centre a spectrum, project it onto
the LVs to get its scores, and combine the scores with `YLoadings`. The
regression vector is that chain collapsed into one vector, which is why it
mixes all LVs and is the hardest part to read.

## See it

```matlab
d = patworks.datasets.load("beer");
cal = d.role("calibration");
model = fit(patworks.regression.PLS(NumComponents=3), cal);

T = model.XScores;                 % 40 x 3
gram = T.' * T;                    % the scores of different LVs are uncorrelated
offDiagonal = max(abs(gram - diag(diag(gram))), [], "all") / max(diag(gram));

% The prediction goes through the scores ...
throughScores = model.YMean + T * model.YLoadings.';
% ... and the regression vector is the same chain in one step.
b = model.XRotations * model.YLoadings.';      % variables x 1, equals model.Coef.'

fprintf("Largest score correlation term: %.1e\n", offDiagonal);
fprintf("Response variance explained by LV 1..3: %s\n", mat2str(cumsum(model.ExplainedYVarianceRatio), 3));
fprintf("Spectral variance explained by LV 1..3: %s\n", mat2str(cumsum(model.ExplainedXVarianceRatio), 3));
```

The scores of different LVs are uncorrelated (the off-diagonal terms are at
rounding level), so a score plot of LV 1 against LV 2 shows two independent
views of the samples. `throughScores` equals `predict(model, cal)`, and `b`
equals `model.Coef.'`: the regression vector is the rotations (the weights
expressed for the original, undeflated spectra) times the response loadings.
The first LV often explains far more of the spectra than of the response, or
the reverse; the two explained-variance rows answer different questions.

## How to read each part

- **Scores first.** Plot LV 1 against LV 2, coloured by the response and by
  metadata (batch, day, instrument). Structure that follows a batch rather
  than the response is variation the model has to work around.
- **Loadings and weights for chemistry.** A loading is the spectral shape
  of an LV, comparable with known band positions. Weights show which
  variables were used to build the LV. They are similar for the first LV and
  can differ more for later ones, which describe what is left after the
  earlier LVs were removed.
- **The regression vector last.** It contains the analyte signal *and* the
  contrast that cancels interferents, so it often has sharp positive and
  negative features where neither the analyte nor the interferent has a
  band. A noisy regression vector usually means too many LVs. Read it for
  where the model looks, not as a spectrum of the analyte.
- **Explained variance is not prediction.** A high share of response
  variance explained on the calibration set says how well the model fits,
  not how well it predicts. Choose the number of LVs by cross-validation
  ([Optimism](OPTIMISM.md)).

<details>
<summary>The algebra in one place</summary>

With centred spectra X (n × p) and response y, A LVs give scores
T = X·R, where R = W·(PᵀW)⁻¹ are the rotations. The response loadings are
q = (TᵀT)⁻¹Tᵀy, and the prediction is ŷ = ȳ + T·q = ȳ + X·(R·q). So the
regression vector is b = R·q, and a new spectrum x is predicted as
ȳ + (x − x̄)·b. Because the scores are orthogonal, q is the set of
separate regressions of y on each score, and each LV's share of the
response variance is qₐ²·tₐᵀtₐ / yᵀy.

</details>

## In PATworks

- `patworks.regression.PLS`: `XScores`, `XLoadings`, `XWeights`,
  `XRotations`, `YLoadings`, `Coef`, `Intercept`, the explained-variance
  ratios, and `transform(model, X)` for the scores of new samples. `PCR`
  has scores and loadings too (its LVs are principal components of X).
- Plots: `patworks.plot.scores`, `loadings` (`Kind="weights"` for the weights),
  `coefficients`, `scree`, `innerRelation`, `biplot`; the
  `patworks.inspector.PLSInspector` links them.
- Variable importance with uncertainty: `featureSelection.VIPSelector`,
  `modelSelection.bootstrapPLS` ([Uncertainty](../UNCERTAINTY.md)).

## Further reading

- [Models](../MODELS.md) and [Diagnostics](../DIAGNOSTICS.md) guides.
- Wold S., Sjöström M., Eriksson L. (2001). PLS-regression: a basic tool of
  chemometrics. *Chemometrics and Intelligent Laboratory Systems* 58,
  109–130.
- de Jong S. (1993). SIMPLS: an alternative approach to partial least squares
  regression. *Chemometrics and Intelligent Laboratory Systems* 18, 251–263.
- Kjeldahl K., Bro R. (2010). Some common misunderstandings in chemometrics.
  *Journal of Chemometrics* 24, doi:10.1002/cem.1346. Includes the
  interpretation of component models such as PLS.
