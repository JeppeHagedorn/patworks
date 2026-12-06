function [report, files] = calibration(model, cal, test, options)
    %calibration - Report a fitted regression model in one call: data, errors, diagnostics
    %   R = patworks.report.calibration(MODEL,CAL,TEST) builds a
    %   patworks.report.Report for a fitted regression model (PLS, PCR, MLR,
    %   ... or a Pipeline ending in one) with its calibration SpectralData
    %   CAL and an optional test SpectralData TEST ([] for none). The model
    %   is never refitted: every number comes from its predictions. Use it
    %   to hand a calibration over for review; build your own with
    %   patworks.report.Report when you need other content.
    %
    %   [R,FILES] = patworks.report.calibration(...,OutputFile="cal.html")
    %   also saves it (see Report/save for FILES).
    %
    %   Sections (each opens with one line on how to read it):
    %       summary        - metrics card (n, RMSEC, RMSECV, RMSEP, SEP, bias,
    %                        slope, Syx, R²) and checks that raise flags
    %       data           - spectra coloured by the response; n, response
    %                        and axis range per set
    %       pipeline       - the steps of the model
    %       preprocessing  - spectra before and after the steps (at most 3)
    %       selection      - CV curve, candidates or screening (with Search)
    %       performance    - metrics per set, predicted vs reference
    %                        (calibration, CV, test), residuals, Bland-Altman
    %       diagnostics    - T²/Q outlier map, flagged samples, Cook's distance
    %       interpretation - regression vector, VIP, loadings, scores
    %       uncertainty    - bootstrap bands (with Bootstrap)
    %       provenance     - versions, data, model settings, seeds
    %
    %   Options:
    %       CrossValidation - crossValidate or nestedValidate result; its
    %                         OutOfFoldPredictions give RMSECV
    %       Splits, Template - instead of CrossValidation: run
    %                         crossValidate(Template, ...) on these splits
    %                         of CAL (Seed 2300) for out-of-fold predictions;
    %                         Template is an unfitted copy of the model
    %       Search          - plsPathSearch, gridSearch or screenPLS result
    %       Bootstrap       - bootstrapPLS (or bootstrapPCA) result
    %       Response        - response index or name (default 1)
    %       Units           - response units, when CAL has none (default: CAL's)
    %       Title           - report title (default "Calibration report: <response>")
    %       Author          - author line (default none)
    %       Notes           - free text added to the summary (markdown-light)
    %       Sections        - subset of the section names above (default all)
    %       OutputFile      - save to this file (.html: one self-contained file)
    %       OutputFolder    - save to this new or empty folder (index.html,
    %                         report.json, figures/, evidence/)
    %       Format          - formats to write: "html", "json", "md", "pdf"
    %       Overwrite       - replace existing output files (default false)
    %       Resolution      - figure resolution in dpi (default 150)
    %       KeepFigures     - leave the figures open (default false: every
    %                         figure the report opens is closed)
    %
    %   Flags use stated rules only: slope differs from 1, or bias from 0,
    %   by more than 2 standard errors (test set with at least 3 reference
    %   values, else cross-validation; a skipped check says why); more test
    %   samples outside the 95 % T² or Q limits set on calibration than
    %   chance explains: with p = 1 - 0.95² of in-population samples
    %   outside either limit, a flag when P(X >= k | n, p) < 0.01 for k of
    %   n test samples outside (binomial; the samples are listed under
    %   Diagnostics either way); test reference values outside the
    %   calibration range.
    %
    %   Notes:
    %       Test responses are matched to CAL's by name (by position only
    %       when the test responses are unnamed); a test set without the
    %       reported response gets no RMSEP and the summary says why.
    %       The model must predict Response: a model with fewer response
    %       columns errors (patworks:plot:ResponseMismatch).
    %       A plot that does not apply to the model (e.g. VIP of MLR) is
    %       replaced by a note with the reason; any other plot error stops
    %       the report.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    %           patworks.regression.PLS(NumComponents=4)}), cal);
    %       s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
    %       cv = patworks.modelSelection.crossValidate(patworks.Pipeline({ ...
    %           patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=4)}), ...
    %           cal.X, cal.Y, Splits=s);
    %       [r, files] = patworks.report.calibration(model, cal, d.role("test"), ...
    %           CrossValidation=cv, OutputFile=fullfile(tempname, "beer.html"));
    %       disp(files.HTMLFile)
    %
    %   See also patworks.report.Report, patworks.report.classification,
    %       patworks.plot.predicted, patworks.validation.writeModelReport
    arguments
        model
        cal (1,1) patworks.SpectralData
        test = []
        options.CrossValidation = []
        options.Splits = []
        options.Template = []
        options.Search = []
        options.Bootstrap = []
        options.Response = 1
        options.Units (1,1) string = missing
        options.Title (1,1) string = missing
        options.Author (1,1) string = ""
        options.Notes string = strings(0, 1)
        options.Sections string {mustBeMember(options.Sections, ["summary", "data", "pipeline", ...
            "preprocessing", "selection", "performance", "diagnostics", "interpretation", ...
            "uncertainty", "provenance"])} = ["summary", "data", "pipeline", "preprocessing", ...
            "selection", "performance", "diagnostics", "interpretation", "uncertainty", "provenance"]
        options.OutputFile (1,1) string = ""
        options.OutputFolder (1,1) string = ""
        options.Format string {mustBeMember(options.Format, ["html", "pdf", "json", "md"])} = strings(1, 0)
        options.Overwrite (1,1) logical = false
        options.Resolution (1,1) double {mustBePositive} = 150
        options.KeepFigures (1,1) logical = false
    end
    before = findall(groot, 'Type', 'figure');
    if ~options.KeepFigures
        closer = onCleanup(@() patworks.report.internal.closeNewFigures(before)); %#ok<NASGU>
    end

    % --- Check the inputs -------------------------------------------------
    checkModel(model, []);   % fitted model first: describing an unfitted pipeline fails
    [modelText, estimator] = patworks.plot.internal.describeModel(model);
    checkModel(model, estimator);
    test = checkTest(test, cal);
    r = responseIndex(options.Response, cal);
    [test, testNote] = patworks.report.internal.alignResponses(test, cal, r);
    if ~ismissing(options.Units)
        cal = patworks.report.internal.withResponseUnits(cal, r, options.Units);
        test = patworks.report.internal.withResponseUnits(test, r, options.Units);
    end
    if strlength(options.OutputFile) > 0 && strlength(options.OutputFolder) > 0
        error('patworks:report:Output', 'Give OutputFile or OutputFolder, not both.');
    end
    if ~isempty(options.Splits) && isempty(options.Template)
        error('patworks:report:NeedTemplate', ['Splits needs Template= (an unfitted copy of the ' ...
            'model) so that cross-validation never refits the supplied model.']);
    end
    if ~isempty(options.Splits) && ~isempty(options.CrossValidation)
        error('patworks:report:CrossValidation', 'Give CrossValidation or Splits, not both.');
    end
    units = cal.ResponseUnits(r);
    responseName = cal.ResponseNames(r);
    responseText = cal.responseLabel(r);
    keep = options.KeepFigures;
    include = @(name) any(options.Sections == name);

    % --- Predictions and metrics (the model is used as it is) ------------
    calReference = cal.Y(:, r);
    calPrediction = patworks.plot.internal.bPredict(model, cal, r);
    [cvPrediction, cvNote, cvAll] = crossValidatedPredictions(options, cal, r);
    hasCV = ~isempty(cvPrediction);
    testReference = zeros(0, 1);
    testPrediction = zeros(0, 1);
    if ~isempty(test)
        testPrediction = patworks.plot.internal.bPredict(model, test, r);
        testReference = test.Y(:, r);   % aligned to CAL's responses by name
    end
    hasTestReference = any(isfinite(testReference));

    metrics = patworks.report.internal.metricsRow("calibration", "RMSEC", calReference, calPrediction);
    if hasCV
        metrics = [metrics; patworks.report.internal.metricsRow("cross-validation", "RMSECV", ...
            calReference, cvPrediction)];
    end
    if hasTestReference
        metrics = [metrics; patworks.report.internal.metricsRow("test", "RMSEP", ...
            testReference, testPrediction)];
    end
    if isempty(metrics)
        error('patworks:report:NoResponse', 'CAL has no finite reference values for response %d.', r);
    end
    primary = metrics(end, :);   % test, else cross-validation, else calibration

    combined = patworks.report.internal.combineSets(cal, test);
    roles = string(combined.Samples.Role);
    [outliers, outlierProblem] = outlierStatistics(model, combined, cal);

    % --- The report ----------------------------------------------------------
    titleText = options.Title;
    if ismissing(titleText)
        titleText = "Calibration report: " + responseName;
    end
    subtitleParts = [modelText, cal.Name];
    report = patworks.report.Report(titleText, ...
        Subtitle=strjoin(subtitleParts(strlength(subtitleParts) > 0), "  ·  "), ...
        Author=options.Author, Resolution=options.Resolution);
    unitsText = unitSuffix(units);

    if include("summary")
        report.addSection("Summary");
        report.addText("How to read: the errors are in the response units" + unitsText + ...
            "; RMSEP on the test set estimates the error on future samples, RMSEC is optimistic, " + ...
            "and every flag below states the rule that raised it.", Style="note");
        [card, labels] = summaryCard(metrics, primary, cal, test, units);
        report.addMetrics(card, Caption="Model performance", Labels=labels);
        report.addKeyValue(["Model", "Response", "Calibration data", "Test data", ...
            "SEP, bias, slope, Syx and R² from"], ...
            [modelText, responseText, describeSet(cal), describeSet(test), primary.Set]);
        report.addText(checks(metrics, outliers, outlierProblem, roles, calReference, ...
            testReference, units, testNote));
        if ~isempty(options.Notes)
            report.addText(["**Notes**"; ""; options.Notes(:)]);
        end
    end

    if include("data")
        report.addSection("Data");
        report.addText("How to read: each spectrum is coloured by its reference value; look for " + ...
            "spectra that stand apart, and check in the table that the test range lies inside " + ...
            "the calibration range.", Style="note");
        addPlot(report, keep, "Spectra coloured by " + responseText, 100, ...
            @() patworks.plot.spectra(combined, ColorBy=responseName, Visible="off"));
        report.addTable(dataTable(cal, test, r), Caption="Samples, response and axis range per set");
        if strlength(testNote) > 0
            report.addText("No test reference values for " + responseText + ": " + testNote + ...
                ".", Style="note");
        end
    end

    if include("pipeline")
        report.addSection("Pipeline");
        report.addText("How to read: the steps run in this order on every new spectrum; each was " + ...
            "fitted on the calibration data only and is reused unchanged for prediction.", Style="note");
        if hasCV
            addPlot(report, keep, "How the model was built", 100, ...
                @() patworks.plot.pipeline(model, cal, Predictions=cvAll, Response=r, Visible="off"));
        else
            addPlot(report, keep, "How the model was built", 100, ...
                @() patworks.plot.pipeline(model, cal, Response=r, Visible="off"));
        end
        pipe = model;
        if ~isa(pipe, 'patworks.Pipeline')
            pipe = patworks.Pipeline.fromFittedSteps({model});
        end
        report.addTable(summary(pipe), Caption="Steps of the fitted model", MaxRows=100);
    end

    if include("preprocessing")
        report.addSection("Preprocessing");
        report.addText("How to read: the raw spectra and the spectra after the preprocessing " + ...
            "steps; differences that remain after preprocessing are what the model sees.", Style="note");
        if isa(model, 'patworks.Pipeline') && numel(model.Steps) > 1
            numPrep = numel(model.Steps) - 1;
            stages = 0:numPrep;
            if numel(stages) > 3
                stages = unique([0, ceil(numPrep / 2), numPrep]);   % at most three figures
            end
            addPlot(report, keep, "Spectra by preprocessing stage", 100, ...
                @() patworks.plot.preprocessing(model, cal, Steps=stages, ColorBy=responseName, ...
                Visible="off"));
        else
            report.addText("The model has no preprocessing steps.");
        end
    end

    if include("selection") && ~isempty(options.Search)
        report.addSection("Model selection");
        report.addText("How to read: lower cross-validated error is better, but prefer the " + ...
            "fewest components whose error is close to the lowest; the chosen model is marked.", ...
            Style="note");
        addSearch(report, keep, options.Search, cal, units);
    end

    if include("performance")
        report.addSection("Performance");
        report.addText("How to read: points should follow the 1:1 line with a slope near 1 and " + ...
            "a bias near 0; residuals should scatter randomly around zero. The residual limits " + ...
            "are the bias ± 2 SD and the Bland-Altman limits of agreement the bias ± 1.96 SD of " + ...
            "the same differences (prediction − reference); check whether they are acceptable " + ...
            "for the intended use.", Style="note");
        report.addMetrics(metrics, Caption="Prediction metrics per set (predictionMetrics; errors" + ...
            unitsText + "; SlopeSE = Syx / sqrt(sum((y - mean(y))²)))");
        if hasTestReference
            addPlot(report, keep, "Predicted against reference: calibration and test", 60, ...
                @() patworks.plot.predicted(model, cal, test, Response=r, ...
                Names=["calibration", "test"], Visible="off"));
        else
            addPlot(report, keep, "Predicted against reference: calibration", 60, ...
                @() patworks.plot.predicted(model, cal, Response=r, Names="calibration", Visible="off"));
        end
        if hasCV
            addPlot(report, keep, "Predicted against reference: calibration and cross-validation", 60, ...
                @() patworks.plot.predicted(model, cal, cal, Response=r, ...
                Predictions={[], cvAll}, Names=["calibration", "cross-validation"], ...
                Visible="off"));
        end
        if strlength(cvNote) > 0
            report.addText(cvNote, Style="note");
        end
        if hasTestReference
            addPlot(report, keep, "Residuals of the test set (limits: bias ± 2 SD)", 80, ...
                @() patworks.plot.residuals(model, test, Limits=true, Response=r, Visible="off"));
            addPlot(report, keep, "Agreement with the reference method (test set; bias ± 1.96 SD)", 80, ...
                @() patworks.plot.blandAltman(model, test, Response=r, Visible="off"));
        elseif hasCV
            addPlot(report, keep, "Residuals of the cross-validated predictions (limits: bias ± 2 SD)", 80, ...
                @() patworks.plot.residuals(cvAll, cal, Limits=true, Response=r, Visible="off"));
        else
            addPlot(report, keep, "Residuals of the calibration set (limits: bias ± 2 SD)", 80, ...
                @() patworks.plot.residuals(model, cal, Limits=true, Response=r, Visible="off"));
        end
    end

    if include("diagnostics")
        report.addSection("Diagnostics");
        report.addText("How to read: samples right of the T² limit are extreme within the model, " + ...
            "samples above the Q limit contain structure the model lacks; both limits (95 %, the " + ...
            "T² limit in its form for new samples) are set on the calibration data, so about 5 % " + ...
            "of samples per limit fall outside by chance. Cook's distance shows which " + ...
            "calibration samples move the model most.", Style="note");
        h = addPlot(report, keep, "Outlier map: Hotelling T² against Q", 60, ...
            @() patworks.plot.outlierMap(model, combined, Calibration=cal, ColorBy="role", ...
            Visible="off"));
        if ~isempty(h)
            report.addTable(flaggedSamples(h.Data, roles), Caption=sprintf( ...
                "Samples outside the T² limit (%.4g) or the Q limit (%.4g)", h.Info.T2Limit, h.Info.QLimit));
        end
        addPlot(report, keep, "Cook's distance of the calibration samples", 80, ...
            @() patworks.plot.distances(model, cal, Statistic="cooks", Response=r, Visible="off"));
    end

    if include("interpretation")
        report.addSection("Interpretation");
        report.addText("How to read: the regression vector and VIP show which variables drive the " + ...
            "prediction (VIP above 1: more than average); loadings show what each component " + ...
            "describes; scores show how the samples group. All are in the preprocessed space.", ...
            Style="note");
        addPlot(report, keep, "Regression vector", 100, ...
            @() patworks.plot.coefficients(model, cal, Response=r, Visible="off"));
        addPlot(report, keep, "Variable importance (VIP)", 100, ...
            @() patworks.plot.importance(model, cal, Visible="off"));
        addPlot(report, keep, "Loadings of the first components", 100, ...
            @() patworks.plot.loadings(model, cal, Visible="off"));
        addPlot(report, keep, "Scores of calibration and test samples", 60, ...
            @() patworks.plot.scores(model, combined, ColorBy="role", Visible="off"));
    end

    if include("uncertainty") && ~isempty(options.Bootstrap)
        report.addSection("Uncertainty");
        report.addText("How to read: the inner band is the pointwise interval, the wider band " + ...
            "holds for all variables at once; variables whose band excludes zero (or stays above " + ...
            "the VIP threshold) matter beyond resampling noise.", Style="note");
        addBootstrap(report, keep, options.Bootstrap, cal);
    end

    if include("provenance")
        report.addSection("Provenance");
        report.addText("How to read: what produced this report, so that it can be reproduced.", ...
            Style="note");
        addProvenance(report, model, estimator, cal, test, options, cvNote);
    end
    report.Provenance = provenanceStruct(model, estimator, cal, test, options, cvNote);

    files = struct();
    target = options.OutputFile;
    if strlength(options.OutputFolder) > 0
        target = options.OutputFolder;
    end
    if strlength(target) > 0
        files = report.save(target, Format=options.Format, Overwrite=options.Overwrite, ...
            Resolution=options.Resolution);
    end
