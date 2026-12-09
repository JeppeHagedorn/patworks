function result=demoOutlierDiagnostics(options)
    %demoOutlierDiagnostics - Link component diagnostics and sample influence
    %   RESULT = demoOutlierDiagnostics creates three interactive figures
    %   using generated spectra: cumulative Q/T2, calibration Cook-style
    %   influence and PLS inner relations. Clicks share stable sample keys;
    %   component controls link the first two figures. No rows are removed.
    %
    %   RESULT = demoOutlierDiagnostics(Visible="off",NJobs=1) hides the
    %   figures. RESULT.Views and RESULT.SelectionLink retain the displays
    %   for interactive use. NJobs applies to optional deleted-case refits.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.plotting.LatentDiagnosticsPlot,
    %       patworks.plotting.RegressionInfluencePlot,
    %       patworks.plotting.linkSelections
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])}=demoSupport.defaultVisibility()
        options.NJobs {patworks.internal.mustBeParallelJobs}="auto"
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Link component diagnostics and sample influence", ...
        "A response error, a single-channel spike and a high-concentration sample were planted separately. Which of the three should be visible in the raw spectra?");
    callerStream=RandStream.getGlobalStream(); callerState=callerStream.State;
    cleanup=onCleanup(@() restoreRandom(callerStream,callerState)); %#ok<NASGU>
    stream=RandStream('mt19937ar','Seed',28117);
    wavelength=linspace(1000,1800,48);
    shapes=[exp(-((wavelength-1160)/90).^2); ...
        exp(-((wavelength-1420)/120).^2);exp(-((wavelength-1650)/75).^2)];
    % @demo 1
    concentrations=.3+rand(stream,68,3);
    concentrations(35,:)=2.5*concentrations(35,:);
    X=concentrations*shapes+.008*randn(stream,68,48);
    Y=2+concentrations*[1.8;-.7;.4]+.025*randn(stream,68,1);
    Y(7)=Y(7)+1.5; X(18,25)=X(18,25)+.9;
    X(54,37)=X(54,37)+.8;
    % @end
    permutation=randperm(stream,48);
    sourceRows=1000+7*(1:48).';
    sourceRows=sourceRows(permutation);
    Xcal=X(permutation,:); Ycal=Y(permutation,:);
    Xtest=X(49:60,:); Ytest=Y(49:60,:);
    Xvalidation=X(61:68,:); Yvalidation=Y(61:68,:);
    testRows=2000+3*(1:12).'; validationRows=3000+5*(1:8).';
    ids="sample-"+string(sourceRows); ids(2)=ids(1);
    testIDs="sample-"+string(testRows); validationIDs="sample-"+string(validationRows);
    % @demo 1
    planted = patworks.SpectralData(X([7 18 35],:), Axis=wavelength, AxisName="Wavelength", ...
        AxisUnits="nm", Samples=table(["Response shift"; "Single-channel spike"; ...
        "High concentrations"],'VariableNames',{'Anomaly'}));
    anomalies = patworks.plot.spectra(planted, ColorBy="Anomaly", YLabel="Intensity (a.u.)", ...
        Title="Three calibration cases with different planted anomalies", Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,anomalies.Figure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Link residual, leverage, and influence views", ...
        "Inspect the same selected sample across Q, T-squared, influence, and inner relation panels.");
    % @demo 2
    fitted=patworks.regression.PLS(NumComponents=3,Scale=false).fit(Xcal,Ycal);
    % @end
    metadata=struct('XAxis',wavelength,'XAxisUnits',"nm");
    % @demo 2
    latent=patworks.plotting.LatentDiagnosticsPlot(fitted,Xcal, ...
        XTest=Xtest,XValidation=Xvalidation,Metadata=metadata, ...
        SampleIDs=ids,OriginalRows=sourceRows, ...
        TestSampleIDs=testIDs,TestOriginalRows=testRows, ...
        ValidationSampleIDs=validationIDs,ValidationOriginalRows=validationRows);
    influence=patworks.plotting.RegressionInfluencePlot(fitted,Xcal,Ycal, ...
        Metadata=metadata,SampleIDs=ids,OriginalRows=sourceRows,NJobs=options.NJobs);
    % @end
    calibration=patworks.diagnostics.plsInnerRelations(fitted,Xcal,Ycal);
    test=patworks.diagnostics.plsInnerRelations(fitted,Xtest,Ytest);
    validation=patworks.diagnostics.plsInnerRelations(fitted,Xvalidation,Yvalidation);
    inner=patworks.plotting.InnerRelationsPlot(calibration.XScores,calibration.YScores, ...
        ComponentNumbers=calibration.Components,ScoreDefinition=calibration.ScoreDefinition, ...
        XTestScores=test.XScores,YTestScores=test.YScores, ...
        XValidationScores=validation.XScores,YValidationScores=validation.YScores, ...
        SampleIDs=ids,OriginalRows=sourceRows, ...
        TestSampleIDs=testIDs,TestOriginalRows=testRows, ...
        ValidationSampleIDs=validationIDs,ValidationOriginalRows=validationRows, ...
        ColorBy=Ycal,TestColorBy=Ytest,ValidationColorBy=Yvalidation, ...
        ColorMode="continuous",Colormap="viridis",ColorbarLabel="Observed response");
    [latentFigure,~]=latent.show(Visible=options.Visible);
    set(latentFigure,'Units','pixels','Position',[40 80 1500 620]);
    [cookFigure,~]=influence.show(Visible=options.Visible);
    set(cookFigure,'Units','pixels','Position',[70 110 1150 620]);
    [innerFigure,~]=inner.show(Visible=options.Visible,Columns=3,FigSize=[14 5]);
    set(innerFigure,'Units','pixels','Position',[100 140 1450 540]);
    link=patworks.plotting.linkSelections({latent,influence,inner},LinkComponents=true);
    distances=latent.getData(); cook=influence.getData();
    [~,top]=max(cook.CooksDistance(:,1,end));
    latent.selectSamples("calibration",sourceRows(top));
    before=latent.Selection;
    latent.setComponent(1); latent.setComponent(3);
    selected=influence.exportSelected();
    innerSelected=inner.exportSelected();
    linkedSelection=isequal(selected.OriginalRow,sourceRows(top)) && ...
        ~isempty(innerSelected) && all(innerSelected.OriginalRow==sourceRows(top));
    centered=Xtest-fitted.XMean;
    scores=centered*fitted.XRotations(:,1:3);
    directQ=sum((centered-scores*fitted.XLoadings(:,1:3).').^2,2);
    qAgreement=max(abs(distances.Test.Q(:,end)-directQ));
    prediction=fitted.predict(Xtest);
    assert(linkedSelection && isequal(before,latent.Selection), ...
        'patworks:demo:DiagnosticSelection','Diagnostic selection identities must remain linked.');
    assert(qAgreement<1e-10,'patworks:demo:DiagnosticQ','Q must agree with direct fitted reconstruction.');
    metrics=struct('CalibrationRows',48,'TestRows',12,'ValidationRows',8, ...
        'Components',3,'QReconstructionAgreement',qAgreement, ...
        'HeldoutRMSE',patworks.metrics.rmse(Ytest,prediction), ...
        'MaximumConditionalCook',max(cook.CooksDistance(:,1,end)), ...
        'ScreeningHeuristic',cook.Threshold,'SelectedOriginalRow',sourceRows(top), ...
        'SelectionLinked',linkedSelection,'ComponentSelectionPreserved',isequal(before,latent.Selection), ...
        'CookComponentLinked',influence.Component==latent.Component, ...
        'DuplicateIDObservations',2,'AutomaticDeletions',0);
    result=demoSupport.result(mfilename,[latentFigure,cookFigure,innerFigure],metrics, ...
        'Generated calibration contamination illustrates distinct reconstruction, score-distance and response-influence questions. Counts are cumulative; Cook is conditional on the fitted PLS score basis and 4/N is only a screening heuristic. Test/validation points share identities with the inner-relation view; Cook has calibration rows only. Click, Shift-click, change component, or export selected tables. No data are deleted or refitted by selection.');
    result.Figures = [result.Figures anomalies.Figure];
    result.Views={latent,influence,inner}; result.SelectionLink=link;
    setappdata(latentFigure,'PATworksSelectionLink',link);
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function restoreRandom(stream,state)
    RandStream.setGlobalStream(stream); stream.State=state;
end
