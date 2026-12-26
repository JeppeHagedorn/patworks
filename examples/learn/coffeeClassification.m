%[text] # Coffee: classify the origin of brewed coffee with PLS-DA
%[text] Can a mid-infrared spectrum tell where the beans came from? The bundled coffee set has 60 ATR-MIR spectra of brewed coffee, 20 each from Brasil, Ethiopia and Vietnam (the source's spelling). PLS-DA finds latent variables that separate the classes and assigns each spectrum to the nearest class centre in that score space.
%[text] The workflow is the one every classifier needs: reserve a test set first, choose preprocessing and the number of latent variables inside the training set, and look at the test set once at the end. Brewing methods also differ in this small set, so a good result shows that the spectra separate these 60 coffees, not that origin can be assayed in general. (Adapted from the chemotools PLS classification tutorial.)
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the spectra into a SpectralData
%[text] `patworks.datasets.load` covers the regression studies; the coffee set comes as a matrix and a label vector from `loadCoffee`. Wrapping them in a `SpectralData` with a `Class` column takes one call, after which subsetting and plots keep labels and spectra aligned. The supplied axis is a column index (0 to 1840), not a wavenumber.
[X, origin, coffeeInfo] = patworks.datasets.loadCoffee(Output="matrix");
d = patworks.SpectralData(X, Axis=coffeeInfo.Axis, AxisName="Position", ...
    Samples=table(string(origin(:)), 'VariableNames', "Class"), Name="coffee", ...
    Info=struct('SignalLabel', "Absorbance (a.u.)"));
d
groupsummary(d.Samples, "Class")
%%
%[text] ## 2. Reserve a test set before anything else
%[text] A stratified holdout keeps 20 % of each origin aside: 12 test spectra, 48 for training. Only training spectra appear in the plots until section 6. The raw spectra already differ between origins, but also in baseline and overall level within an origin, which motivates preprocessing.
holdout = patworks.modelSelection.makeSplits(d.NumSamples, Method="holdout", ...
    Labels=d.Samples.Class, TestFraction=0.20, Seed=42);
trainSet = d.rows(holdout.TrainIndices);
test = d.rows(holdout.TestIndices);
patworks.plot.spectra(trainSet, ColorBy="Class", Title="Training spectra");
%%
%[text] ## 3. Does preprocessing make the origins easier to see?
%[text] Principal component scores give an unsupervised view: no labels are used to compute them, the colours are added afterwards. On the raw, mean-centred spectra the first two PCs mostly describe level and baseline differences.
rawPCA = fit(patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
    patworks.decomposition.PCA(NumComponents=2)}), trainSet);
patworks.plot.scores(rawPCA, trainSet, ColorBy="Class", Title="PCA of raw spectra");
%[text] The recipe from the source tutorial: SNV removes the level of each spectrum, a 21-point first-derivative Savitzky-Golay filter removes the baseline, the range selector keeps axis positions 10 to 1350 (with `Axis=`, `Start` and `End` are axis values and both ends are kept) and mean centring finishes. After it, the origins should form much tighter groups.
prepFactory = @(~) patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.preprocessing.SavGol(Window=21, PolyOrder=1, Derivative=1), ...
    patworks.preprocessing.RangeSelector(Start=10, End=1350, Axis=d.Axis), ...
    patworks.preprocessing.MeanCenter()});
prep = prepFactory([]);
prepPCA = fit(patworks.Pipeline([prep.Steps, {patworks.decomposition.PCA(NumComponents=2)}]), trainSet);
patworks.plot.scores(prepPCA, trainSet, ColorBy="Class", Title="PCA after preprocessing");
%%
%[text] ## 4. How many latent variables?
%[text] Four stratified folds of the training spectra, each containing all three origins, compare PLS-DA with 1 to 6 LVs. The preprocessing is refitted in every fold. The score is balanced accuracy, the mean of the per-class recalls; a classifier that guesses scores about 1/3.
cvSplits = patworks.modelSelection.makeSplits(trainSet.NumSamples, Method="stratified", ...
    Labels=trainSet.Samples.Class, NumFolds=4, Seed=43);
