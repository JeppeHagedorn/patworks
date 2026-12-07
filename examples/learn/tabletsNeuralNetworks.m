%[text] # Tablets: do neural networks add anything to PLS, and where does the compression belong?
%[text] A full NIR spectrum has hundreds of strongly correlated variables, and a calibration set has tens to a few hundred samples. Neural networks and kernel models have far more freedom than PLS, so on raw spectra they can fit noise as easily as chemistry. The usual remedy is to compress first: a PCA or PLS step turns every spectrum into a handful of scores, and the nonlinear model sees only those. This lesson builds such models for the active ingredient (API) of intact tablets. It shows where the compression has to sit for cross-validation to stay honest, tunes the number of scores together with the network, and compares the result with plain PLS, with a support vector regression on the same scores, with other ways to compress, and with a convolutional network that reads the spectra themselves.
%[text] Data: the public IDRC 2002 tablet shootout (Foss NIRSystems Multitab spectra, 600–1898 nm, API in mg; distributed via Eigenvector Research). 195 calibration tablets are few for a neural network, so PLS is the model to beat and the question is open. Every network below uses `Backend="native"` (base MATLAB, no toolbox), a small architecture and short training: teaching settings, not tuned ones.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Data, test set and folds
%[text] The 195 calibration tablets were measured on instrument 1. The 460 test tablets measured on the same instrument stay untouched until section 9. Four shuffled folds are fixed before anything is fitted, and every model below is cross-validated on these same folds, so their errors can be compared tablet by tablet.
d = patworks.datasets.load("tablets");
cal = d.role("calibration");
test = d.role("test");
test = test.where("Instrument", 1);
folds = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=4, Seed=1);
patworks.plot.spectra(cal, ColorBy="API", Title="Calibration tablets, instrument 1");
fprintf("%d calibration and %d test tablets, %d wavelengths, API %.0f-%.0f mg, reference uncertainty ± %.1f mg\n", ...
    cal.NumSamples, test.NumSamples, cal.NumVariables, min(cal.Y), max(cal.Y), d.Info.ReferenceUncertainty);
%%
%[text] ## 2. The model to beat: PLS
%[text] SNV removes the scatter differences between tablets, and `plsPathSearch` scores 1 to 10 latent variables (LVs) on the four folds. `ScoreTolerance=0.1` keeps the fewest LVs whose RMSECV is within 0.1 mg of the best. The same model is then cross-validated once more with `crossValidate`, which returns one out-of-fold prediction per tablet for the paired comparisons later; its RMSECV must agree with the search's.
plsSearch = patworks.modelSelection.plsPathSearch(@(~) patworks.preprocessing.SNV(), ...
    struct('Name', "SNV"), 1:10, cal, Splits=folds, ScoreTolerance=0.1, NJobs=1);
numLVs = plsSearch.BestNumComponents;
patworks.plot.cvCurve(plsSearch, Title="PLS after SNV: RMSECV against latent variables");
plsTemplate = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=numLVs)});
plsCV = patworks.modelSelection.crossValidate(plsTemplate, cal, Splits=folds, NJobs=1);
fprintf("PLS with %d LVs: RMSECV %.3f mg (search: %.3f mg)\n", numLVs, plsCV.Score, plsSearch.BestScore);
%%
%[text] ## 3. Scores in front of a network: one pipeline
%[text] A PLS model is also a compression step. Inside a `Pipeline` it hands its X scores to the next step instead of predicting, so the multilayer perceptron (MLP) at the end sees `numLVs` numbers per tablet, not 650. The MLP standardises its inputs (`Scale=true` is its default), which matters here because the first PLS scores have a much larger variance than the later ones. It sets aside a tenth of the rows it is given to stop training early; with four folds that is about 15 tablets, so the stopping epoch is itself noisy.
%[text] The function below builds the unfitted pipeline for a number of scores, a number of hidden units and a seed. The seed fixes the initial weights, the early-stopping rows and the shuffling, so the same seed gives the same model.
scoresThenNet = @(numScores, units, seed) patworks.Pipeline({ ...
    patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=numScores), ...
    patworks.regression.MLP(HiddenLayerSizes=units, Activation="tanh", LearningRate=0.01, ...
        MaxEpochs=150, Backend="native", Seed=seed)});
firstCV = patworks.modelSelection.crossValidate(scoresThenNet(numLVs, 8, 11), cal, Splits=folds, NJobs=1);
fprintf("%d PLS scores into an MLP with 8 hidden units: RMSECV %.3f mg (PLS alone %.3f mg)\n", ...
    numLVs, firstCV.Score, plsCV.Score);
