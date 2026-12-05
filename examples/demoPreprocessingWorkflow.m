function result=demoPreprocessingWorkflow(options)
    %demoPreprocessingWorkflow - Fit preprocessing within each PLS calibration
    %   RESULT = demoPreprocessingWorkflow selects calibration rows
    %   explicitly, preserves spectral coordinates and refits preprocessing
    %   within grouped folds before predicting untouched generated spectra.
    %
    %   RESULT = demoPreprocessingWorkflow(Visible="off") hides figures.
    %   The demo pauses interactively and narrates in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   CreateFigures=false returns results without opening graphics.
    %
    %   See also demoVSN, patworks.Pipeline
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,["on","off"])}=demoSupport.defaultVisibility()
        options.CreateFigures (1,1) logical = true
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    interactive = demoSupport.showSteps(options.PauseBetweenSteps);
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Identify the calibration rows and wavelength grid", ...
        "Use the same indices for spectra, references and specimen roles.");
    % @demo 1
    data=demoSupport.makeSpectra();
    rows=(2:size(data.Cal.Scatter,1))';
    X=data.Cal.Scatter(rows,:);y=data.Cal.y(rows);
    metadata=struct('XAxis',data.Axis,'XAxisUnits',"nm");
    % @end
    inputFigure = gobjects(0);
    if options.CreateFigures
        % @demo 1
        inputFigure = demoSupport.plotInput(data.Axis,X(1:4,:), ...
            "Calibration scans before fitting MSC","Wavelength (nm)","Intensity (a.u.)",options.Visible);
        % @end
        demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    end
    if interactive
        fprintf("%d calibration scans on %d wavelength channels.\n",size(X,1),size(X,2));
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Fit the scatter correction inside each fold", ...
        "MSC learns a calibration reference. Each fold learns its own reference and centering.");
    % @demo 2
    prefix=patworks.Pipeline({patworks.preprocessing.MSC(), ...
        patworks.preprocessing.StandardScaler(WithStd=false)});
    template=patworks.Pipeline({patworks.io.FeatureSchema(),prefix, ...
        patworks.regression.PLS(NumComponents=2,Scale=false)});
    validation=patworks.modelSelection.crossValidate(template,X,y, ...
        FoldIDs=data.Cal.FoldIDs(rows),Groups=data.Cal.Groups(rows), ...
        Scoring="rmse",Metadata=metadata);
    % @end
    demoSupport.observe(options.PauseBetweenSteps, ...
        table(y(1:5),validation.OutOfFoldPredictions(1:5),VariableNames=["Reference","OutOfFoldPrediction"]));
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Reuse the fitted correction on a new spectrum", ...
        "Check the incoming wavelength grid before applying the stored preprocessing state.");
    % @demo 3
    fitted=template.fit(X,y,Metadata=metadata);
    prediction=fitted.predict(data.Test.Scatter,Metadata=metadata);
    fittedPrefix=fitted.Steps{2};
    [future,futureMetadata]=fitted.transformThrough(data.Test.Scatter,2,Metadata=metadata);
    % @end
    fig=[];
    if options.CreateFigures
        fig=plotResults(data,future,futureMetadata,prediction,options.Visible);
    end
    reference=fittedPrefix.Steps{1}.ReferenceSpectrum;
    metrics=struct('TestRMSE',patworks.metrics.rmse(data.Test.y,prediction), ...
        'GroupedCVRMSE',patworks.metrics.rmse(y,validation.OutOfFoldPredictions), ...
        'IncludedCalibrationRows',numel(rows), ...
        'MaxTrainingReferenceError',max(abs(mean(X,1)-reference),[],'all'), ...
        'MaxAxisError',max(abs(futureMetadata.XAxis-data.Axis),[],'all'), ...
        'NativeEngine',true);
    if interactive
        fprintf("Grouped CV RMSE %.4g and external test RMSE %.4g.\n",metrics.GroupedCVRMSE,metrics.TestRMSE);
    end
    result=demoSupport.result(mfilename,fig,metrics, ...
        'Each training fold learns a fresh MSC reference. The fitted wavelength schema checks the holdout grid before prediction.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.Model=fitted;result.FittedPreprocessing=fittedPrefix;
    result.CalibrationRows=rows;result.CrossValidation=validation;
    result.TestPredictions=prediction;
end

function fig=plotResults(data,future,futureMetadata,prediction,visible)
    palette=patworks.plotting.internal.colorMap('tab10');
    fig=demoSupport.newFigure('Native preprocessing, grouped CV and prediction',Visible=visible);
    set(fig,'Units','pixels','Position',[70 70 1400 600],'DefaultAxesFontSize',11);
    layout=tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
    ax=nexttile(layout);plot(ax,data.Axis,data.Test.Scatter(1,:),'Color',[.65 .65 .65]);
    hold(ax,'on');plot(ax,futureMetadata.XAxis,future(1,:),'Color',palette(1,:),'LineWidth',1.2);
    xlabel(ax,'Wavelength (nm)');ylabel(ax,'Stage-dependent units');
    title(ax,'Preprocessing fitted on calibration data on a new spectrum');
    legend(ax,{'Raw spectrum','MSC and mean centering'},'Location','best');grid(ax,'on');
    ax=nexttile(layout);
    display=patworks.plotting.PredictedVsActualPlot(data.Test.y,prediction,Label='Native PLS');
    display.render(ax,Title='Untouched generated holdout');
end
