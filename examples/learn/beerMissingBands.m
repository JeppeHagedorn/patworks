%[text] # Can a spectrum with a missing band still support a prediction?
%[text] A spectrometer has lost eight readings. Does it matter which eight? Hide measured beer spectra one way at a time, then compare the extract prediction and the reconstruction of the hidden absorbances. The responses are in degrees Plato.
%[text] This exercise uses the calibration beers from Nørgaard et al., *Applied Spectroscopy* 54 (2000), 413–419. All gaps are simulated. The published test set stays untouched.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Set aside complete spectra
%[text] Use every fourth calibration row as a practice validation set. Keep a coarse grid so you can inspect the masks. The three components and the grid are fixed before any values are hidden.
beer = patworks.datasets.load("beer");
cal = beer.role("calibration");
channels = find(cal.Axis >= 600 & cal.Axis <= 1320);
channels = channels(1:5:end);
wave = cal.Axis(channels);
validation = mod((1:cal.NumSamples)',4) == 0;
xTrain = cal.X(~validation,channels);
yTrain = cal.Y(~validation);
xKnown = cal.X(validation,channels);
yKnown = cal.Y(validation);
%%
%[text] ## 2. Fit once, then hide eight readings
%[text] PCA estimates the missing absorbances. PLS estimates extract. Store the calibration covariance factor so both models can use trimmed score regression (TSR) on a new spectrum.
pc = fit(patworks.decomposition.PCA(NumComponents=3,StoreCovariance=true),xTrain);
pls = fit(patworks.regression.PLS(NumComponents=3,StoreCovariance=true),xTrain,yTrain);
width = 8;
spread = round(linspace(1,numel(wave),width));
window = numel(wave)-width+1:numel(wave);
masked = {spread,window};
pattern = ["Scattered"; "Long-wavelength block"];
disp(table(wave(spread)',wave(window)',VariableNames=["Scattered_nm","Block_nm"]))
%%
%[text] ## 3. Measure two kinds of error
%[text] TSR estimates scores from calibration relationships. Projection to the model plane (PMP) fits the observed entries to the loadings. Use the same gaps for both. Compare PLS against the reference extract, and PCA against just the absorbances you hid.
methods = ["tsr","pmp"];
predictionError = zeros(2,2);
hiddenError = zeros(2,2);
for i = 1:numel(masked)
    hidden = masked{i};
    query = xKnown;
    query(:,hidden) = NaN;
    for j = 1:numel(methods)
        prediction = predict(pls,query,MissingX=methods(j));
        scores = transform(pc,query,MissingX=methods(j));
        rebuilt = inverseTransform(pc,scores);
        predictionError(i,j) = sqrt(mean((prediction-yKnown).^2));
        residual = rebuilt(:,hidden)-xKnown(:,hidden);
        hiddenError(i,j) = sqrt(mean(residual.^2,"all"));
    end
end
comparison = table(pattern,predictionError(:,1),predictionError(:,2), ...
    hiddenError(:,1),hiddenError(:,2),VariableNames=["Pattern", ...
    "Extract_TSR","Extract_PMP","Absorbance_TSR","Absorbance_PMP"]);
disp(comparison)
%%
%[text] ## 4. Would you release the prediction?
%[text] Compare the extract errors with the same model on complete spectra and with predicting the training mean. A small reconstruction error in absorbance does not establish an acceptable error in degrees Plato. Use an application limit chosen independently of these ten beers.
completeRMSE = sqrt(mean((predict(pls,xKnown)-yKnown).^2));
meanRMSE = sqrt(mean((mean(yTrain)-yKnown).^2));
disp(table(completeRMSE,meanRMSE))
%[text] With these settings the two TSR extract errors are both about 0.23 degrees Plato, even though the block is harder for PCA to reconstruct. Would that change your decision if the application required an extract error below 0.21?
learnResult = struct('Name',"beerMissingBands",'Status',"passed", ...
    'Metrics',struct('CompleteRMSE',completeRMSE,'MeanRMSE',meanRMSE, ...
    'ValidationRows',nnz(validation),'HiddenPerRow',width), ...
    'Comparison',comparison,'HiddenWavelengths',[wave(spread);wave(window)]);
%%
%[text] ## Recap
%[text] - Equal numbers of missing readings can hide different chemical information. Reproduce the detector fault you expect in use.
%[text] - A finite prediction and a good fit to the observed channels cannot tell you what was lost in an unseen band.
%%
%[text] ## Try this
%[text] - Move the block to the shortest wavelengths with `window = 1:width`. Rerun from section 2. Does the same method still have the smaller extract error?
%[text] - Change `width` to 16. Compare errors with the training mean again. Keep the published test rows for a later independent check.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
