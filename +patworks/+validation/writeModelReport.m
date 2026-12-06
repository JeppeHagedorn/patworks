function result=writeModelReport(model,X,Y,options)
    %writeModelReport - Export a fitted PLS model's diagnostics as an HTML report
    %   R = patworks.validation.writeModelReport(MODEL, X, Y, OutputFolder=F)
    %   writes a report for a fitted PLS model (or Pipeline ending in PLS) and
    %   its calibration data X, Y: report.html, report.json with the error
    %   statistics, model-description.json and PNG diagnostic plots. Nothing is
    %   refitted. Use it to hand over a finished model; add an independent
    %   test set and a completed cross-validation for the full evidence. Use
    %   writeValidationReport for a validation run alone.
    %
    %   Inputs:
    %       MODEL - fitted patworks.regression.PLS or Pipeline ending in PLS
    %       X, Y  - calibration spectra and responses (numeric matrices)
    %
    %   Options:
    %       OutputFolder     - new or empty folder (required); never overwritten
    %       XTest, YTest     - independent test set predicted with the fitted model
    %       Title            - report title (default "PLS model validation")
    %       Provenance       - struct describing the data source and split design
    %       Metadata         - metadata passed to the model (default struct())
    %       FeatureSchema    - fitted patworks.io.FeatureSchema to record
    %       MaxPlotComponents - most components drawn in the plots (default 6)
    %       CrossValidation  - completed crossValidate, nestedValidate or search
    %                          result; adds a validation/ subreport
    %       With CrossValidation only (as in writeValidationReport):
    %       Groups, SampleIDs - group and identifier of each calibration row
    %       ValidationSplits - splits for older results that did not keep them
    %       SpecimenIDs, Conditions, Batches - acquisition of each calibration row
    %       ResponseNames    - response names for the diagnostics
    %       IncludeValidationPlots - add the split map and residual plots (default false)
    %
    %   Result:
    %       HTMLFile, SummaryFile (report.json), ModelDescriptionFile,
    %       FigureFiles, OutputFolder, ModelDescriptionSHA256 (fingerprint of the
    %       documented model), ValidationReportFile (with CrossValidation)
    %
    %   Notes:
    %       Spectra and the model object are not written; the validation
    %       subreport does contain responses, predictions and row identifiers.
    %       The caller's figures, current folder and random state are left
    %       unchanged.
    %       ValidationResult= is a deprecated alias of CrossValidation= (warns once per session).
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration"); test = d.role("test");
    %       model = fit(patworks.regression.PLS(NumComponents=4), cal.X, cal.Y);
    %       report = patworks.validation.writeModelReport(model, cal.X, cal.Y, ...
    %           XTest=test.X, YTest=test.Y, OutputFolder=tempname);
    %       disp(report.HTMLFile)
    %
    %   See also writeValidationReport, writePairedModelReport,
    %       patworks.inspector.PLSInspector, patworks.io.FeatureSchema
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
        options.CrossValidation = []
        options.ValidationResult   % deprecated alias of CrossValidation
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
    options = patworks.internal.deprecatedOption(options, "ValidationResult", "CrossValidation", "patworks.validation.writeModelReport", []);
    if isempty(options.CrossValidation) && ...
            (~isempty(options.Groups) || ~isempty(options.SampleIDs) || ~isempty(options.ValidationSplits) || ...
             ~isempty(options.SpecimenIDs) || ~isempty(options.Conditions) || ~isempty(options.Batches) || ...
             ~isempty(options.ResponseNames) || options.IncludeValidationPlots)
        error('patworks:integration:ValidationEvidence','Validation metadata and plot options require CrossValidation.');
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
        'NumTargets',estimator.NumResponses,'NumResponses',estimator.NumResponses,'XMean',estimator.XMean, ...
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
    if ~isempty(options.CrossValidation)
        patworks.validation.writeValidationReport(options.CrossValidation, ...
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
    for target=1:estimator.NumResponses
        fig=inspector.createPredictedVsActualPlot(datasets, ...
            Response=target,Visible='off',ColorBy=[]);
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
