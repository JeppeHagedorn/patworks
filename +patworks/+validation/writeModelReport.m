function result=writeModelReport(model,X,Y,options)
    %writeModelReport - Export a fitted PLS validation handoff without a GUI
    %   REPORT = writeModelReport(MODEL,X,Y,OutputFolder=FOLDER) writes an
    %   HTML report, JSON summary, model description and PNG diagnostics.
    %   X and observed Y are calibration data. No model is refitted.
    %   FOLDER must be new or empty; existing contents are never replaced.
    %
    %   REPORT = writeModelReport(...,XTest=XT,YTest=YT,Metadata=M)
    %   adds independent held-out predictions using fitted state.
    %   Title and Provenance describe the input source and split design.
    %   FeatureSchema may contain a fitted schema retained in the summary.
    %   ValidationResult=CV also includes a completed ordinary, nested or
    %   selected-candidate validation report. Groups and SampleIDs describe
    %   the calibration rows used by that result. ValidationSplits restores
    %   exact split membership for older runs that did not retain it.
    %   SpecimenIDs, Conditions, Batches, ResponseNames and
    %   IncludeValidationPlots configure its regression diagnostics.
    %
    %   ModelDescriptionSHA256 fingerprints documented fitted factors and
    %   preprocessing step types. Predictor spectra and fitted model
    %   objects stay in memory. Optional validation evidence includes
    %   observed responses, predictions and row identifiers. The caller's figures,
    %   current folder and random-stream handle/state are preserved.
    %
    %   See also patworks.io.FeatureSchema, patworks.io.importSpectra,
    %       patworks.inspector.PLSInspector
    arguments
        model
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        Y {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.OutputFolder {mustBeTextScalar} = ""
        options.XTest = []
        options.YTest = []
        options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
        options.Title {mustBeTextScalar} = "PLS model validation"
        options.Provenance (1,1) {mustBeA(options.Provenance,'struct')} = struct()
        options.FeatureSchema = []
        options.ValidationResult = []
        options.Groups = []
        options.SampleIDs = []
        options.ValidationSplits = []
        options.SpecimenIDs = []
        options.Conditions = []
        options.Batches = []
        options.ResponseNames = []
        options.IncludeValidationPlots (1,1) logical = false
        options.MaxPlotComponents (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
            mustBeInteger,mustBePositive} = 6
    end
    if isempty(options.ValidationResult) && ...
            (~isempty(options.Groups) || ~isempty(options.SampleIDs) || ~isempty(options.ValidationSplits) || ...
             ~isempty(options.SpecimenIDs) || ~isempty(options.Conditions) || ~isempty(options.Batches) || ...
             ~isempty(options.ResponseNames) || options.IncludeValidationPlots)
        error('patworks:integration:ValidationEvidence','Validation metadata and plot options require ValidationResult.');
    end
    result=patworks.validation.internal.writeReportFolder(options.OutputFolder, ...
        @(stage,output)exportModel(model,X,Y,options,stage,output));
end
function result=exportModel(model,X,Y,options,output,published)
    stream=RandStream.getGlobalStream(); state=stream.State;
    folder=pwd;
    restore=onCleanup(@()restoreCaller(stream,state,folder)); %#ok<NASGU>
    inspector=patworks.inspector.PLSInspector(model,X,Y, ...
        XTest=options.XTest,YTest=options.YTest,Metadata=options.Metadata);
    closeInspector=onCleanup(@()inspector.closeFigures()); %#ok<NASGU>
    estimator=inspector.Estimator;
    schema=[];
    if ~isempty(options.FeatureSchema)
        if ~isa(options.FeatureSchema,'patworks.io.FeatureSchema') || ...
                ~options.FeatureSchema.IsFitted
            error('patworks:integration:InvalidFeatureSchema','Supply a fitted FeatureSchema.');
        end
        schema=options.FeatureSchema.Schema;
    else
        for index=1:numel(inspector.Preprocessing)
            step=inspector.Preprocessing{index};
            if isa(step,'patworks.io.FeatureSchema')
                schema=step.Schema;
                break
            end
        end
    end
    description=struct('ModelClass',string(class(model)), ...
        'EstimatorClass',string(class(estimator)), ...
        'NumComponents',estimator.NumComponents,'NumFeatures',inspector.NumFeatures, ...
        'NumTargets',estimator.NumTargets,'XMean',estimator.XMean, ...
        'YMean',estimator.YMean,'Coef',estimator.Coef, ...
        'XRotations',estimator.XRotations,'YLoadings',estimator.YLoadings, ...
        'PreprocessingTypes',string(cellfun(@class,inspector.Preprocessing,'UniformOutput',false)), ...
        'Scope',"Public fitted factors and preprocessing types; not full model serialization");
    description.XScale=estimator.XStd;description.YScale=estimator.YStd;
    summary=struct('Title',string(options.Title), ...
        'CreatedUTC',string(datetime('now',TimeZone='UTC')), ...
        'MATLABVersion',string(version),'ModelRefitted',false, ...
        'Provenance',options.Provenance,'FeatureSchema',schema,'Splits',struct(), ...
        'MetricsNote',"Descriptive calibration and supplied held-out errors; no automatic cross-validation");
    names=fieldnames(inspector.Datasets);
    for index=1:numel(names)
        name=names{index}; data=inspector.getDataset(name);
        prediction=inspector.getPredictions(name);
        pm=patworks.regression.internal.predictionMetrics(double(data.Y),prediction);
        summary.Splits.(name)=struct('Samples',size(data.X,1), ...
            'RMSE',pm.RMSE,'MAE',pm.MAE,'Bias',pm.Bias, ...
            'SEP',pm.SEP,'Syx',pm.Syx,'R2',pm.R2, ...
            'Slope',pm.Slope,'Intercept',pm.Intercept);
    end
    if ~isempty(options.ValidationResult)
        patworks.validation.writeValidationReport(options.ValidationResult, ...
            OutputFolder=fullfile(output,'validation'),Observed=Y,Groups=options.Groups, ...
            SampleIDs=options.SampleIDs,Splits=options.ValidationSplits, ...
            SpecimenIDs=options.SpecimenIDs,Conditions=options.Conditions,Batches=options.Batches, ...
            ResponseNames=options.ResponseNames,IncludePlots=options.IncludeValidationPlots);
        summary.ValidationReport="validation/validation.html";
    end
    % Validate JSON-compatible provenance before creating report artifacts.
    jsonencode(summary); jsonencode(description);
    descriptionFile=fullfile(output,'model-description.json');
    writelines(string(jsonencode(description,PrettyPrint=true)),descriptionFile,Encoding='UTF-8');
    summary.ModelDescriptionSHA256=patworks.internal.handoffFileHash(descriptionFile);
    images=strings(0,1); imageCaptions=strings(0,1);
    datasets=string(names).';
    for target=1:estimator.NumTargets
        fig=inspector.createPredictedVsActualPlot(datasets, ...
            TargetIndex=target,Visible='off',ColorBy=[]);
        palette=patworks.plotting.internal.colorMap('tab10');
        for splitIndex=1:numel(datasets)
            points=findobj(fig,'Type','scatter','DisplayName',datasets(splitIndex));
            for pointIndex=1:numel(points)
                points(pointIndex).CData=palette(mod(splitIndex-1,size(palette,1))+1,:);
            end
        end
        name="predicted-target-"+string(target)+".png";
        exportFigure(fig,fullfile(output,name));
        images(end+1,1)=name; %#ok<AGROW>
        imageCaptions(end+1,1)="Observed and predicted response "+string(target); %#ok<AGROW>
    end
    components=1:min(estimator.NumComponents,options.MaxPlotComponents);
    cal=patworks.inspector.plsInnerRelations(model,X,Y, ...
        Components=components,Metadata=options.Metadata);
    testX=[]; testY=[];
    if ~isempty(options.XTest)
        test=patworks.inspector.plsInnerRelations(model,options.XTest,options.YTest, ...
            Components=components,Metadata=options.Metadata);
        testX=test.XScores; testY=test.YScores;
    end
    relationPlot=patworks.plotting.InnerRelationsPlot(cal.XScores,cal.YScores, ...
        ComponentNumbers=components,ScoreDefinition=cal.ScoreDefinition, ...
        XTestScores=testX,YTestScores=testY);
    fig=relationPlot.show(Visible='off');
    exportFigure(fig,fullfile(output,'inner-relations.png'));
    images(end+1,1)="inner-relations.png";
    imageCaptions(end+1,1)="Observed-response inner relations; lines fitted on calibration only";
    summary.InnerRelationComponents=components;
    summary.InnerRelationDefinition=cal.ScoreDefinition;
    summary.FigureFiles=images;
    summaryFile=fullfile(output,'report.json');
    writelines(string(jsonencode(summary,PrettyPrint=true)),summaryFile,Encoding='UTF-8');
    html=htmlDocument(summary,images,imageCaptions);
    htmlFile=fullfile(output,'report.html');
    writelines(html,htmlFile,Encoding='UTF-8');
    result=struct('HTMLFile',fullfile(published,'report.html'),'SummaryFile',fullfile(published,'report.json'), ...
        'ModelDescriptionFile',fullfile(published,'model-description.json'),'FigureFiles',fullfile(published,images), ...
        'OutputFolder',published,'ModelDescriptionSHA256',summary.ModelDescriptionSHA256);
    if isfield(summary,'ValidationReport')
        result.ValidationReportFile=fullfile(published,'validation','validation.html');
    end
end
function exportFigure(fig,file)
    cleanup=onCleanup(@()delete(fig));
    exportgraphics(fig,file,Resolution=150);
    clear cleanup
end
function restoreCaller(stream,state,folder)
    stream.State=state; RandStream.setGlobalStream(stream); cd(folder);
end
function html=htmlDocument(summary,images,captions)
    escapeHTML=@patworks.validation.internal.escapeHTML;
    reportTitle=escapeHTML(summary.Title);
    css=patworks.validation.internal.reportStyle();
    html=["<!doctype html><html lang=""en""><head><meta charset=""utf-8"">"; ...
        "<meta name=""viewport"" content=""width=device-width, initial-scale=1"">"; ...
        "<title>"+reportTitle+"</title>"; css; "</head>"; ...
        "<body><h1>"+reportTitle+"</h1><p>Fitted model reused without recalibration. "+ ...
        escapeHTML(summary.MetricsNote)+".</p><div class=""scroll""><table><thead><tr><th>Split</th><th>Response</th><th>N</th><th>RMSE</th><th>MAE</th><th>Bias</th><th>SEP</th><th>Syx</th><th>R²</th><th>Slope</th><th>Intercept</th></tr></thead><tbody>"];
    names=fieldnames(summary.Splits);
    for index=1:numel(names)
        values=summary.Splits.(names{index});
        for target=1:numel(values.RMSE)
            html(end+1,1)="<tr><td>"+string(names{index})+"</td><td>"+target+ ...
                "</td><td>"+values.Samples+"</td><td>"+compose('%.8g',values.RMSE(target))+ ...
                "</td><td>"+compose('%.8g',values.MAE(target))+ ...
                "</td><td>"+compose('%.8g',values.Bias(target))+ ...
                "</td><td>"+compose('%.8g',values.SEP(target))+ ...
                "</td><td>"+compose('%.8g',values.Syx(target))+ ...
                "</td><td>"+compose('%.8g',values.R2(target))+ ...
                "</td><td>"+compose('%.8g',values.Slope(target))+ ...
                "</td><td>"+compose('%.8g',values.Intercept(target))+"</td></tr>"; %#ok<AGROW>
        end
    end
    html(end+1,1)="</tbody></table></div><p>Model description SHA256: <code>"+ ...
        summary.ModelDescriptionSHA256+"</code>. This describes public fitted factors, not a full serialization.</p>";
    html(end+1,1)="<p>Provenance: <code>"+escapeHTML(string(jsonencode(summary.Provenance)))+"</code></p>";
    if isfield(summary,'ValidationReport')
        html(end+1,1)="<p><a href=""validation/validation.html"">Completed cross-validation evidence</a></p>";
    end
    for index=1:numel(images)
        html(end+1,1)="<figure><img src="""+images(index)+""" alt="""+ ...
            escapeHTML(captions(index))+"""><figcaption>"+escapeHTML(captions(index))+ ...
            "</figcaption></figure>"; %#ok<AGROW>
    end
    html(end+1,1)="<p><a href=""report.json"">Numerical summary</a> | <a href=""model-description.json"">Model description</a></p></body></html>";
end