search = patworks.modelSelection.plsdaPathSearch(prepFactory, struct('Name', "SNV + SG21 d1 + range + MC"), ...
    1:6, trainSet.X, trainSet.Samples.Class, Splits=cvSplits, ModelOptions=struct('Scale', false), ...
    Scoring="balancedAccuracy");
patworks.plot.cvCurve(search);
fprintf("Chosen: %d LVs, cross-validated balanced accuracy %.2f\n", search.BestNumComponents, search.BestScore);
%%
%[text] ## 5. Fit the final model
%[text] Refit the same pipeline on all 48 training spectra with the chosen number of LVs. The pipeline ends in a classifier, so `fit` takes the labels from the `Class` column of the training set. Its latent-variable scores show how the classes separate in the space where PLS-DA makes its decision; colours are the true origins.
model = fit(patworks.Pipeline([prep.Steps, ...
    {patworks.classification.PLSDA(NumComponents=search.BestNumComponents, Scale=false)}]), trainSet);
% A score plot needs two latent variables; if one LV was chosen, show a 2-LV view of the same pipeline.
scoreModel = model;
if search.BestNumComponents < 2
    scoreModel = fit(patworks.Pipeline([prep.Steps, {patworks.classification.PLSDA(NumComponents=2, Scale=false)}]), trainSet);
end
patworks.plot.scores(scoreModel, trainSet, ColorBy="Class", Ellipse=false, Title="PLS-DA scores of the training set");
%%
%[text] ## 6. One look at the test set
%[text] The 12 test spectra now meet the fitted model for the first time. Rows of the confusion matrix are the true origins, columns the predicted ones; the diagonal holds the correct assignments.
patworks.plot.confusion(model, test);
predicted = predict(model, test);
classes = unique(d.Samples.Class);
testAccuracy = patworks.metrics.accuracy(test.Samples.Class, predicted);
testBalanced = patworks.metrics.balancedAccuracy(test.Samples.Class, predicted, ClassOrder=classes);
table(test.SampleID, test.Samples.Class, string(predicted), 'VariableNames', ["Sample", "Origin", "Predicted"])
%[text] With 12 test spectra each mistake moves the accuracy by about 8 percentage points, so read the result as "few or many errors", not as a precise rate.
%%
%[text] ## 7. How clear-cut are the assignments?
%[text] PLS-DA assigns each spectrum to the nearest class centre in score space. Plotting the distance to two class centres (a Coomans-style plot) shows whether a test spectrum is clearly closer to one of them or sits near the dotted boundary, where a small change in the spectrum could flip the assignment.
patworks.plot.classScores(model, test, Classes=classes(1:2).');

learnResult = struct('Name', "coffeeClassification", 'Status', "passed", ...
    'Metrics', struct('Spectra', d.NumSamples, 'Variables', d.NumVariables, ...
        'TrainingRows', trainSet.NumSamples, 'TestRows', test.NumSamples, ...
        'ClassCount', numel(classes), 'Folds', numel(cvSplits), ...
        'NumComponents', search.BestNumComponents, 'CVBalancedAccuracy', search.BestScore, ...
        'TestAccuracy', testAccuracy, 'TestBalancedAccuracy', testBalanced));
%%
%[text] ## Recap
%[text] - Reserve a stratified test set first, choose the preprocessing and the number of latent variables by cross-validation inside the training set, and look at the test set once at the end.
%[text] - PCA scores are computed without the labels, so colouring them by class is an unsupervised check of whether preprocessing makes the classes form tighter groups.
%[text] - Balanced accuracy is the mean of the per-class recalls (guessing gives about 1/3 with three classes); with 12 test spectra each mistake moves the accuracy by about 8 percentage points.
%[text] - PLS-DA assigns each spectrum to the nearest class centre in score space; a class-distance plot shows which spectra sit near the boundary, where a small change could flip the assignment.
%%
%[text] ## Try this
%[text] - Compare `classes(2:3)` in section 7: which pair of origins is hardest to tell apart?
%[text] - Drop the derivative from `prepFactory` and rerun sections 3 and 4. Does the cross-validated accuracy follow what the PCA plots suggest?
%[text] - Try `patworks.classification.SIMCA(NumComponents=2)` in section 5: SIMCA models each class separately and may assign a spectrum to no class at all.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
