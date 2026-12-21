# Exploration: PCA scores and loadings

Look at structure in spectra before (or without) a calibration: groups,
trends, instrument or batch differences, odd samples. PCA summarises the
spectra in a few components without reference values.

## PCA with plots

```matlab
data = patworks.datasets.load("corn");   % 80 samples on three instruments
numComponents = 3;

template = patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.decomposition.PCA(NumComponents=numComponents)});
model = fit(template, data);   % PCA centres the data itself

scoresPlot = patworks.plot.scores(model, data, ColorBy="Instrument");   % PC1 against PC2
scoresPlot.save("pca-scores.png");
patworks.plot.scores(model, data, Components=[2 3], ColorBy="Instrument");
patworks.plot.loadings(model, data, Components=1:2);   % spectral shape of each component
patworks.plot.scree(model);   % explained variance per component
```

`ColorBy` takes a `Samples` column, a response name, `"role"` or `"y"`.
The coral ellipse on the scores plot is the 95 % limit of the plotted
components; `scoresPlot.Data.OutsideLimit` marks samples outside it.

## The numbers behind the plots

```matlab
pca = model.Steps{end};   % the fitted PCA step
explained = 100 * pca.ExplainedVarianceRatio;   % percent per component
scores = transform(model, data);   % samples-by-components matrix
scoreTable = table(data.SampleID, data.Samples.Instrument, scores(:, 1), scores(:, 2), ...
    VariableNames=["SampleID" "Instrument" "PC1" "PC2"]);
fprintf("PC1 to PC%d explain %.1f %% of the variance\n", numComponents, sum(explained));
```

`pca.XLoadings` is variables-by-components. `transform(model, newData)`
projects other samples onto the same components.

## How to read it

- Close scores mean similar spectra. Colour by every column (batch,
  instrument, day, the response): grouping by instrument or day is a
  nuisance effect a calibration must handle.
- A loading shows which wavelengths drive its component: broad and smooth
  usually means baseline or scatter, band-shaped means chemistry.
- Look at the raw spectra of samples far from the rest
  ([diagnostics](diagnostics.md) gives T² and Q limits for PCA too).

For incomplete rows, see [missing-data](missing-data.md) before fitting.

## Mistakes to avoid

- Reading PCA of raw spectra as chemistry when scatter dominates: compare
  with and without `patworks.preprocessing.SNV()`.
- PCA on calibration and test samples together when it feeds a model or
  sets limits. For pure looking all samples is fine; say so.
- Interpreting a component's sign: scores and loadings can flip together.
- Too many components: stop when the scree plot flattens and loadings look
  like noise.