end

% ---------------------------------------------------------------------------
% Inputs

function checkModel(model, estimator)
    if ~isobject(model) || ~ismethod(model, 'predict')
        error('patworks:report:Model', 'Supply a fitted regression model or a Pipeline ending in one.');
    end
    if isprop(model, 'IsFitted') && ~model.IsFitted
        error('patworks:report:NotFitted', 'Fit the model first and pass the fitted copy.');
    end
    if ~isempty(estimator) && isprop(estimator, 'Classes')
        error('patworks:report:NotRegression', ...
            'The model is a classifier; use patworks.report.classification.');
    end
end

function test = checkTest(test, cal)
    if isempty(test)
        test = [];
        return
    end
    if ~isa(test, 'patworks.SpectralData') || ~isscalar(test)
        error('patworks:report:Data', 'TEST must be a patworks.SpectralData or [].');
    end
    if test.NumVariables ~= cal.NumVariables
        error('patworks:report:Data', 'TEST has %d variables; CAL has %d.', ...
            test.NumVariables, cal.NumVariables);
    end
end

function r = responseIndex(response, cal)
    if cal.NumResponses == 0
        error('patworks:report:NoResponse', 'CAL has no reference values (Y).');
    end
    if (isstring(response) || ischar(response)) && isscalar(string(response))
        r = find(lower(cal.ResponseNames) == lower(string(response)), 1);
        if isempty(r)
            error('patworks:report:NoResponse', 'CAL has no response "%s" (it has %s).', ...
                string(response), strjoin(cal.ResponseNames, ", "));
        end
    elseif isnumeric(response) && isscalar(response) && response == round(response) && ...
            response >= 1 && response <= cal.NumResponses
        r = double(response);
    else
        error('patworks:report:NoResponse', 'Response must be a name or an index from 1 to %d.', ...
            cal.NumResponses);
    end
