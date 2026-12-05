%coffeeClassification - Classify coffee origins with a PLS-DA pipeline
%   Run this script section by section to explore the bundled coffee data,
%   learn preprocessing within training folds, and evaluate held-out rows.
%   The script leaves the fitted model and learnResult in the workspace.

%% Classify coffee origins from their spectral fingerprints
% This example follows the PATworks coffee classification notebook. The
% question is whether spectra can distinguish the three labelled origins:
% Brasil, Ethiopia, and Vietnam. PLS-DA works directly with these labels;
% there is no need to encode them as arbitrary numbers.
%
% We reserve a test set before fitting any preprocessing or PCA. Training
% folds choose the component count; the test set evaluates the final model.
% The fixed preprocessing recipe comes from the source notebook.
%
% These are brewed-coffee ATR-MIR spectra. Brewing methods also differ in
% this dataset, so this small example demonstrates classification within
% the supplied data rather than establishing a general origin assay.

coffeeSourceURL = "https://chemotools.org/learn/pls_classification.html";
coffeeInitialRngState = rng;

%% Load the spectra and reserve an untouched, stratified test set
% Rows are samples and columns are spectral variables. Matrix output gives
% numeric spectra, string labels, and the original column coordinates.
% The bundled coordinates are indices 0:1840, without physical units.
% makeSplits uses its own seeded stream and preserves the global RNG.

[coffeeSpectra,coffeeOrigins,coffeeInfo] = ...
    patworks.datasets.loadCoffee(Output="matrix");
coffeeOrigins = string(coffeeOrigins(:));
coffeePositions = coffeeInfo.Axis;
coffeeClasses = unique(coffeeOrigins,"sorted");
assert(isequal(size(coffeeSpectra),[60 1841]), ...
    'learn:CoffeeShape','Expected 60 spectra and 1841 variables.');
assert(all(isfinite(coffeeSpectra),"all"), ...
    'learn:CoffeeFinite','Coffee spectra must be finite.');

coffeeHoldout = patworks.modelSelection.makeSplits( ...
    size(coffeeSpectra,1),Method="holdout",Labels=coffeeOrigins, ...
    TestFraction=0.20,Seed=42);
coffeeTrainingRows = coffeeHoldout.TrainIndices;
coffeeTestRows = coffeeHoldout.TestIndices;
coffeeXTrain = coffeeSpectra(coffeeTrainingRows,:);
coffeeYTrain = coffeeOrigins(coffeeTrainingRows);
coffeeXTest = coffeeSpectra(coffeeTestRows,:);
coffeeYTest = coffeeOrigins(coffeeTestRows);
assert(isempty(intersect(coffeeTrainingRows,coffeeTestRows)), ...
    'learn:CoffeeOverlap','Training and test rows must be disjoint.');

%% Explore class counts and training spectra
% There are 20 samples per class. Stratification reserves four per class,
% leaving 48 training spectra and 12 test spectra. Only training spectra
% appear in the exploratory plots below.
%
% SpectraPlot applies the same categorical colormap used for the PCA views.
% Differences in baseline and overall intensity motivate preprocessing.

coffeeClassCounts = zeros(numel(coffeeClasses),3);
for coffeeClassIndex = 1:numel(coffeeClasses)
    coffeeClass = coffeeClasses(coffeeClassIndex);
    coffeeClassCounts(coffeeClassIndex,:) = [ ...
        sum(coffeeOrigins==coffeeClass), ...
        sum(coffeeYTrain==coffeeClass),sum(coffeeYTest==coffeeClass)];
end
coffeeCountTable = table(coffeeClasses,coffeeClassCounts(:,1), ...
    coffeeClassCounts(:,2),coffeeClassCounts(:,3), ...
    VariableNames={'Origin','Total','Training','Test'});
disp(coffeeCountTable)

coffeeExplorationFigure = figure('Visible','on','Units','pixels','DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    Name="Coffee: explore training data", ...
    Color="white",Position=[80 100 1200 440]);
coffeeExplorationLayout = tiledlayout(coffeeExplorationFigure,1,2, ...
    TileSpacing="compact",Padding="compact");
