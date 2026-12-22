%[text] # A tour of the bundled datasets
%[text] PATworks ships seven public studies that load with one call and need no download: NIR spectra of beer, corn, pharmaceutical tablets, barley and straw, Raman-type spectra from glucose fermentations, and Fisher's iris measurements. `patworks.datasets.load(name)` returns each as a `patworks.SpectralData`: the spectra (samples in rows), their axis, the reference values, and a `Samples` table with one row per spectrum that says which split, instrument, batch or class it belongs to.
%[text] This sheet tours the studies and the handful of `SpectralData` functions that keep spectra, axis and metadata aligned while you slice them. Nothing here fits a model; the other Learn sheets start from these objects.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. What is in the box?
%[text] One row per study: its size, axis, first reference value and the extra columns of its `Samples` table.
names = ["beer", "corn", "tablets", "barley", "straw", "glucose", "iris"];
n = numel(names);
spectra = zeros(n, 1);
variables = zeros(n, 1);
axisRange = strings(n, 1);
response = strings(n, 1);
sampleColumns = strings(n, 1);
for k = 1:n
    s = patworks.datasets.load(names(k));
    spectra(k) = s.NumSamples;
    variables(k) = s.NumVariables;
    axisRange(k) = sprintf("%g-%g %s", min(s.Axis), max(s.Axis), s.AxisUnits);
    response(k) = s.responseLabel(1);
    sampleColumns(k) = strjoin(setdiff(string(s.Samples.Properties.VariableNames), "SampleID", "stable"), ", ");
end
table(names.', spectra, variables, axisRange, response, sampleColumns, 'VariableNames', ...
    ["Study", "Spectra", "NumVariables", "Axis", "Response", "SampleColumns"])
%%
%[text] ## 2. Anatomy of a SpectralData
%[text] Displaying a `SpectralData` gives a one-paragraph summary. The beer study has 40 calibration and 20 test beers in a `Role` column; the reference is original extract in % Plato. `Provenance` keeps the citation, so credit travels with the data.
beer = patworks.datasets.load("beer");
beer
head(beer.Samples)
beer.Provenance.Citation
%%
%[text] ## 3. Slice without losing track
%[text] `role` and `where` select rows by the `Samples` table, `rows` by index or logical mask, and `window` selects columns by axis value. Each returns a new `SpectralData` in which spectra, references, sample information and axis stay aligned, so there is no separate index vector to keep in sync. `double(d)` (or `d.X`) gives the plain matrix when a function wants one.
cal = beer.role("calibration");
strong = cal.rows(cal.Y > median(cal.Y));
nir = cal.window(1100, 1300);
table(["calibration"; "strong beers"; "1100-1300 nm"], ...
    [cal.NumSamples; strong.NumSamples; nir.NumSamples], ...
    [cal.NumVariables; strong.NumVariables; nir.NumVariables], ...
    'VariableNames', ["Subset", "Spectra", "NumVariables"])
%[text] Plots read labels and units from the object. `ColorBy` takes a response name, a `Samples` column or `"role"`.
patworks.plot.spectra(cal, ColorBy=cal.ResponseNames(1), Title="Beer calibration spectra");
patworks.plot.spectra(beer, ColorBy="role", Summary="mean", Title="Beer: calibration and test sets");
%%
%[text] ## 4. Two instruments: tablets and corn
%[text] Calibration transfer needs the same samples measured on more than one instrument. In tablets (IDRC 2002 shootout) the 460 test tablets appear once per instrument with the same `SampleID`; the mean spectra show the offset between the two spectrometers. The reference is the API content in mg, with an assay uncertainty of ±1.3 mg stored in `Info`.
tablets = patworks.datasets.load("tablets");
groupsummary(tablets.Samples, ["Role", "Instrument"])
tabletsTest = tablets.role("test");
patworks.plot.spectra(tabletsTest, ColorBy="Instrument", Summary="mean", ...
    Title="Tablets: the same 460 tablets on two instruments");