end

function [prediction, note, outOfFold] = crossValidatedPredictions(options, cal, r)
    % Out-of-fold predictions of a supplied result, or of crossValidate run
    % on a fresh Template (never on the supplied fitted model). PREDICTION is
    % the column of response R; OUTOFFOLD all columns, for the plots.
    prediction = [];
    outOfFold = [];
    note = "";
    cv = options.CrossValidation;
    if ~isempty(options.Splits)
        seed = 2300;
        cv = patworks.modelSelection.crossValidate(options.Template, cal.X, cal.Y, ...
            Splits=options.Splits, Metadata=cal.metadata(), Scoring="rmse", NJobs=1, Seed=seed);
        note = "Cross-validated predictions were computed for this report by crossValidate on " + ...
            "fresh copies of Template (" + numel(options.Splits) + " splits, Seed " + seed + ").";
    end
    if isempty(cv)
        return
    end
    if ~isstruct(cv) || ~isfield(cv, 'OutOfFoldPredictions')
        error('patworks:report:CrossValidation', ...
            'CrossValidation must be a crossValidate or nestedValidate result.');
    end
    outOfFold = double(cv.OutOfFoldPredictions);
    if isempty(outOfFold)
        note = "The cross-validation result has no out-of-fold predictions (its splits do not " + ...
            "test every sample exactly once), so RMSECV is not reported.";
        return
    end
    if size(outOfFold, 1) ~= cal.NumSamples
        error('patworks:report:CrossValidation', ...
            'The cross-validation result has %d predictions for %d calibration samples.', ...
            size(outOfFold, 1), cal.NumSamples);
    end
    prediction = patworks.plot.internal.bResponseColumn(outOfFold, cal, r, strings(1, 0), ...
        "The cross-validation result");