%[text] Because the whole pipeline is the model, `crossValidate` refits SNV, the PLS step and the network on the training tablets of every fold. The held-out tablets take no part in choosing the PLS weights, in the scaling of the scores or in the early stopping.
%%
%[text] ## 4. Tune the number of scores and the network together
%[text] The PLS optimum of section 2 is a starting point, not the answer. Linear PLS spends extra LVs on bending a straight model around a curved relation, so a nonlinear model may need fewer scores; it may also need more, when a direction that does not help a linear fit carries the curvature. The number of scores is therefore a setting of the whole model and belongs in the same search as the size of the network. `gridSearch` cross-validates every combination on the four folds, refitting the compression each time.
candidates = patworks.modelSelection.parameterGrid(struct( ...
    'NumScores', unique(max(numLVs + [-2 0 2], 1)), 'HiddenUnits', [4 16]));
tuned = patworks.modelSelection.gridSearch(@(p) scoresThenNet(p.NumScores, p.HiddenUnits, 11), ...
    candidates, cal, Splits=folds, NJobs=1);
patworks.plot.tuning(tuned, cal, Title="PLS scores into an MLP: RMSECV");
numScores = tuned.BestParameters.NumScores;
numUnits = tuned.BestParameters.HiddenUnits;
fprintf("Chosen: %d scores into %d hidden units, RMSECV %.3f mg (best of %d candidates; PLS alone %.3f mg)\n", ...
    numScores, numUnits, tuned.BestScore, numel(candidates), plsCV.Score);
%[text] Read the heatmap along both directions. If the score changes more along the scores axis than along the hidden-units axis, the compression matters more than the size of the network. The chosen RMSECV is the best of several noisy estimates and therefore optimistic; `coffeeSVMTuning` shows how nested cross-validation measures that.
%%
%[text] ## 5. A kernel model on the same scores, and what leaks when the scores come first
%[text] Support vector regression (SVR) with a Gaussian kernel takes the place of the network in the same pipeline. It also standardises its inputs by default and has no random start, so it gives the same answer every time. Its settings here are fixed, not tuned.
kernelModel = patworks.regression.SVR(BoxConstraint=10, Epsilon=0.05, NJobs=1);
svrTemplate = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=numScores), kernelModel});
svrCV = patworks.modelSelection.crossValidate(svrTemplate, cal, Splits=folds, NJobs=1);
%[text] Now the mistake the pipeline prevents. The scores are computed once from all 195 tablets, and only the SVR is cross-validated on that score matrix. Every held-out tablet's API value has then helped to choose the PLS weights that produce its own scores.
compressAll = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.PLS(NumComponents=numScores)}), cal);
allScores = transform(compressAll, cal.X);
leakyCV = patworks.modelSelection.crossValidate(kernelModel, allScores, cal.Y, Splits=folds, NJobs=1);
fprintf("SVR on %d PLS scores: RMSECV %.3f mg with the compression inside the folds, %.3f mg with scores computed first\n", ...
    numScores, svrCV.Score, leakyCV.Score);
%[text] Expect the second number to be the lower one, and expect the gap to be small here: 195 tablets pin down a few PLS directions well, so leaving a quarter of them out changes the weights little (on one data set the order can even reverse by chance). The gap grows with more components and fewer samples, and nothing in the leaking number tells you how large it is. With a PCA step the scores do not use the API values, but the mean spectrum and the loadings are still estimated with the held-out tablets included. The rule is the same for every compression: it is part of the model, so it goes inside the pipeline.
%%
%[text] ## 6. Which compression? PLS scores, PCA scores or autoencoder codes
%[text] Three steps can produce the handful of inputs. PLS scores are chosen for covariance with the API. PCA scores describe the largest variation in the spectra, whether or not it has to do with the API. An autoencoder is a network trained to reproduce the spectra through a narrow layer; its codes are a nonlinear, unsupervised compression. Each one is followed by the same SVR, with the same number of inputs and the same folds, so that only the compression differs.
compressionNames = ["PLS scores"; "PCA scores"; "Autoencoder codes"];
compressions = {patworks.regression.PLS(NumComponents=numScores), ...
    patworks.decomposition.PCA(NumComponents=numScores), ...
    patworks.decomposition.Autoencoder(LatentDimension=numScores, LearningRate=0.005, ...
        MaxEpochs=100, Backend="native", Seed=11)};
