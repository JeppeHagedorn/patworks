function result = demoCalibrationReport(options)
    %demoCalibrationReport - Hand a calibration over as a report: one call, then your own
    %   RESULT = demoCalibrationReport fits an SNV + PLS calibration to
    %   synthetic NIR spectra, cross-validates it, writes the one-call
    %   calibration report as a single self-contained HTML file in a new
    %   folder under tempdir, and builds a two-section summary with
    %   patworks.report.Report saved as Markdown and JSON next to it.
    %
    %   RESULT = demoCalibrationReport(Visible="off") hides figures.
    %
    %   RESULT has Figures, Metrics and Files (Folder, Report, Markdown,
    %   JSON: the paths written).
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.report.calibration, patworks.report.Report,
    %       patworks.modelSelection.crossValidate
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    data = analyteSpectra();
    cal = data.role("calibration");
    test = data.role("test");
    folder = string(tempname);

    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Fit the calibration and cross-validate it", ...
        "SNV, mean centring and a three-component PLS model, fitted on the calibration spectra. crossValidate refits an unfitted copy in each of five folds, so every calibration sample also gets a prediction from a model that never saw it.");
    % @demo 1
    template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.preprocessing.MeanCenter(), patworks.regression.PLS(NumComponents=3)});
    model = fit(template, cal);
    splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=5);
    cv = patworks.modelSelection.crossValidate(template, cal.X, cal.Y, Splits=splits, ...
        Metadata=cal.metadata(), NJobs=1);
    fitPlot = patworks.plot.predicted(model, cal, cal, Predictions={[], cv.OutOfFoldPredictions}, ...
        Names=["calibration", "cross-validation"], Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,fitPlot.Figure);
    demoSupport.observe(options.PauseBetweenSteps,fitPlot.Info.Metrics);

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Write the calibration report", ...
        "One call writes summary and checks, data, pipeline, preprocessing, performance, T2/Q diagnostics, interpretation and provenance into one HTML file with the images embedded. The model is never refitted: every number comes from its predictions.");
    % @demo 2
    [calReport, reportFiles] = patworks.report.calibration(model, cal, test, CrossValidation=cv, ...
        Author="PATworks demo", OutputFile=fullfile(folder, "calibration-report.html"), Resolution=96);
    blocks = [calReport.Sections.Blocks];
    numFigures = sum(cellfun(@(block) block.Kind == "figure", blocks));
    % @end
    sections = table([calReport.Sections.Title].', ...
        arrayfun(@(section) numel(section.Blocks), calReport.Sections).', ...
        'VariableNames', ["Section", "Blocks"]);
    demoSupport.observe(options.PauseBetweenSteps,sections);
    fprintf('Calibration report (%d sections, %d figures): %s\n', numel(calReport.Sections), ...
        numFigures, reportFiles.HTMLFile);

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Build a two-section summary of your own", ...
        "patworks.report.Report is the builder behind the report: add sections, text, metric cards, figures and key values, then save. The JSON reads back with jsondecode; the Markdown has its figure as a PNG next to it.");
    % @demo 3
    overview = calReport.toStruct();
    card = overview.Sections{1}.Metrics{1}.Values;
    checks = splitlines(overview.Sections{1}.Text{2});
    onePage = patworks.report.Report("Calibration summary", Author="PATworks demo");
    onePage.addSection("Performance");
    onePage.addMetrics(struct('RMSEC', card.RMSEC, 'RMSECV', card.RMSECV, 'RMSEP', card.RMSEP), ...
        Caption="Errors in % w/w");
    onePage.addFigure(fitPlot, Caption="Calibration and cross-validated predictions", Width=60);
    onePage.addSection("Checks");
    onePage.addText(checks);
    onePage.addKeyValue("Full report", reportFiles.HTMLFile);
    summaryFiles = onePage.save(fullfile(folder, "summary.md"), Format=["md", "json"]);
    % @end
    readBack = jsondecode(fileread(summaryFiles.JSONFile));
    demoSupport.observe(options.PauseBetweenSteps,string({readBack.Sections.Title}));

    files = struct('Folder', folder, 'Report', reportFiles.HTMLFile, ...
        'Markdown', summaryFiles.MarkdownFile, 'JSON', summaryFiles.JSONFile);
    metrics = struct('CalibrationRows',cal.NumSamples,'TestRows',test.NumSamples, ...
        'RMSEC',card.RMSEC,'RMSECV',card.RMSECV,'RMSEP',card.RMSEP, ...
        'Flags',nnz(contains(checks, "**Flag:**")), ...
        'ReportSections',numel(calReport.Sections),'ReportFigures',numFigures, ...
        'SummarySections',numel(onePage.Sections));
    result = demoSupport.result(mfilename,fitPlot.Figure,metrics, ...
        'Synthetic spectra; every file is written to a new folder under tempdir.');
    result.Files = files;
    result.Report = calReport;
end

function data = analyteSpectra()
    % 80 synthetic NIR spectra: an analyte band at 1210 nm and an
    % interferent at 1400 nm under multiplicative scatter and offset.
    % Every fourth spectrum is a test spectrum.
    stream = RandStream('mt19937ar', 'Seed', 2402);
    wavelength = 1000:4:1600;
    band = @(centre, width) exp(-((wavelength - centre) / width).^2);
    n = 80;
    analyte = 2 + 8 * rand(stream, n, 1);
    interferent = rand(stream, n, 1);
    gain = 0.85 + 0.3 * rand(stream, n, 1);
    offset = 0.1 * randn(stream, n, 1);
    chemistry = 0.6 + 0.04 * analyte * band(1210, 30) + 0.3 * interferent * band(1400, 60) ...
        + 0.4 * band(1500, 120);
    X = gain .* chemistry + offset + 0.002 * randn(stream, n, numel(wavelength));
    role = repmat("calibration", n, 1);
    role(mod((1:n).', 4) == 0) = "test";
    data = patworks.SpectralData(X, Axis=wavelength, AxisName="Wavelength", AxisUnits="nm", ...
        Y=analyte, ResponseNames="Analyte", ResponseUnits="% w/w", ...
        Samples=table(role, 'VariableNames', {'Role'}), Name="synthetic tablets");
end