end

% ---------------------------------------------------------------------------
% Summary

function [card, labels] = summaryCard(metrics, primary, cal, test, units)
    suffix = "";
    if strlength(units) > 0
        suffix = " (" + units + ")";
    end
    card = struct('NumCalibration', cal.NumSamples);
    labels = "n calibration";
    if ~isempty(test)
        card.NumTest = test.NumSamples;
        labels(end+1) = "n test";
    end
    for k = 1:height(metrics)
        card.(metrics.Metric(k)) = metrics.RMSE(k);
        labels(end+1) = metrics.Metric(k) + suffix; %#ok<AGROW>
    end
    card.SEP = primary.SEP;
    card.Bias = primary.Bias;
    card.Slope = primary.Slope;
    card.Syx = primary.Syx;
    card.R2 = primary.R2;
    labels = [labels, "SEP" + suffix, "Bias" + suffix, "Slope", "Syx" + suffix, "R²"];
end

function bullets = checks(metrics, outliers, outlierProblem, roles, calReference, ...
        testReference, units, testNote)
    % One bullet per check; "Flag:" marks the ones that fail. The rules are
    % written into the sentence so that no threshold is hidden.
    fmt = @(v) string(sprintf('%.3g', v));
    withUnits = @(v) fmt(v) + unitSuffix(units);
    bullets = "**Checks**";
    bullets(end+1) = "";
    if strlength(testNote) > 0
        bullets(end+1) = "- RMSEP and the test-set checks are not reported: " + testNote + ".";
    end

    % Slope and bias: the test set when it has 3 or more reference values,
    % else cross-validation; say which and why.
    minimum = 3;
    sets = metrics.Set;
    checked = [];
    if any(sets == "test")
        row = metrics(sets == "test", :);
        if row.N >= minimum
            checked = row;
        else
            bullets(end+1) = "- Slope and bias are not checked on the test set: it has only " + ...
                row.N + " samples with reference values (at least " + minimum + " are needed).";
        end
    end
    if isempty(checked) && any(sets == "cross-validation")
        row = metrics(sets == "cross-validation", :);
        if row.N >= minimum
            checked = row;
        end
    end
    if isempty(checked)
        if ~any(sets == "test") && ~any(sets == "cross-validation")
            bullets(end+1) = "- Slope and bias are not checked: they need a test set or " + ...
                "cross-validation (calibration predictions are fitted to the reference).";
        elseif ~any(sets == "test")
            bullets(end+1) = "- Slope and bias are not checked: the cross-validated predictions " + ...
                "have fewer than " + minimum + " reference values.";
        end
    else
        setName = checked.Set;
        se = checked.SlopeSE;
        sentence = "slope of the " + setName + " predictions (" + fmt(checked.Slope) + ...
            ") differs from 1 by " + fmt(abs(checked.Slope - 1)) + ", ";
        if abs(checked.Slope - 1) > 2 * se
            bullets(end+1) = "- **Flag:** the " + sentence + "more than 2 standard errors (SE " + fmt(se) + ...
                "): predictions are compressed or stretched relative to the reference.";
        else
            bullets(end+1) = "- The " + sentence + "within 2 standard errors (SE " + fmt(se) + ").";
        end
        seBias = checked.SEP / sqrt(checked.N);
        sentence = "bias of the " + setName + " predictions (" + withUnits(checked.Bias) + ") is ";
        if abs(checked.Bias) > 2 * seBias
            bullets(end+1) = "- **Flag:** the " + sentence + "more than 2 standard errors from 0 " + ...
                "(SEP/√n = " + withUnits(seBias) + ").";
        else
            bullets(end+1) = "- The " + sentence + "within 2 standard errors of 0 (SEP/√n = " + ...
                withUnits(seBias) + ").";
        end
    end

    if isempty(outliers)
        bullets(end+1) = "- T² and Q are not available for this model: " + outlierProblem;
    else
        isCal = roles == "calibration";
        calOutside = outliers.T2 > outliers.T2CalibrationLimit | outliers.Q > outliers.QLimit;
        bullets(end+1) = "- " + nnz(calOutside & isCal) + " of " + nnz(isCal) + " calibration " + ...
            "samples are outside the 95 % T² limit for calibration samples (" + ...
            fmt(outliers.T2CalibrationLimit) + ") or the Q limit (about 5 % per limit are " + ...
            "expected by chance).";
        isTest = roles == "test";
        n = nnz(isTest);
        if n > 0
            outside = outliers.T2 > outliers.T2Limit | outliers.Q > outliers.QLimit;
            [flagged, sentence] = excessOutside(nnz(outside & isTest), n, outliers.Confidence);
            if flagged
                bullets(end+1) = "- **Flag:** " + sentence;
            else
                bullets(end+1) = "- " + sentence;
            end
        end
    end

    if any(isfinite(testReference))
        low = min(calReference);
        high = max(calReference);
        count = nnz(testReference < low | testReference > high);
        rangeText = withUnits(low) + " to " + withUnits(high);
        if count > 0
            bullets(end+1) = "- **Flag:** " + count + " test samples have reference values outside " + ...
                "the calibration range (" + rangeText + "): their predictions are extrapolations.";
        else
            bullets(end+1) = "- All test reference values lie inside the calibration range (" + rangeText + ").";
        end
    end
    bullets = reshape(bullets, [], 1);
