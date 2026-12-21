%[text] # Did the training imputation work?
%[text] A model returned predictions despite a warning. How would you check the fit before reporting its error? Compare two ways to fill missing calibration cells, and measure prediction error on the same validation rows.
%[text] This exercise uses the calibration beers from Nørgaard et al., *Applied Spectroscopy* 54 (2000), 413–419. The simulated gaps leave a known answer for every hidden cell. The published test set stays untouched.
%[text:tableOfContents]{"heading":"Outline"}
%%
%[text] ## 1. Create a known fault
%[text] Hide about one reading in nineteen. The rule depends only on row and column numbers. Keep the original values separate so you can measure the error after fitting.
beer = patworks.datasets.load("beer");
cal = beer.role("calibration");
channels = find(cal.Axis >= 600 & cal.Axis <= 1320);
xTrue = cal.X(:,channels(1:5:end));
response = cal.Y;
[row,col] = ndgrid(1:size(xTrue,1),1:size(xTrue,2));
missingMask = mod(7*row+col,19) == 0;
xGap = xTrue;
xGap(missingMask) = NaN;
fold = mod((1:size(xGap,1))'-1,5)+1;
%%
%[text] ## 2. Fit only on the training rows
%[text] Within each fold, try column means and iterative PCA imputation (EM). Both PLS fits use the same three components. Both see the same incomplete validation rows through trimmed score regression. No validation row contributes to an imputer. As a control, the same PLS model also fits and predicts the complete spectra of each fold.
%[text] Inspect the convergence diagnostics before using the completed matrix. `Converged` is false when the update reached the iteration limit before meeting the tolerance; the fit still returns, with a warning, so stop and investigate that fold. Compare `MaxAbsImputed` with `MaxAbsObserved`: an imputed value far outside the measured range is a warning sign. `gridSearch` and `randomSearch` reject such a candidate for you (unless `AllowNonconvergedEM=true`); a loop of your own must check each fit.
predictions = NaN(size(xGap,1),3);
iterations = zeros(5,1);
imputedRange = zeros(5,2);
hiddenSSE = zeros(5,2);
hiddenCount = zeros(5,1);
for k = 1:5
    train = fold ~= k;
    a = xGap(train,:);
    imputer = fit(patworks.preprocessing.FittedImputer(Strategy="mean"),a);
    meanFill = transform(imputer,a);
    pc = fit(patworks.decomposition.PCA(NumComponents=3,MissingX="em"),a);
    iterations(k) = pc.NumIterations;
    imputedRange(k,:) = [pc.MaxAbsImputed pc.MaxAbsObserved];
    assert(pc.Converged, ...
        "Check fold %d before using its imputed values.",k)
    pcaFill = a;
    pcaFill(pc.MissingIndices) = pc.ImputedValues;
    choices = {meanFill,pcaFill};
    truth = xTrue(train,:);
    gaps = isnan(a);
    hiddenCount(k) = nnz(gaps);
    for j = 1:2
        filled = choices{j};
        assert(isequal(filled(~gaps),a(~gaps)))
        model = fit(patworks.regression.PLS(NumComponents=3,StoreCovariance=true), ...
            filled,response(train));
        predictions(~train,j) = predict(model,xGap(~train,:),MissingX="tsr");
        hiddenSSE(k,j) = sum((filled(gaps)-truth(gaps)).^2);
    end
    control = fit(patworks.regression.PLS(NumComponents=3),truth,response(train));
    predictions(~train,3) = predict(control,xTrue(~train,:));
end
disp(table((1:5)',iterations,hiddenCount,imputedRange(:,1),imputedRange(:,2), ...
    VariableNames=["Fold","Iterations","TrainingGaps","MaxAbsImputed","MaxAbsObserved"]))
%%
%[text] ## 3. Do the two errors tell the same story?
%[text] The hidden-cell error summarizes the training gaps across all five fits. Each calibration beer contributes once to the out-of-fold extract error (RMSECV). The control row hides nothing, so it has no hidden-cell error. Decide which quantity matters for your application before choosing a method.
strategy = ["Column mean";"PCA imputation";"None (complete spectra)"];
hiddenRMSE = [sqrt(sum(hiddenSSE,1)'/sum(hiddenCount)); NaN];
rmsecv = sqrt(mean((predictions-response).^2,1))';
comparison = table(strategy,hiddenRMSE,rmsecv, ...
    VariableNames=["TrainingFill","AbsorbanceRMSE","ExtractRMSECV"]);
disp(comparison)
%[text] With these settings, PCA fills the hidden absorbances much more closely, yet its extract RMSECV is slightly larger. Both gapped RMSECVs are at or below the control on complete spectra, so hiding one reading in nineteen did not measurably worsen prediction here. The three RMSECVs differ by less than 0.05 degrees Plato, a small difference for 40 beers. The smallest absorbance error need not give the best prediction, and 40 beers cannot establish a winner.
learnResult = struct('Name',"beerImputationCheck",'Status',"passed", ...
    'Comparison',comparison,'Iterations',iterations,'ImputedRange',imputedRange, ...
    'Fold',fold,'OutOfFoldPredictions',predictions, ...
    'Metrics',struct('CalibrationRows',cal.NumSamples,'TrainingGaps',hiddenCount));
%%
%[text] ## Recap
%[text] - A missing cell may be estimated from other training entries. Its original value is used here only for evaluation.
%[text] - Check each fitted fold. Numerical convergence alone cannot establish predictive accuracy.
%[text] - Choosing the smaller RMSECV makes that number optimistic. Evaluate the chosen procedure on independent data.
%%
%[text] ## Try this
%[text] - Change the PCA component count to two while keeping PLS fixed. Which error changes more, and does either gapped RMSECV move away from the control?
%[text] - Set `MaxIterations=1` on PCA to see the warning and the fold check. Restore the original limit before continuing.

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"inline"}
%---
