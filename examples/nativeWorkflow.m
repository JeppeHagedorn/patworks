%nativeWorkflow - Fit and cross-validate a native spectral PLS pipeline
%   Run this example after adding the PATworks root to the MATLAB path.
%   Caller-supplied FoldIDs keep replicate groups together. Every fold
%   refits smoothing, scaling, supervised correction, and PLS from scratch.
%
%   See also patworks.Pipeline, patworks.modelSelection.crossValidate,
%       patworks.regression.PLS

%% Generate the spectra and name the independent specimen
% Deterministic spectra with three measurements from each of 16 samples.
wavelength = linspace(900,1700,121);
sampleID = repelem((1:16).',3);
replicate = repmat((1:3).',16,1);
concentration = 0.2+sampleID/20;
interferent = 0.2*cos(sampleID/3)+0.01*replicate;
peak = exp(-((wavelength-1200)/55).^2);
background = exp(-((wavelength-1450)/90).^2);
X = concentration*peak+interferent*background+ ...
    0.03*sin(sampleID*wavelength/150)+0.2+wavelength/10000;
y = concentration+0.005*(replicate-2);

template = patworks.Pipeline({ ...
    patworks.preprocessing.SavGol(Window=7,PolyOrder=2), ...
    patworks.preprocessing.StandardScaler(), ...
    patworks.preprocessing.OSC( ...
        NumComponents=1,Method='fearn'), ...
    patworks.regression.PLS(NumComponents=2)});

%% Evaluate the fixed recipe with whole-specimen folds
% All replicates from one physical sample share a held-out fold.
foldIDs = mod(sampleID-1,4)+1;
validation = patworks.modelSelection.crossValidate( ...
    template,X,y,FoldIDs=foldIDs, ...
    Metadata=struct('XAxis',wavelength), ...
    ReturnModels=true,ReturnIndices=true);
fprintf('RMSECV (pooled out-of-fold RMSE): %.5f\n',validation.Score);
fprintf('Out-of-fold R2: %.4f\n', ...
    patworks.metrics.r2(y,validation.OutOfFoldPredictions));

%% Refit and inspect the held-out predictions
% Fit the unchanged template once on all calibration rows for deployment.
model = template.fit(X,y,Metadata=struct('XAxis',wavelength));
predicted = model.predict(X,Metadata=struct('XAxis',wavelength));
plotObject = patworks.plotting.PredictedVsActualPlot( ...
    y,validation.OutOfFoldPredictions,Label='Grouped cross-validation');
figureVisibility = demoSupport.defaultVisibility();
plotObject.show(Visible=figureVisibility,Title='Grouped out-of-fold predictions');

% Metadata is static. SampleMetadata fields are sliced by their first axis.
% For paired transfer calibration, supply paired spectra as
% SampleMetadata=struct('XSource',pairedSourceSpectra). Keep external EPO
% reference data and permanent SampleIDs in Metadata when they are static.