end

function [flagged, sentence] = excessOutside(k, n, confidence)
    % Flag when more test samples are outside the T² or Q limit than chance
    % explains: P(X >= k) < 0.01 for X ~ Binomial(n, 1 - confidence²), the
    % share outside either of two independent limits.
    p = 1 - confidence^2;
    tail = 1;
    if k > 0
        tail = betainc(p, k, n - k + 1);   % P(X >= k), base MATLAB
    end
    flagged = tail < 0.01;
    level = string(sprintf('%g', 100 * confidence));
    sentence = k + " of " + n + " test samples are outside the " + level + " % T² or Q " + ...
        "limits set on the calibration data; about " + string(sprintf('%.3g', 100 * p)) + ...
        " % (" + string(sprintf('%.2g', n * p)) + " samples) are expected by chance, and " + ...
        k + " or more has probability " + string(sprintf('%.2g', tail)) + ...
        " (binomial; flag below 0.01). The samples are listed under Diagnostics.";
end

function [stats, problem] = outlierStatistics(model, combined, cal)
    % T² and Q of every sample with 95 % limits set on CAL, exactly as
    % patworks.plot.outlierMap computes them; empty when not available.
    stats = [];
    problem = "";
    try
        stats = patworks.plot.internal.bOutlierStats(model, combined, cal);
    catch failure
        if ~patworks.report.internal.notApplicable(failure)
            rethrow(failure);
        end
        problem = string(failure.message);
    end