compressionRMSECV = zeros(numel(compressions), 1);
for k = 1:numel(compressions)
    compressionTemplate = patworks.Pipeline({patworks.preprocessing.SNV(), compressions{k}, kernelModel});
    compressionCV = patworks.modelSelection.crossValidate(compressionTemplate, cal, Splits=folds, NJobs=1);
    compressionRMSECV(k) = compressionCV.Score;
end
table(compressionNames, compressionRMSECV, 'VariableNames', ["Compression", "RMSECV"])
%[text] The first row repeats section 5. An unsupervised step needs as many components as it takes to reach the variation that carries the API, which can be more than the number PLS needs; rerun with more PCA scores before concluding that PCA is worse. The autoencoder has tens of thousands of weights (650 wavelengths into 32 hidden units and back) to learn from about 130 spectra per fold, and it depends on its seed, so judge its row with that in mind.
%%
%[text] ## 7. A convolutional network on the spectra themselves
%[text] A 1-D convolutional network (CNN) slides small filters along the wavelength axis, so it needs spectra in axis order and must not be given scores: neighbouring scores are not neighbouring wavelengths. It therefore follows SNV directly. Two small convolution blocks (4 and 8 filters, 9 variables wide, each pooled by 4) and one dense layer of 16 units keep the number of weights modest for 195 tablets.
cnnTemplate = patworks.Pipeline({patworks.preprocessing.SNV(), ...
    patworks.regression.CNN1D(ConvFilters=[4 8], KernelSizes=9, DenseSizes=16, ...
        LearningRate=0.003, MaxEpochs=80, Backend="native", Seed=11)});
cnnCV = patworks.modelSelection.crossValidate(cnnTemplate, cal, Splits=folds, NJobs=1);
cvNames = ["PLS"; "PLS scores + MLP"; "PLS scores + SVR"; "CNN on spectra"];
rmsecv = [plsCV.Score; tuned.BestScore; svrCV.Score; cnnCV.Score];
table(cvNames, rmsecv, 'VariableNames', ["Model", "RMSECV"])
%[text] All four numbers come from the same folds. Only the MLP row was chosen as the best of a grid, which favours it slightly. Before reading a difference as real, compare it with the reference uncertainty printed in section 1 and with the seed-to-seed spread measured in the next section.
%%
%[text] ## 8. How did the network train, and how much does the seed matter?
%[text] `tuned.BestEstimator` is the chosen pipeline refitted on all 195 tablets; its last step is the fitted MLP. `TrainingHistory` holds, per epoch, the mean loss on the training rows and the loss on the early-stopping rows (mean squared error of the standardised API). Training stops when the early-stopping loss has not improved for `Patience` epochs (20 by default), and the weights of the best epoch are kept. An early-stopping curve that turns upwards while the training curve keeps falling is overfitting; two curves still falling at the last epoch mean `MaxEpochs` was too small.
mlpStep = tuned.BestEstimator.Steps{end};
lossTable = mlpStep.TrainingHistory;
[historyFigure, historyAxes] = patworks.plotting.setupFigure(FigSize=[8.6 5.0], XLabel="Epoch", ...
    YLabel="Mean squared error (standardised API)");
hold(historyAxes, "on");
lossLines = plot(historyAxes, lossTable.Epoch, [lossTable.TrainingLoss lossTable.ValidationLoss], LineWidth=1.4);
xline(historyAxes, mlpStep.BestEpoch, ":", "kept", Color=[0.38 0.38 0.38], HandleVisibility="off");
set(historyAxes, YScale="log");
legend(historyAxes, lossLines, ["training rows", "early-stopping rows"], Location="northeast");
title(historyAxes, "MLP on PLS scores: " + mlpStep.TerminationReason);
fprintf("Trained %d epochs, kept epoch %d (%s)\n", mlpStep.NumEpochsTrained, mlpStep.BestEpoch, mlpStep.TerminationReason);
%[text] A network's result depends on its seed. Cross-validating the chosen model with five seeds shows how much: a difference between two models that is smaller than this spread is not a difference. The first seed is the one used in the search, so its RMSECV reproduces the search's value: the same seed, folds and settings give the same model.
seeds = 11:15;
seedRMSECV = zeros(numel(seeds), 1);
for k = 1:numel(seeds)
    seedCV = patworks.modelSelection.crossValidate(scoresThenNet(numScores, numUnits, seeds(k)), cal, ...
        Splits=folds, NJobs=1);
    seedRMSECV(k) = seedCV.Score;