coffeeCountAxes = nexttile(coffeeExplorationLayout);
bar(coffeeCountAxes,coffeeClassCounts(:,2:3),"stacked");
coffeeCountAxes.XTick = 1:numel(coffeeClasses);
coffeeCountAxes.XTickLabel = coffeeClasses;
ylabel(coffeeCountAxes,"Number of spectra");
title(coffeeCountAxes,"A test set reserved within each origin");
legend(coffeeCountAxes,{"Training","Test"},Location="best");
grid(coffeeCountAxes,"on");

coffeeRawAxes = nexttile(coffeeExplorationLayout);
coffeeRawDisplay = patworks.plotting.SpectraPlot( ...
    coffeePositions,coffeeXTrain,ColorBy=coffeeYTrain, ...
    ColorMode="categorical",Colormap="tab10");
coffeeRawDisplay.render(coffeeRawAxes, ...
    Title="Raw spectra: training rows only", ...
    XLabel="Spectral position (bundled index)",YLabel="Absorbance (a.u.)", ...
    LineWidth=0.8);

%% Use two principal components for a training-only overview
% Center each variable without dividing by its standard deviation. Then
% fit a two-component PCA to the training rows. This picture summarizes
% variation; it does not choose the number of PLS-DA components.
%
% A fitted MATLAB value must be retained. fitTransform returns both the
% scores and the fitted pipeline, which can later project new spectra.

coffeeRawPcaTemplate = patworks.Pipeline({ ...
    patworks.preprocessing.StandardScaler(WithStd=false), ...
    patworks.decomposition.PCA(NumComponents=2)});
[coffeeRawScores,coffeeRawPca] = ...
    coffeeRawPcaTemplate.fitTransform(coffeeXTrain);

%% Assemble the notebook's preprocessing recipe
% SNV normalizes each spectrum. The 21-point linear Savitzky-Golay step
% calculates a first derivative: Derivative=1 matches the source recipe.
% RangeSelector keeps Python positions 10:1350, meaning 10 through 1349.
% MATLAB therefore uses Start=11 and End=1351, with End exclusive.
% Finally, center the retained variables without variance scaling.
%
% The factory creates an unfitted pipeline for each training fold. The
% preview fit here is for training-only graphics; cross-validation will
% create fresh pipelines and learn each fold's centering independently.

coffeeRecipe = struct('Window',21,'PolyOrder',1, ...
    'Start',11,'End',1351);
coffeePreprocessingFactory = @(recipe) patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.preprocessing.SavGol( ...
        Window=recipe.Window,PolyOrder=recipe.PolyOrder,Derivative=1), ...
    patworks.preprocessing.RangeSelector(Start=recipe.Start,End=recipe.End), ...
    patworks.preprocessing.StandardScaler(WithStd=false)});
coffeePreviewTemplate = coffeePreprocessingFactory(coffeeRecipe);
[coffeeProcessedTrain,coffeePreviewPreprocessing] = ...
    coffeePreviewTemplate.fitTransform(coffeeXTrain);
coffeeRetainedPositions = coffeePositions( ...
    coffeeRecipe.Start:coffeeRecipe.End-1);
assert(size(coffeeProcessedTrain,2)==1340 && ...
    all(isfinite(coffeeProcessedTrain),"all"), ...
    'learn:CoffeePreprocessing','Expected 1340 finite retained variables.');

coffeeProcessedPcaTemplate = patworks.decomposition.PCA(NumComponents=2);
[coffeeProcessedScores,coffeeProcessedPca] = ...
    coffeeProcessedPcaTemplate.fitTransform(coffeeProcessedTrain);
coffeePreprocessingFigure = figure('Visible','on','Units','pixels','DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    Name="Coffee: preprocessing and PCA", ...
    Color="white",Position=[100 120 1450 450]);
coffeePreprocessingLayout = tiledlayout(coffeePreprocessingFigure,1,3, ...
    TileSpacing="compact",Padding="compact");

coffeeRawPcaAxes = nexttile(coffeePreprocessingLayout);
coffeeRawScoresDisplay = patworks.plotting.ScoresPlot( ...
    coffeeRawScores,ColorBy=coffeeYTrain,ColorMode="categorical", ...
    Colormap="tab10");