end

function description = describeSet(d)
    if isempty(d)
        description = "none";
        return
    end
    description = "n = " + d.NumSamples;
    if strlength(d.Name) > 0
        description = d.Name + " (" + description + ")";
    end
end

function suffix = unitSuffix(units)
    suffix = "";
    if strlength(units) > 0
        suffix = " " + units;
    end
end

% ---------------------------------------------------------------------------
% Sections

function h = addPlot(report, keep, caption, widthPercent, draw)
    % Draw with DRAW and add every figure it returns, or say why it is missing.
    [h, problem] = patworks.report.internal.tryPlot(draw);
    if isempty(h)
        report.addText("Not shown (" + caption + "): " + problem, Style="note");
        return
    end
    for k = 1:numel(h)
        captionText = caption;
        if numel(h) > 1 && isfield(h(k).Info, 'StepName')
            captionText = caption + ": " + string(h(k).Info.StepName);
        end
        report.addFigure(h(k), Caption=captionText, Width=widthPercent, Close=~keep);
    end
end

function data = dataTable(cal, test, r)
    sets = {cal};
    names = "calibration";
    if ~isempty(test)
        sets{end+1} = test;
        names(end+1) = "test";
    end
    n = numel(sets);
    [count, responseMin, responseMax, axisMin, axisMax, numVariables] = deal(zeros(n, 1));
    for k = 1:n
        d = sets{k};
        count(k) = d.NumSamples;
        values = NaN;
        if d.NumResponses >= r
            values = d.Y(:, r);
        end
        responseMin(k) = min(values, [], 'omitnan');
        responseMax(k) = max(values, [], 'omitnan');
        axisMin(k) = min(d.Axis);
        axisMax(k) = max(d.Axis);
        numVariables(k) = d.NumVariables;
    end
    data = table(names(:), count, responseMin, responseMax, axisMin, axisMax, numVariables, ...
        'VariableNames', {'Set', 'N', 'ResponseMin', 'ResponseMax', 'AxisMin', 'AxisMax', 'NumVariables'});
