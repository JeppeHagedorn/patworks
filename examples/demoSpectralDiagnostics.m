function result=demoSpectralDiagnostics(options)
    %demoSpectralDiagnostics - Inspect native PLS after spectral resampling
    %   RESULT = demoSpectralDiagnostics uses the credited public beer
    %   study, fits SNV/resampling on explicit calibration rows and inspects
    %   PLS predictions on the supplied holdout.
    %
    %   RESULT = demoSpectralDiagnostics(Visible="off") hides the figure.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.inspector.PLSInspector,
    %       patworks.adaptation.XAxisInterpolator
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])}=demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Inspect native PLS after spectral resampling", ...
        "Inspect the original beer spectra. If the pipeline retains every second wavelength, which wavelength grid belongs on the diagnostics?");
    % @demo 1
    data=patworks.datasets.loadStudy("beer");rows=(2:size(data.X,1))';
    metadata=struct('XAxis',data.XAxis,'XAxisUnits',"nm");resampledAxis=data.XAxis(1:2:end);
    inputFigure = demoSupport.plotInput(data.XAxis,data.X(rows(1:4),:), ...
        "Beer spectra on the original wavelength grid","Wavelength (nm)","Absorbance",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Inspect the fitted diagnostics on held-out spectra", ...
        "Compare raw, resampled, and predicted data in the proper coordinate system.");
    % @demo 2
    prefix=patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.adaptation.XAxisInterpolator(CommonXAxis=resampledAxis,Method='linear')});
    template=patworks.Pipeline({prefix,patworks.regression.PLS(NumComponents=4,Scale=false)});
    fitted=template.fit(data.X(rows,:),data.y(rows),Metadata=metadata);
    prediction=fitted.predict(data.XTest,Metadata=metadata);
    storedPrefix=fitted.Steps{1};model=fitted.Steps{2};
    processed=storedPrefix.transform(data.X(rows,:),Metadata=metadata);
    future=storedPrefix.transform(data.XTest,Metadata=metadata);
    outputMetadata=storedPrefix.transformMetadata(metadata);
    % @end
    inspector=patworks.inspector.PLSInspector(model,processed,data.y(rows), ...
        XTest=future,YTest=data.yTest,XAxis=resampledAxis);
    % @demo 2
    detector=patworks.outliers.QResiduals(model,Method='percentile').fit(processed);
    q=detector.predictResiduals(future);
    directResidual=future-model.inverseTransform(model.transform(future));
    directQ=sum(directResidual.^2,2);
    % @end
    palette=patworks.plotting.internal.colorMap('tab10');
    fig=demoSupport.newFigure('Native spectral metadata and calibrated model diagnostics',Visible=options.Visible);
    set(fig,'Units','pixels','Position',[60 60 1450 600],'DefaultAxesFontSize',11);
    layout=tiledlayout(fig,1,3,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout);plot(ax,data.XAxis,data.XTest(1,:),'Color',palette(1,:));
    xlabel(ax,'Wavelength (nm)');ylabel(ax,'Absorbance');
    title(ax,'Supplied public beer holdout');grid(ax,'on');
    ax=nexttile(layout);plot(ax,outputMetadata.XAxis,future(1,:),'Color',palette(2,:));
    xlabel(ax,'Wavelength (nm)');ylabel(ax,'SNV units');
    title(ax,sprintf('Fitted preprocessing: %d resampled variables',numel(resampledAxis)));grid(ax,'on');
    ax=nexttile(layout);
    display=patworks.plotting.PredictedVsActualPlot(data.yTest,prediction,Label='Native PLS');
    display.render(ax,Title='Untouched supplied holdout');
    metrics=struct('CalibrationRows',numel(rows),'OriginalVariables',size(data.X,2), ...
        'ModelVariables',numel(resampledAxis),'TestRMSE',patworks.metrics.rmse(data.yTest,prediction), ...
        'InspectorRMSE',inspector.RMSETest, ...
        'PredictionAgreement',max(abs(model.predict(future)-prediction),[],'all'), ...
        'QAgreement',max(abs(q-directQ)),'MeanNativeQ',mean(q), ...
        'AxisAgreement',max(abs(outputMetadata.XAxis-resampledAxis)), ...
        'AxisUnitsPreserved',string(outputMetadata.XAxisUnits)=="nm",'NativeEngine',true);
    result=demoSupport.result(mfilename,fig,metrics, ...
        'Explicit row indices align calibration spectra and responses. Metadata carries physical wavelengths through row-wise SNV/resampling. Native inspector predictions and Q residuals are checked against direct model calculations.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.Citation=data.Citation;result.SourceURL=data.SourceURL;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
