# Exploration: PCA scores and loadings

Use this module to look at structure in spectra before (or without) a
calibration: groups, trends, instrument or batch differences, odd samples.
PCA summarises the spectra in a few components; no reference values are
used.

## PCA with plots

```matlab
data = patworks.datasets.load("corn");            % 80 samples on three instruments
numComponents = 3;

template = patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.decomposition.PCA(NumComponents=numComponents)});
model = fit(template, data);                      % PCA centres the data itself

scoresPlot = patworks.plot.scores(model, data, ColorBy="Instrument");   % PC1 against PC2
scoresPlot.save("pca-scores.png");
patworks.plot.scores(model, data, Components=[2 3], ColorBy="Instrument");
patworks.plot.loadings(model, data, Components=1:2);   % spectral shape of each component
patworks.plot.scree(model);                            % explained variance per component
```

`ColorBy` takes a `Samples` column, a response name, `"role"` or `"y"`.
The coral ellipse on the scores plot is the 95 % limit of the plotted
components; `scoresPlot.Data.OutsideLimit` marks samples outside it.

## The numbers behind the plots

```matlab
pca = model.Steps{end};                           % the fitted PCA step
explained = 100 * pca.ExplainedVarianceRatio;     % percent per component
scores = transform(model, data);                  % samples-by-components matrix
scoreTable = table(data.SampleID, data.Samples.Instrument, scores(:, 1), scores(:, 2), ...
    VariableNames=["SampleID" "Instrument" "PC1" "PC2"]);
fprintf("PC1 to PC%d explain %.1f %% of the variance\n", numComponents, sum(explained));
```

`pca.XLoadings` is variables-by-components. `transform(model, newData)`
projects other samples onto the same components.

## How to read it

- Samples close together in the scores plot have similar spectra. Colour by
  every column you have (batch, instrument, day, the response): a grouping
  that follows instrument or day is a nuisance effect a calibration must
  handle.
- A loading shows which wavelengths drive that component. Broad, smooth
  loadings usually mean baseline or scatter; band-shaped loadings mean
  chemistry.
- Samples far from the rest deserve a look at their raw spectra
  ([diagnostics](diagnostics.md) gives T² and Q limits for PCA models too).

## Mistakes to avoid

- Reading PCA of raw spectra as chemistry when scatter dominates: compare
  with and without `patworks.preprocessing.SNV()`.
- Fitting PCA on calibration and test samples together when the PCA feeds a
  model or sets limits. For pure looking, all samples together is fine;
  say so in the script.
- Interpreting the sign of a component: scores and loadings can flip sign
  together without changing the model.
- Too many components: stop when the scree plot flattens and the loadings
  look like noise.