end

function flagged = flaggedSamples(mapData, roles)
    % Rows of the outlier map outside either limit, with the set they belong to.
    outside = mapData.Quadrant ~= "regular";
    flagged = table(mapData.SampleID(outside), roles(outside), mapData.T2(outside), ...
        mapData.Q(outside), mapData.Quadrant(outside), ...
        'VariableNames', {'SampleID', 'Set', 'T2', 'Q', 'Quadrant'});
end

function addSearch(report, keep, search, cal, units)
    if ~isstruct(search) || ~isscalar(search)
        error('patworks:report:Search', 'Search must be a plsPathSearch, gridSearch or screenPLS result.');
    end
    if isfield(search, 'Models') && isfield(search, 'BestModelID')
        addPlot(report, keep, "Screened pipelines: RMSECV against RMSECV/RMSEC", 70, ...
            @() patworks.plot.screening(search, Units=units, Visible="off"));
    else
        if isfield(search, 'Results') && istable(search.Results) && ...
                ismember('PreprocessingCandidate', search.Results.Properties.VariableNames)
            addPlot(report, keep, "Cross-validated error against the number of components", 80, ...
                @() patworks.plot.cvCurve(search, cal, Visible="off"));
        end
        addPlot(report, keep, "Cross-validation curve of every candidate", 80, ...
            @() patworks.plot.candidates(search, cal, Units=units, Visible="off"));
    end
    names = strings(0, 1);
    values = strings(0, 1);
    for field = ["BestNumComponents", "BestScore", "BestModelID", "Scoring", "ScoreTolerance"]
        if isfield(search, field)
            value = search.(field);
            if isa(value, 'function_handle')
                value = string(func2str(value));
            end
            if (isnumeric(value) || isstring(value) || ischar(value)) && ~isempty(value) && numel(string(value)) == 1
                names(end+1, 1) = field; %#ok<AGROW>
                values(end+1, 1) = string(value); %#ok<AGROW>
            end
        end
    end
    if ~isempty(names)
        report.addKeyValue(names, values, Caption="Search result");
    end
