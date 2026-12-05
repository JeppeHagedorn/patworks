%nativePLSWorkflow - Fit and apply a complete native spectral PLS pipeline
%   Run nativePLSWorkflow with PATworks on the path. Calibration learns
%   preprocessing and regression together; future rows use the fitted state.
%
%   See also patworks.Pipeline, demoPreprocessingWorkflow

%% Generate spectra and reserve the untouched holdout
wavelengths=linspace(900,1700,81);
concentration=linspace(.1,2,36)';
peakA=exp(-((wavelengths-1120)/55).^2);
peakB=exp(-((wavelengths-1480)/90).^2);
spectra=.2+concentration*peakA+(.4+.1*concentration.^2)*peakB;
spectra=spectra.*(1+.03*sin((1:36)'))+.01*cos((1:36)')*ones(1,numel(wavelengths));
calibrationRows=setdiff(1:36,4:4:36);testRows=4:4:36;
metadata=struct('XAxis',wavelengths,'XAxisUnits',"nm");
%% Fit the preprocessing and apply the fixed recipe
% The simulated spectra support one stable PLS component after MSC.
template=patworks.Pipeline({patworks.preprocessing.MSC(), ...
    patworks.preprocessing.ParetoScaler(), ...
    patworks.regression.PLS(NumComponents=1,Scale=false)});
model=template.fit(spectra(calibrationRows,:),concentration(calibrationRows),Metadata=metadata);
prediction=model.predict(spectra(testRows,:),Metadata=metadata);
rmsep=patworks.metrics.rmse(concentration(testRows),prediction);
fprintf('Held-out native PLS RMSEP: %.6g\n',rmsep);

%% Inspect how the calibration folds refit the recipe
% Pass the unfitted template to cross-validation: each fold learns a new
% MSC reference, Pareto scales, predictor means and regression coefficients.
foldIDs=repmat((1:3)',9,1);
validation=patworks.modelSelection.crossValidate(template, ...
    spectra(calibrationRows,:),concentration(calibrationRows), ...
    FoldIDs=foldIDs,Scoring="rmse",Metadata=metadata);
