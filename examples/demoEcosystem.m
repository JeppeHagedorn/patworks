function result = demoEcosystem(options)
    %demoEcosystem - Combine spectral blocks and inspect PCA options
    %   RESULT = demoEcosystem fits a branched spectral preprocessing model
    %   on calibration groups and predicts untouched test groups. Separate
    %   panels demonstrate column limits and whitened PCA scores.
    %
    %   RESULT = demoEcosystem(Visible="off") creates hidden figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.compose.ColumnTransformer,
    %       patworks.preprocessing.MinMaxScaler, patworks.decomposition.PCA
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Combine spectral blocks and inspect PCA options", ...
        "The synthetic blocks demonstrate input routing, fitted scaling, and PCA options.");
    % @demo 1
    data = demoSupport.makeSpectra(NumVariables=256);
    inputFigure = demoSupport.plotInput(data.Axis,data.Cal.Observed(1:4,:), ...
        "Calibration spectra before the two branches","Wavelength (nm)","Intensity (a.u.)",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Inspect the models on fresh rows", ...
        "Read the combined predictor, retained column limits, and whitened scores as three different results.");
    % @demo 2
    columns = patworks.compose.ColumnTransformer({ ...
        'first',patworks.Pipeline({ ...
            patworks.preprocessing.SNV(), ...
            patworks.preprocessing.StandardScaler(WithStd=false)}),1:128; ...
        'second',patworks.Pipeline({ ...
            patworks.preprocessing.SavGol(Window=11,PolyOrder=2), ...
            patworks.preprocessing.StandardScaler()}),129:256});
    template = patworks.Pipeline({columns, ...
        patworks.regression.PLS(NumComponents=3)});
    % @end
    splits = patworks.modelSelection.makeSplits(size(data.Cal.Observed,1), ...
        Method='group',Groups=data.Cal.Groups,NumFolds=3,Seed=2300);
    metadata = struct('XAxis',data.Axis);
    % @demo 2
    cv = patworks.modelSelection.crossValidate(template,data.Cal.Observed, ...
        data.Cal.y,Splits=splits,Scoring='rmse',Metadata=metadata);
    fitted = template.fit(data.Cal.Observed,data.Cal.y,Metadata=metadata);
    prediction = fitted.predict(data.Test.Observed,Metadata=metadata);
    % @end
    scaler = patworks.preprocessing.MinMaxScaler(FeatureRange=[-1 1]).fit(data.Cal.Observed);
    scaled = scaler.transform(data.Test.Observed);
    pca = patworks.decomposition.PCA(NumComponents=3,Whiten=true).fit(data.Cal.Observed);
    scores = pca.transform(data.Cal.Observed);
    approximation = patworks.decomposition.PCA(NumComponents=3, ...
        Solver='randomized',RandomState=2300,Oversamples=8,PowerIterations=3).fit(data.Cal.Observed);
    union = patworks.compose.FeatureUnion({ ...
        'raw','passthrough'; ...
        'latent',patworks.decomposition.PCA(NumComponents=2,Whiten=true)}).fit(data.Cal.Observed);
    unionTest = union.transform(data.Test.Observed);
    reference = pca.inverseTransform(pca.transform(data.Test.Observed));
    reconstructed = approximation.inverseTransform(approximation.transform(data.Test.Observed));
    metrics = struct('MeanSplitRMSE',cv.MeanScore, ...
        'TestRMSE',patworks.metrics.rmse(data.Test.y,prediction), ...
        'WhitenedCalibrationVariances',var(scores,0,1), ...
        'ScaledTestRange',[min(scaled,[],'all'),max(scaled,[],'all')], ...
        'RandomizedReconstructionDifference',norm(reconstructed-reference,'fro')/max(1,norm(reference,'fro')), ...
        'OutputVariables',fitted.Steps{1}.NumFeaturesOut, ...
        'UnionOutputVariables',size(unionTest,2));
    figure = demoSupport.newFigure('Native ecosystem companions',Visible=options.Visible);
    layout = tiledlayout(figure,1,3,'TileSpacing','compact');
    ax = nexttile(layout);
    display = patworks.plotting.PredictedVsActualPlot(data.Test.y,prediction);
    display.render(ax,Title=sprintf('Branched model: test RMSE %.3g',metrics.TestRMSE));
    ax = nexttile(layout);
    plot(ax,data.Axis,scaled.');
    xlabel(ax,'Wavelength'); ylabel(ax,'Scaled test value');
    title(ax,'Column limits learned on calibration');
    ax = nexttile(layout);
    scatter(ax,scores(:,1),scores(:,2),24,data.Cal.y,'filled');
    xlabel(ax,'Whitened PC1'); ylabel(ax,'Whitened PC2');
    title(ax,'Unit calibration component variances');
    colorbar(ax);
    result = demoSupport.result(mfilename,figure,metrics, ...
        'Each branch is refitted within its training fold. Column scaling retains calibration limits, so held-out values can exceed [-1,1]. Randomized PCA is an explicit approximation; full SVD remains the default.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.Model = fitted;
    result.Union = union;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