end

function addBootstrap(report, keep, result, cal)
    if ~isstruct(result) || ~isscalar(result)
        error('patworks:report:Bootstrap', 'Bootstrap must be a bootstrapPLS or bootstrapPCA result.');
    end
    [h, problem] = patworks.report.internal.tryPlot( ...
        @() patworks.plot.bootstrap(result, cal, Visible="off"));
    if isempty(h)   % e.g. variable selection: the bootstrap axis differs from CAL's
        [h, problem] = patworks.report.internal.tryPlot( ...
            @() patworks.plot.bootstrap(result, Visible="off"));
    end
    if isempty(h)
        report.addText("Not shown (bootstrap bands): " + problem, Style="note");
    else
        report.addFigure(h, Caption="Bootstrap confidence bands", Width=100, Close=~keep);
    end
    names = strings(0, 1);
    values = strings(0, 1);
    for field = ["Type", "NumComponents", "NumBootstraps", "NumValid", "Method", "Resample", ...
            "Confidence", "RandomState"]
        if isfield(result, field)
            value = result.(field);
            if isscalar(value) || (ischar(value) && isrow(value))
                names(end+1, 1) = field; %#ok<AGROW>
                values(end+1, 1) = string(value); %#ok<AGROW>
            end
        end
    end
    if isfield(result, 'OOBPrediction') && isstruct(result.OOBPrediction) && ...
            isfield(result.OOBPrediction, 'RMSE')
        names(end+1, 1) = "Out-of-bag RMSE";
        values(end+1, 1) = string(sprintf('%.4g', result.OOBPrediction.RMSE(1)));
    end
    if ~isempty(names)
        report.addKeyValue(names, values, Caption="Bootstrap settings");
    end
end

% ---------------------------------------------------------------------------
% Provenance

function addProvenance(report, model, estimator, cal, test, options, cvNote)
    p = provenanceStruct(model, estimator, cal, test, options, cvNote);
    names = ["PATworks version"; "MATLAB version"; "Report created (UTC)"; "Calibration data"; ...
        "Test data"; "Model class"; "Final estimator"; "Model refitted"; "Cross-validation"; ...
        "Random seeds"];
    seeds = "none recorded in the supplied results";
    if ~isempty(p.Seeds)
        seeds = strjoin(reshape(p.Seeds, 1, []), "; ");
    end
    values = [p.PATworksVersion; p.MATLABVersion; p.Created; p.CalibrationData; p.TestData; ...
        p.ModelClass; p.EstimatorClass; "no: predictions use the supplied fitted model"; ...
        p.CrossValidation; seeds];
    fields = string(fieldnames(cal.Provenance));
    for k = 1:numel(fields)
        value = cal.Provenance.(fields(k));
        if (isstring(value) || ischar(value)) && strlength(join(string(value), " ")) > 0
            names(end+1, 1) = "Data " + fields(k); %#ok<AGROW>
            values(end+1, 1) = join(string(value), " "); %#ok<AGROW>
        end
    end
    report.addKeyValue(names, values, Caption="Software, data and model");
    report.addTable(patworks.report.internal.modelSettings(model), ...
        Caption="Settings of every step (short public properties)", MaxRows=80);
end

function p = provenanceStruct(model, estimator, cal, test, options, cvNote)
    p = struct();
    p.PATworksVersion = patworks.report.internal.toolboxVersion();
    p.MATLABVersion = string(version);
    created = datetime('now', TimeZone="UTC");
    created.Format = "yyyy-MM-dd'T'HH:mm:ss'Z'";
    p.Created = string(created);
    p.CalibrationData = describeSet(cal);
    p.TestData = describeSet(test);
    p.ModelClass = string(class(model));
    p.EstimatorClass = string(class(estimator));
    p.ModelRefitted = false;
    if strlength(cvNote) > 0
        p.CrossValidation = cvNote;
    elseif ~isempty(options.CrossValidation)
        p.CrossValidation = "supplied result (out-of-fold predictions)";
    else
        p.CrossValidation = "none";
    end
    p.Seeds = patworks.report.internal.recordedSeeds(struct('CrossValidation', {options.CrossValidation}, ...
        'Search', {options.Search}, 'Bootstrap', {options.Bootstrap}));
    p.DataProvenance = cal.Provenance;
end