%[text] Corn (Cargill, distributed by Eigenvector Research) has 80 samples on three instruments and four reference values per sample: moisture, oil, protein and starch.
corn = patworks.datasets.load("corn");
corn.ResponseNames
patworks.plot.spectra(corn, ColorBy="Instrument", Summary="mean", Title="Corn: 80 samples on three instruments");
%%
%[text] ## 5. Growth environments and unassayed spectra: barley and straw
%[text] Barley (Munck and Møller Jespersen, University of Copenhagen) has 308 assayed spectra with protein references and a `GrowthLocation` code, plus 80 spectra without a reference (`Role` "unassayed", `Y` is `NaN`). Some sample codes were measured more than once; keep replicates together when you split for cross-validation. Straw (Lindedam, University of Copenhagen) has the same structure with 909 assayed and 203 unassayed spectra.
barley = patworks.datasets.load("barley");
groupsummary(barley.Samples, "Role")
patworks.plot.spectra(barley.role("calibration"), ColorBy=barley.ResponseNames(1), ...
    Title="Barley: assayed spectra");
%%
%[text] ## 6. Process runs: glucose
%[text] The glucose study has 728 spectra of 37 bioreactor batches (`Batch`) with a glucose reference each. Spectra of one batch resemble each other, so cross-validation should hold out whole batches; `glucoseMonitoring` shows how. The `Set` column is the group in which the batches were stored. It is no substitute for `Batch`: every batch of set 2 is also in set 1.
glucose = patworks.datasets.load("glucose");
groupsummary(unique(glucose.Samples(:, ["Set", "Batch"])), "Set")   % batches per set
patworks.plot.spectra(glucose, ColorBy="Set", Summary="mean", Title="Glucose: mean spectrum per set");
%%
%[text] ## 7. Classes: iris
%[text] Iris (Fisher 1936, UCI) is not spectral: four measurements in cm of 150 flowers in three species, stored in a `Class` column. It is small enough to check a classifier by hand.
iris = patworks.datasets.load("iris");
iris.Info.FeatureNames
groupsummary(iris.Samples, "Class")
%%
%[text] ## 8. Bring your own matrix
%[text] Data that `load` does not cover become a `SpectralData` in one call. The coffee set (60 ATR-MIR spectra of brewed coffee from three origins) comes from `loadCoffee` as a matrix and a label vector; adding the labels as a `Class` column is all it takes. Its axis is a column index, not a wavenumber. The same pattern works for `loadFermentationTrain` and for your own spectra.
[X, origin, coffeeInfo] = patworks.datasets.loadCoffee(Output="matrix");
coffee = patworks.SpectralData(X, Axis=coffeeInfo.Axis, AxisName="Position", ...
    Samples=table(string(origin(:)), 'VariableNames', "Class"), Name="coffee");
coffee
patworks.plot.spectra(coffee, ColorBy="Class", Summary="mean", Title="Coffee: mean spectrum per origin");

learnResult = struct('Name', "exploreDatasets", 'Status', "passed", ...
    'Metrics', struct('Studies', n, 'TotalSpectra', sum(spectra), ...
        'BeerCalibration', cal.NumSamples, 'TabletsTest', tabletsTest.NumSamples, ...
        'GlucoseBatches', numel(unique(glucose.Samples.Batch)), 'CoffeeSpectra', coffee.NumSamples));
%%
%[text] ## Recap
%[text] - `patworks.datasets.load(name)` returns a `SpectralData` holding the spectra (samples in rows), their axis, the reference values, provenance and a `Samples` table with one row per spectrum.
%[text] - `role`, `where`, `rows` and `window` return new objects in which spectra, references, sample information and axis stay aligned, so no separate index vector has to be kept in sync.
%[text] - The `Samples` table records the structure that validation must respect: instruments, replicate sample codes and fermentation batches that belong together when splitting, and classes.
%[text] - Data that `load` does not cover become a `SpectralData` in one call, and plots then read labels and units from the object.
%%
%[text] ## Try this
%[text] - Plot the corn spectra of one instrument coloured by oil: `patworks.plot.spectra(corn.where("Instrument", "m5"), ColorBy="oil")`.
%[text] - Use `window` to compare the visible (400–1098 nm) and NIR (1100–2496 nm) parts of the straw spectra.
%[text] - Build a `SpectralData` from `patworks.datasets.loadFermentationTrain(Output="matrix")`, with its glucose as `Y`, and plot it coloured by glucose.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