coffeeRawScoresDisplay.render(coffeeRawPcaAxes, ...
    Title="Before preprocessing: training PCA",XLabel="PC1",YLabel="PC2");

coffeeProcessedAxes = nexttile(coffeePreprocessingLayout);
coffeeProcessedDisplay = patworks.plotting.SpectraPlot( ...
    coffeeRetainedPositions,coffeeProcessedTrain,ColorBy=coffeeYTrain, ...
    ColorMode="categorical",Colormap="tab10");
coffeeProcessedDisplay.render(coffeeProcessedAxes, ...
    Title="SNV, derivative, range cut, centering", ...
    XLabel="Spectral position (bundled index)", ...
    YLabel="Centered first derivative (index spacing)",LineWidth=0.8);

coffeeProcessedPcaAxes = nexttile(coffeePreprocessingLayout);
coffeeProcessedScoresDisplay = patworks.plotting.ScoresPlot( ...
    coffeeProcessedScores,ColorBy=coffeeYTrain,ColorMode="categorical", ...
    Colormap="tab10");
coffeeProcessedScoresDisplay.render(coffeeProcessedPcaAxes, ...
    Title="After preprocessing: training PCA",XLabel="PC1",YLabel="PC2");

%% Choose the PLS-DA component count inside stratified training folds
% Four validation folds each contain all three classes. No fold sees test
% rows. Balanced accuracy averages the recall of the three origins; one
% third is the chance level for uniform random guesses in this dataset.
%
% Compare one through six components. plsdaPathSearch fits preprocessing
% once per fold, then reuses a single PLS path for these component counts.
% This gives the same leading-component classification as separate native
% fits. Scale=false retains the center-only recipe above. Ties select the
% first candidate, so listing counts in ascending order prefers simplicity.

coffeeCvSplits = patworks.modelSelection.makeSplits( ...
    numel(coffeeYTrain),Method="stratified",Labels=coffeeYTrain, ...
    NumFolds=4,Seed=43);
for coffeeFoldIndex = 1:numel(coffeeCvSplits)
    coffeeFoldTrain = coffeeCvSplits(coffeeFoldIndex).TrainIndices;
    coffeeFoldValidation = coffeeCvSplits(coffeeFoldIndex).TestIndices;
    assert(numel(unique(coffeeYTrain(coffeeFoldTrain)))==numel(coffeeClasses) && ...
        numel(unique(coffeeYTrain(coffeeFoldValidation)))==numel(coffeeClasses), ...
        'learn:CoffeeFoldClasses','Every fold must retain every origin.');
end

coffeeComponentCandidates = 1:6;
coffeeSearch = patworks.modelSelection.plsdaPathSearch( ...
    coffeePreprocessingFactory,coffeeRecipe,coffeeComponentCandidates, ...
    coffeeXTrain,coffeeYTrain,Splits=coffeeCvSplits, ...
    ModelOptions=struct('Scale',false),Scoring="balancedAccuracy", ...
    ErrorAction="error",Refit=true);
disp(coffeeSearch.Results(:,{'NumComponents','MeanScore','Rank','Status'}))
fprintf('Selected %d PLS-DA components; CV balanced accuracy %.3f.\n', ...
    coffeeSearch.BestNumComponents,coffeeSearch.BestScore);

%% Apply the refitted winner to the test spectra once
% Refit=true has fitted a fresh winning pipeline to all 48 training rows.
% The test spectra now receive that fitted preprocessing and classifier.
% No test result is used to revise the recipe or component count.
%
% PLS-DA assigns the nearest class centroid in its fitted score space.
% predictProba applies a softmax to negative centroid distances. Despite
% the function name, these scores are not calibrated class probabilities.

coffeeWinningPipeline = coffeeSearch.BestEstimator;
coffeePredictedOrigins = coffeeWinningPipeline.predict(coffeeXTest);
coffeeFittedPreprocessing = coffeeWinningPipeline.Steps{1};
coffeeClassifier = coffeeWinningPipeline.Steps{2};
coffeeProcessedTest = coffeeFittedPreprocessing.transform(coffeeXTest);
coffeeSoftmaxScores = coffeeClassifier.predictProba(coffeeProcessedTest);
coffeeTestAccuracy = patworks.metrics.accuracy( ...
    coffeeYTest,coffeePredictedOrigins);
