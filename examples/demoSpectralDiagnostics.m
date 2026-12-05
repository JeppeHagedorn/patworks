function result=demoSpectralDiagnostics(options)
    %demoSpectralDiagnostics - Inspect native PLS after spectral resampling
    %   RESULT = demoSpectralDiagnostics uses the credited public beer
    %   study, fits SNV/resampling on explicit calibration rows and inspects
    %   PLS predictions on the supplied holdout.
    %
    %   RESULT = demoSpectralDiagnostics(Visible="off") hides the figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.inspector.PLSInspector,
    %       patworks.adaptation.XAxisInterpolator, patworks.plot.preprocessing
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])}=demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Inspect native PLS after spectral resampling", ...
        "Inspect the original beer spectra. If the pipeline retains every second wavelength, which wavelength grid belongs on the diagnostics?");
    % @demo 1
    beer=patworks.datasets.load("beer");
    allCalibration=beer.role("calibration");
    cal=allCalibration.rows(2:allCalibration.NumSamples);
    test=beer.role("test");
    metadata=struct('XAxis',cal.Axis,'XAxisUnits',cal.AxisUnits);resampledAxis=cal.Axis(1:2:end);
    overview=patworks.plot.spectra(cal,ColorBy=cal.ResponseNames(1), ...
        Title="Beer spectra on the original wavelength grid",Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,overview.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Inspect the fitted diagnostics on held-out spectra", ...
        "Compare raw, resampled, and predicted data in the proper coordinate system.");
    % @demo 2
    prefix=patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.adaptation.XAxisInterpolator(CommonXAxis=resampledAxis,Method='linear')});
    template=patworks.Pipeline({prefix,patworks.regression.PLS(NumComponents=4,Scale=false)});
    fitted=template.fit(cal.X,cal.Y,Metadata=metadata);
    prediction=fitted.predict(test.X,Metadata=metadata);
    storedPrefix=fitted.Steps{1};model=fitted.Steps{2};
    processed=storedPrefix.transform(cal.X,Metadata=metadata);
    future=storedPrefix.transform(test.X,Metadata=metadata);
    outputMetadata=storedPrefix.transformMetadata(metadata);
    % @end
    inspector=patworks.inspector.PLSInspector(model,processed,cal.Y, ...
        XTest=future,YTest=test.Y,XAxis=resampledAxis);
    % @demo 2
    detector=patworks.outliers.QResiduals(model,Method='percentile').fit(processed);
    q=detector.predictResiduals(future);
    directResidual=future-model.inverseTransform(model.transform(future));
    directQ=sum(directResidual.^2,2);
    resampled=patworks.plot.preprocessing(fitted,test,Steps=1,Visible=options.Visible);
    comparison=patworks.plot.predicted(fitted,cal,test,Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,resampled.Figure);
    metrics=struct('CalibrationRows',cal.NumSamples,'OriginalVariables',cal.NumVariables, ...
        'ModelVariables',numel(resampledAxis),'TestRMSE',patworks.metrics.rmse(test.Y,prediction), ...
        'InspectorRMSE',inspector.RMSETest, ...
        'PredictionAgreement',max(abs(model.predict(future)-prediction),[],'all'), ...
        'QAgreement',max(abs(q-directQ)),'MeanNativeQ',mean(q), ...
        'AxisAgreement',max(abs(outputMetadata.XAxis-resampledAxis)), ...
        'AxisUnitsPreserved',string(outputMetadata.XAxisUnits)=="nm",'NativeEngine',true);
    figures=[overview.Figure resampled.Figure comparison.Figure];
    result=demoSupport.result(mfilename,figures,metrics, ...
        'Explicit row indices align calibration spectra and responses. Metadata carries physical wavelengths through row-wise SNV/resampling. Native inspector predictions and Q residuals are checked against direct model calculations.');
    result.Citation=beer.Provenance.Citation;result.SourceURL=beer.Provenance.SourceURL;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
