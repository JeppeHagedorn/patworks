%[text] # Corn multiblock fusion: do three instruments predict better than one?
%[text] When the same samples are measured with several instruments, the blocks can be joined side by side and modelled together (low-level data fusion). Fusion only pays if the blocks carry complementary information, and it always costs: every future sample must be measured on every instrument. This sheet fits a three-block PLS model for moisture and asks whether it beats the single-instrument models on the same held-out samples.
%[text] Data: the public corn study (Cargill, distributed by Mike Blackburn via Eigenvector Research), 80 samples measured on the m5, mp5 and mp6 NIR instruments, 700 wavelengths from 1100 to 2498 nm.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Load the study and split the samples
%[text] Samples 1-60 train every model and samples 61-80 are held out. The split is by sample, so a held-out sample is held out on all three instruments at once; splitting by spectrum would let a model see a test sample through another instrument.
d = patworks.datasets.load("corn");
instruments = ["m5" "mp5" "mp6"];
train = (1:60).';
test = (61:80).';
m5 = d.where("Instrument", "m5");
trainIDs = m5.SampleID(train);
%%
%[text] ## 2. How different are the blocks?
%[text] Mean $\\pm$ 1 SD spectrum of the training samples on each instrument. Where the curves coincide the blocks repeat the same information; fusion can only add something where the instruments respond differently to the samples, not merely with an offset.
trainSpectra = d.rows(ismember(d.SampleID, trainIDs));
perInstrument = patworks.plot.spectra(trainSpectra, Summary="mean", ColorBy="Instrument", ...
    Title="Training spectra per instrument");
%%
%[text] ## 3. Single-instrument baselines
%[text] One three-component PLS model per instrument, each trained on its own 60 spectra and tested on its own 20. The component count is fixed for the illustration; all four models below use the same count so that the comparison is about the data, not the tuning.
template = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
    patworks.regression.PLS(NumComponents=3, Scale=false)});
rmsep = zeros(4, 1);
for k = 1:3
    block = d.where("Instrument", instruments(k));
    model = fit(template, block.rows(train), block.Y(train, 1));
    rmsep(k) = patworks.metrics.rmse(block.Y(test, 1), predict(model, block.rows(test)));
    if k == 1
        m5Model = model;
    end
end
%%
%[text] ## 4. Fit the fused model
%[text] `MultiBlockRegressor` takes a struct of named blocks, each with its spectra and `SampleIDs`. It joins the blocks *by sample ID*, mean-centres each block on the training samples, and scales each block to unit total variance so that no instrument dominates the PLS model just because its signal is larger. The joined matrix has three times as many variables as one block.
trainBlocks = struct();
for k = 1:3
    block = d.where("Instrument", instruments(k)).rows(train);
    trainBlocks.(char(instruments(k))) = struct('Data', block.X, 'SampleIDs', block.SampleID);
end
fusionTemplate = patworks.regression.MultiBlockRegressor(BlockScaling="unit-variance", ...
    Estimator=patworks.regression.PLS(NumComponents=3, Scale=false));
fused = fit(fusionTemplate, trainBlocks, m5.Y(train, 1));
fprintf("%d training samples, %d joined variables\n", numel(fused.TrainingSampleIDs), fused.NumFeaturesIn);
%%
%[text] ## 5. Predict new samples, matched by ID
%[text] At prediction time the blocks arrive from different instruments and need not be in the same row order. Here the mp6 spectra are deliberately supplied in reverse order: the model aligns them by `SampleID` and returns predictions in the order of the first block (m5). Joining blocks by row position instead would silently pair the wrong spectra.
testBlocks = struct();
for k = 1:3
    block = d.where("Instrument", instruments(k)).rows(test);
    if instruments(k) == "mp6"
        block = block.rows(block.NumSamples:-1:1);
    end
    testBlocks.(char(instruments(k))) = struct('Data', block.X, 'SampleIDs', block.SampleID);
end
[fusedPrediction, predictionIDs] = predict(fused, testBlocks);
m5Test = m5.rows(test);
rmsep(4) = patworks.metrics.rmse(m5Test.Y(:, 1), fusedPrediction);
table([instruments.'; "fused (all three)"], rmsep, 'VariableNames', ["Model", "RMSEP"])
%%
%[text] ## 6. Is the fused model really better?
%[text] Twenty test samples give noisy RMSEP values, so compare the two models *sample by sample*. Each point is one test sample at (|error of the m5 model|, |error of the fused model|); points below the dotted line favour fusion. The card gives the RMSE difference with a 95 % bootstrap interval over samples: if the interval includes zero, this test set cannot tell the models apart.
reference = m5Test.Y(:, 1);
m5Only = table(predictionIDs, predictionIDs, reference, predict(m5Model, m5Test), ...
    'VariableNames', ["SampleID", "SpecimenID", "Observed", "Predicted"]);
allBlocks = table(predictionIDs, predictionIDs, reference, fusedPrediction, ...
    'VariableNames', ["SampleID", "SpecimenID", "Observed", "Predicted"]);
paired = patworks.metrics.pairedModelComparison(m5Only, allBlocks, ...
    ModelNames=["m5 only" "fused"], ResponseNames="moisture", ...
    NumBootstraps=1000, BootstrapUnit="specimen", Seed=7);
errors = patworks.plot.comparison(paired);
%[text] Weigh the answer against the cost: the fused model needs three measurements of every sample, and it fails if any instrument is unavailable. A small gain on 20 samples rarely justifies that.
learnResult = struct('Name', "cornMultiblockFusion", 'Status', "passed", ...
    'Metrics', struct('TrainingRows', numel(train), 'TestRows', numel(test), 'Blocks', 3, ...
        'PLSComponents', 3, 'ChannelsPerBlock', d.NumVariables, 'JoinedChannels', fused.NumFeaturesIn, ...
        'M5RMSE', rmsep(1), 'MP5RMSE', rmsep(2), 'MP6RMSE', rmsep(3), 'FusionRMSE', rmsep(4), ...
        'DeltaRMSE', errors.Info.DeltaRMSE, 'PredictionIdentityPreserved', ...
        isequal(predictionIDs, string(m5Test.SampleID))), ...
    'Figures', [perInstrument.Figure, errors.Figure], ...
    'Rows', struct('Train', train, 'Test', test), ...
    'Models', struct('M5', m5Model, 'Fused', fused), ...
    'Predictions', struct('Fused', fusedPrediction, 'SampleIDs', predictionIDs));
%%
%[text] ## Recap
%[text] - Low-level fusion joins blocks measured on the same samples side by side; it pays only if the blocks carry complementary information, and every future sample must then be measured on every instrument.
%[text] - Split by sample, not by spectrum, so that a held-out sample is held out on all instruments at once.
%[text] - `MultiBlockRegressor` joins blocks by sample ID rather than row position and scales each block to unit total variance, so no instrument dominates just because its signal is larger.
%[text] - With a small test set, compare models sample by sample; if the bootstrap interval of the RMSE difference includes zero, the test set cannot tell the models apart.
%%
%[text] ## Try this
%[text] - Fuse only m5 and mp5 (remove `"mp6"` from `instruments`) and compare with m5 alone.
%[text] - Set `BlockScaling="none"` and see whether one block now dominates.
%[text] - Remove one sample from the mp6 test block and predict again: the strict join stops with an error instead of guessing.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