[coffeeTestBalancedAccuracy,coffeeTestDetails] = ...
    patworks.metrics.balancedAccuracy(coffeeYTest,coffeePredictedOrigins, ...
        ClassOrder=coffeeClasses);
[coffeeConfusion,coffeeConfusionOrder] = patworks.metrics.confusionMatrix( ...
    coffeeYTest,coffeePredictedOrigins,ClassOrder=coffeeClasses);
coffeeCvAccuracy = patworks.metrics.accuracy( ...
    coffeeYTrain,coffeeSearch.BestCV.OutOfFoldPredictions);
coffeeHeldOutResults = table(coffeeTestRows,coffeeYTest,coffeePredictedOrigins, ...
    VariableNames={'OriginalRow','ObservedOrigin','PredictedOrigin'});
disp(coffeeHeldOutResults)
fprintf('Held-out accuracy %.3f; balanced accuracy %.3f (%d spectra).\n', ...
    coffeeTestAccuracy,coffeeTestBalancedAccuracy,numel(coffeeYTest));

%% Read the validation curve, confusion matrix, and class scores together
% The curve uses training-fold results. The confusion matrix counts the
% untouched test rows, with observed origins in rows and predictions in
% columns. Each softmax bar corresponds to one row of the table above.
% A large score can express a preference without measuring its reliability.

coffeeValidationFigure = figure('Visible','on','Units','pixels','DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
    Name="Coffee: validate the classifier", ...
    Color="white",Position=[120 140 1450 450]);
coffeeValidationLayout = tiledlayout(coffeeValidationFigure,1,3, ...
    TileSpacing="compact",Padding="compact");
coffeeCvAxes = nexttile(coffeeValidationLayout);
plot(coffeeCvAxes,coffeeSearch.Results.NumComponents, ...
    coffeeSearch.Results.MeanScore,"-o",LineWidth=1.5);
hold(coffeeCvAxes,"on");
plot(coffeeCvAxes,coffeeSearch.BestNumComponents,coffeeSearch.BestScore, ...
    "p",MarkerSize=13,MarkerFaceColor=[255 127 14]/255, ...
    MarkerEdgeColor="black");
yline(coffeeCvAxes,1/numel(coffeeClasses),":","Uniform guess");
coffeeCvAxes.XTick = coffeeComponentCandidates;
xlim(coffeeCvAxes,[0.75 6.25]);
ylim(coffeeCvAxes,[0 1.05]);
xlabel(coffeeCvAxes,"PLS-DA components");
ylabel(coffeeCvAxes,"Mean fold balanced accuracy");
title(coffeeCvAxes,"Training folds choose the model");
grid(coffeeCvAxes,"on");

coffeeConfusionAxes = nexttile(coffeeValidationLayout);
imagesc(coffeeConfusionAxes,coffeeConfusion);
axis(coffeeConfusionAxes,"image");
colormap(coffeeConfusionAxes,patworks.plotting.internal.colorMap('viridis'));
coffeeConfusionAxes.XTick = 1:numel(coffeeConfusionOrder);
coffeeConfusionAxes.YTick = 1:numel(coffeeConfusionOrder);
coffeeConfusionAxes.XTickLabel = coffeeConfusionOrder;
coffeeConfusionAxes.YTickLabel = coffeeConfusionOrder;
xlabel(coffeeConfusionAxes,"Predicted origin");
ylabel(coffeeConfusionAxes,"Observed origin");
title(coffeeConfusionAxes,sprintf('Test accuracy %.1f%%', ...
    100*coffeeTestAccuracy));