end
fprintf("RMSECV over seeds %d-%d: %.3f to %.3f mg (seed %d in the search: %.3f mg)\n", ...
    seeds(1), seeds(end), min(seedRMSECV), max(seedRMSECV), seeds(1), tuned.BestScore);
%%
%[text] ## 9. One look at the test set
%[text] The four models are fitted on all 195 calibration tablets (the two searches have already refitted theirs) and predict the 460 test tablets once. The p-values come from a paired randomisation test of each model against PLS on the same test tablets: a small value says the two prediction errors differ by more than chance for these tablets, not that the difference matters in practice.
finalModels = {plsSearch.BestEstimator, tuned.BestEstimator, fit(svrTemplate, cal), fit(cnnTemplate, cal)};
testPredictions = zeros(test.NumSamples, numel(finalModels));
for k = 1:numel(finalModels)
    testPredictions(:, k) = predict(finalModels{k}, test);
end
rmsep = sqrt(mean((testPredictions - test.Y).^2, 1)).';
pAgainstPLS = zeros(numel(finalModels) - 1, 1);
for k = 2:numel(finalModels)
    paired = patworks.metrics.randomizationTest(test.Y, testPredictions(:, 1), testPredictions(:, k));
    pAgainstPLS(k - 1) = paired.PValue;
end
table(cvNames, rmsecv, rmsep, [NaN; pAgainstPLS], ...
    'VariableNames', ["Model", "RMSECV", "RMSEP", "PValueAgainstPLS"])
patworks.plot.predicted(finalModels{1}, test, test, Predictions={[], testPredictions(:, 2)}, ...
    Names=["PLS", "PLS scores + MLP"], Title="API of the 460 test tablets");
%[text] Read the table in this order. Is any RMSEP lower than that of PLS by more than the seed spread of section 8 and by an amount that matters next to the reference uncertainty? Does the ranking on the test tablets agree with the ranking by RMSECV? If a nonlinear model does not win clearly on both, PLS is the calibration to keep: it has loadings and a regression vector to inspect, T² and Q limits for new tablets, and no seed. A network earns its place when the relation is visibly curved (look at the residuals of PLS against the predicted value) and there are enough samples to show it.

learnResult = struct('Name', "tabletsNeuralNetworks", 'Status', "passed", ...
    'Metrics', struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, ...
        'PLSNumComponents', numLVs, 'PLSRMSECV', plsCV.Score, 'FirstMLPRMSECV', firstCV.Score, ...
        'GridCandidates', numel(candidates), 'NumScores', numScores, 'HiddenUnits', numUnits, ...
        'MLPRMSECV', tuned.BestScore, 'SVRRMSECV', svrCV.Score, 'LeakyRMSECV', leakyCV.Score, ...
        'CompressionRMSECV', compressionRMSECV, 'CNNRMSECV', cnnCV.Score, ...
        'SeedRMSECV', seedRMSECV, 'BestEpoch', mlpStep.BestEpoch, ...
        'RMSEP', rmsep, 'PValuesAgainstPLS', pAgainstPLS));
%%
%[text] ## Recap
%[text] - Compression (PLS, PCA or autoencoder scores) is part of the model and goes inside the pipeline; scores computed once from all samples let held-out samples shape their own inputs, and the leaking error does not show by how much.
%[text] - The number of scores is a setting of the whole nonlinear model and is tuned together with the network, because a nonlinear model may need fewer or more scores than linear PLS.
%[text] - A network's result depends on its seed; a difference between models smaller than the seed-to-seed spread, or small next to the reference uncertainty, is not a difference.
%[text] - Keep PLS unless a nonlinear model wins clearly in both cross-validation and the test set: PLS has loadings, a regression vector, $T^2$ and Q limits, and no seed.
%%
%[text] ## Try this
%[text] - Replace the PLS step in `scoresThenNet` by `patworks.decomposition.PCA(NumComponents=numScores)` and rerun section 4 with more scores in the grid. How many PCA scores does the network need to match PLS scores?
%[text] - Give the MLP two hidden layers (`HiddenLayerSizes=[16 8]`) or `Dropout=0.2`. Does the gap between the two curves of section 8 change, and does the RMSECV move by more than the seed spread?
%[text] - Repeat section 5 with the first 40 calibration tablets only (`cal.rows(1:40)`, new folds for 40 rows) and 8 scores. How large is the gap between the honest and the leaking RMSECV now?
%[text] - Put `patworks.decomposition.PCA(NumComponents=numScores)` in front of the CNN. With fewer than 16 scores the default architecture raises an error that names the cause; why would more scores not make it meaningful?

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