coffeeConfusionColorbar = colorbar(coffeeConfusionAxes);
coffeeConfusionColorbar.Label.String = 'Number of spectra';
for coffeeObservedIndex = 1:numel(coffeeClasses)
    for coffeePredictedIndex = 1:numel(coffeeClasses)
        coffeeTextColor = "white";
        if coffeeConfusion(coffeeObservedIndex,coffeePredictedIndex) > ...
                max(coffeeConfusion,[],"all")/2
            coffeeTextColor = "black";
        end
        text(coffeeConfusionAxes,coffeePredictedIndex,coffeeObservedIndex, ...
            string(coffeeConfusion(coffeeObservedIndex,coffeePredictedIndex)), ...
            HorizontalAlignment="center",FontWeight="bold",Color=coffeeTextColor);
    end
end

coffeeScoreAxes = nexttile(coffeeValidationLayout);
coffeeScoreBars = bar(coffeeScoreAxes,coffeeSoftmaxScores,"stacked");
coffeeClassColors = patworks.plotting.getColorsFromLabels( ...
    coffeeClassifier.Classes,"tab10");
for coffeeClassIndex = 1:numel(coffeeScoreBars)
    coffeeScoreBars(coffeeClassIndex).FaceColor = ...
        coffeeClassColors(coffeeClassIndex,1:3);
end
ylim(coffeeScoreAxes,[0 1]);
xlabel(coffeeScoreAxes,"Held-out spectrum (table row)");
ylabel(coffeeScoreAxes,"Centroid softmax score");
title(coffeeScoreAxes,"Scores are not calibrated probabilities");
legend(coffeeScoreAxes,cellstr(coffeeClassifier.Classes),Location="best");

%% Retain a reproducible result for comparison and further learning
% The two-component PCA views explained the data visually. Cross-validation
% selected the classifier's component count independently. A new experiment
% could compare recipes within these same training folds; it should keep
% the test set reserved until the modelling choices are complete.
%
% The split is native and stratified, so its numerical scores need not
% match the source notebook's Python split. Check the workflow and recorded
% counts rather than expecting one particular accuracy value.

assert(all(isfinite(coffeeRawScores),"all") && ...
    all(isfinite(coffeeProcessedScores),"all") && ...
    all(isfinite(coffeeProcessedTest),"all") && ...
    all(isfinite(coffeeSoftmaxScores),"all") && ...
    all(isfinite(coffeeSearch.Results.MeanScore)), ...
    'learn:CoffeeFiniteOutputs','Model and validation outputs must be finite.');
assert(all(coffeeSearch.Results.Status=="passed") && ...
    all(ismember(coffeePredictedOrigins,coffeeClasses)) && ...
    max(abs(sum(coffeeSoftmaxScores,2)-1))<1e-12 && ...
    sum(coffeeConfusion,"all")==numel(coffeeYTest), ...
    'learn:CoffeeValidation','Classification outputs are inconsistent.');
assert(isequal(rng,coffeeInitialRngState), ...
    'learn:CoffeeRandomState','The script must preserve the global RNG.');

coffeeMetrics = struct('SpectraRows',size(coffeeSpectra,1), ...
    'VariablesBefore',size(coffeeSpectra,2), ...
    'VariablesAfter',size(coffeeProcessedTrain,2), ...
    'TrainingRows',numel(coffeeYTrain),'TestRows',numel(coffeeYTest), ...
    'ClassCount',numel(coffeeClasses),'Folds',numel(coffeeCvSplits), ...
    'NumComponents',coffeeSearch.BestNumComponents, ...
    'CVBalancedAccuracy',coffeeSearch.BestScore, ...
    'CVAccuracy',coffeeCvAccuracy,'TestAccuracy',coffeeTestAccuracy, ...
    'TestBalancedAccuracy',coffeeTestBalancedAccuracy, ...
    'Classes',coffeeClasses,'ConfusionCounts',coffeeConfusion, ...
    'PerClassRecall',coffeeTestDetails.ClassRecall);
patworks.internal.learn.styleFigures([coffeeExplorationFigure, ...
    coffeePreprocessingFigure,coffeeValidationFigure]);
learnResult = struct('Name',"coffeeClassification",'Status',"passed", ...
    'Metrics',coffeeMetrics,'SourceURL',coffeeSourceURL, ...
    'Figures',[coffeeExplorationFigure coffeePreprocessingFigure ...
        coffeeValidationFigure]);
disp(learnResult.Metrics)
