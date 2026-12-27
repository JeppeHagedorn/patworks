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
    %                        (PLS/PCA-type models); else the largest errors
    %       interpretation - regression vector, VIP, loadings, scores; for a
    %                        model without them, permutation importance
    %       uncertainty    - bootstrap bands (with Bootstrap)
    %       provenance     - versions, data, the constructor options of
    %                        every step and their values, seeds
    %
    %   Options:
    %       CrossValidation - crossValidate or nestedValidate result; its
    %                         OutOfFoldPredictions give RMSECV. A repeated
    %                         or partial design gives pooled RMSECV and
    %                         RPDCV and the fold statement, but no
    %                         cross-validation plots; slope and bias are
    %                         then checked on a test set only
    %       Splits, Template - instead of CrossValidation: run
    %                         crossValidate(Template, ...) on these splits
    %                         of CAL (Seed 2300) for out-of-fold predictions;
    %                         Template is an unfitted copy of the model
    %       Search          - plsPathSearch, gridSearch or screenPLS result
    %       Bootstrap       - bootstrapPLS (or bootstrapPCA) result
    %       Response        - response index or name (default 1)
    %       Units           - response units, when CAL has none (default: CAL's)
    %       GroupColumn     - Samples column that groups the samples, e.g.
    %                         batches (default "": Batch, BatchID or Group
    %                         when CAL has one, else repeated SampleIDs as
    %                         replicate scans, else no grouping)
    %       Title           - report title (default "Calibration report: <response>")
    %       Author          - author line (default none)
    %       Notes           - free text added to the summary (markdown-light)
    %       Sections        - subset of the section names above (default all)
    %       OutputFile      - save to this file (.html: one self-contained file)
    %       OutputFolder    - save to this new or empty folder, whatever its
    %                         name (index.html, report.json, figures/,
    %                         evidence/)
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
    %       when the responses of TEST or of CAL are unnamed and both have
    %       the same number); a test set without the reported response
    %       gets no RMSEP and the summary says why.
    %       The model must predict Response: a model with fewer response
    %       columns errors (patworks:plot:ResponseMismatch).
    %       The report renders from what CAL holds. Without response or
    %       axis names it says "Response 1" and "Variable index"; without
    %       units it shows none; without a test set, cross-validation,
    %       Search or Bootstrap it says what is missing and how to supply
    %       it. Guide: docs/REPORTS.md.
    %       A plot or table that does not apply to the model (e.g. VIP of
    %       MLR) is replaced by one line with the reason. Any other failing
    %       plot or table is replaced by a line naming the error identifier,
    %       listed in R.NotShown with Expected false, and the function
    %       warns (patworks:report:BlockFailed): the report is still written.
    %       The checks state how batches or replicate scans (GroupColumn)
    %       are spread over calibration, test and the cross-validation
    %       folds, or that the samples were treated as independent.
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
        options.GroupColumn (1,1) string = ""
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
    [test, testNote] = patworks.report.internal.alignResponses(test, cal, r);   % needs the names as given
    cal = patworks.report.internal.defaultLabels(cal);   % "Response 1", "Variable index", "row k"
    test = patworks.report.internal.defaultLabels(test);
    if ~ismissing(options.Units)
        cal = patworks.report.internal.withResponseUnits(cal, r, options.Units);
        test = patworks.report.internal.withResponseUnits(test, r, options.Units);
    end
    if strlength(options.OutputFile) > 0 && strlength(options.OutputFolder) > 0
        error('patworks:report:Output', 'Give OutputFile or OutputFolder, not both.');
    end
    [target, targetKind] = deal(options.OutputFile, "file");
    if strlength(options.OutputFolder) > 0
        [target, targetKind] = deal(options.OutputFolder, "folder");
    end
    if strlength(target) > 0   % refuse a wrong target before anything is computed
        patworks.report.internal.checkTarget(target, targetKind, options.Format, options.Overwrite);
    end
    if ~isempty(options.Splits) && isempty(options.Template)
        error('patworks:report:NeedTemplate', ['Splits needs Template= (an unfitted copy of the ' ...
            'model) so that cross-validation never refits the supplied model.']);
    end
    if ~isempty(options.Splits) && ~isempty(options.CrossValidation)
        error('patworks:report:CrossValidation', 'Give CrossValidation or Splits, not both.');
    end
    if ~isempty(options.Search) && (~isstruct(options.Search) || ~isscalar(options.Search))
        error('patworks:report:Search', 'Search must be a plsPathSearch, gridSearch or screenPLS result.');
    end
    if ~isempty(options.Bootstrap) && (~isstruct(options.Bootstrap) || ~isscalar(options.Bootstrap))
        error('patworks:report:Bootstrap', 'Bootstrap must be a bootstrapPLS or bootstrapPCA result.');
    end
    if ismissing(options.GroupColumn)
        options.GroupColumn = "";
    end
    if ismissing(options.Author)
        options.Author = "";
    end
    options.Notes = options.Notes(~ismissing(options.Notes));
    units = cal.ResponseUnits(r);
    responseName = cal.ResponseNames(r);
    responseText = cal.responseLabel(r);
    keep = options.KeepFigures;
    include = @(name) any(options.Sections == name);

    % --- Predictions and metrics (the model is used as it is) ------------
    calReference = cal.Y(:, r);
    calPrediction = patworks.plot.internal.bPredict(model, cal, r);
    [cvPrediction, cvNote, cvAll, pooledCV] = crossValidatedPredictions(options, cal, r);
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
    displayMetrics = metrics;
    if ~isempty(pooledCV)
        displayMetrics = [metrics(metrics.Set=="calibration",:); pooledCV; metrics(metrics.Set=="test",:)];
    end

    combined = patworks.report.internal.combineSets(cal, test);
    roles = string(combined.Samples.Role);
    [outliers, outlierProblem, outlierIdentifier, outlierExpected] = ...
        outlierStatistics(model, combined, cal);
    groups = patworks.report.internal.groupSummary(cal, test, options.GroupColumn, ...
        patworks.report.internal.recordedSplits(options.Splits, options.CrossValidation), ...
        hasCV || ~isempty(pooledCV));
    words = dataWords(cal);
    axisText = cal.axisLabel();   % what the axis columns of the data table hold
    if cal.AxisName == "Variable index"
        axisText = axisText + ", the 1-based column number";
    end

    % --- The report ----------------------------------------------------------
    titleText = options.Title;
    if ismissing(titleText)
        titleText = "Calibration report: " + responseName;
    end
    subtitleParts = [modelText, cal.Name];
    subtitleParts = subtitleParts(~ismissing(subtitleParts));
    report = patworks.report.Report(titleText, ...
        Subtitle=strjoin(subtitleParts(strlength(subtitleParts) > 0), "  ·  "), ...
        Author=options.Author, Resolution=options.Resolution);
    unitsText = unitSuffix(units);
    unitsBracket = "";   % " (units)" after the name of a quantity; nothing without units
    if strlength(units) > 0
        unitsBracket = " (" + units + ")";
    end
    % Sections that need a result the caller did not pass: with the default
    % section list the summary says so; when asked for by name, the section
    % itself does.
    allSections = numel(unique(options.Sections)) == 10;
    noSearch = include("selection") && isempty(options.Search);
    noBootstrap = include("uncertainty") && isempty(options.Bootstrap);

    if include("summary")
        report.addSection("Summary");
        report.addText("How to read: the errors are in the response units" + unitsText + ...
            "; " + errorGuide(hasTestReference, hasCV || ~isempty(pooledCV)) + ", and every flag below states the " + ...
            "rule that raised it.", Style="note");
        [card, labels] = summaryCard(displayMetrics, primary, cal, test, units);
        report.addMetrics(card, Caption="Model performance", Labels=labels);
        if ~hasCV && strlength(cvNote) > 0   % pooled, or supplied but not usable
            report.addText(cvNote, Style="note");
        end
        report.addKeyValue(["Model", "Response", "Calibration data", "Test data", ...
            "SEP, bias, slope, Syx and R² from"], ...
            [modelText, responseText, describeSet(cal), describeSet(test), primary.Set]);
        report.addText([checks(metrics, primary, outliers, outlierProblem, roles, calReference, ...
            testReference, units, testNote, ~isempty(pooledCV)); groups.Bullets]);
        if ~isempty(options.Notes)
            report.addText(["**Notes**"; ""; options.Notes(:)]);
        end
        if allSections && (noSearch || noBootstrap)
            report.addText(notIncluded(noSearch, noBootstrap), Style="note");
        end
    end

    if include("data")
        report.addSection("Data");
        if isempty(test)
            rangeHint = "; the table gives the response range and the axis range of the calibration set.";
        elseif hasTestReference
            rangeHint = ", and check in the table that the test range lies inside the calibration range.";
        else
            rangeHint = "; the table gives the response range of the calibration set and the " + ...
                "axis range of both sets.";
        end
        report.addText("How to read: each " + words.One + " is coloured by its reference value; look for " + ...
            words.Many + " that stand apart" + rangeHint, Style="note");
        addPlot(report, keep, words.Title + " coloured by " + responseText, 100, ...
            @() patworks.plot.spectra(combined, ColorBy=responseName, Visible="off"));
        patworks.report.internal.guarded(report, "Samples, response and axis range per set", ...
            @() report.addTable(dataTable(cal, test, r), Caption="Samples, response and axis range " + ...
            "per set (response: " + responseText + "; axis: " + axisText + ")"));
        if groups.Kind == "column"
            report.addTable(groups.Table, Caption="Samples per group (Samples." + groups.Column + ...
                ") and set", MaxRows=60);
        end
        if strlength(testNote) > 0
            report.addText("No test reference values for " + responseText + ": " + testNote + ...
                ".", Style="note");
        end
    end

    if include("pipeline")
        report.addSection("Pipeline");
        report.addText("How to read: the steps run in this order on every new " + words.One + "; each was " + ...
            "fitted on the calibration data only and is reused unchanged for prediction.", Style="note");
        if hasCV
            addPlot(report, keep, "How the model was built", 100, ...
                @() patworks.plot.pipeline(model, cal, Predictions=cvAll, Response=r, Visible="off"));
        else
            addPlot(report, keep, "How the model was built", 100, ...
                @() patworks.plot.pipeline(model, cal, Response=r, Visible="off"));
        end
        patworks.report.internal.guarded(report, "Steps of the fitted model", ...
            @() report.addTable(stepsTable(model), Caption="Steps of the fitted model", MaxRows=100));
    end

    if include("preprocessing")
        report.addSection("Preprocessing");
        report.addText("How to read: the raw " + words.Many + " and the " + words.Many + ...
            " after the preprocessing " + ...
            "steps; differences that remain after preprocessing are what the model sees.", Style="note");
        [~, ~, prepSteps] = patworks.internal.unnestModel(model);
        if ~isempty(prepSteps)
            numPrep = numel(prepSteps);
            stages = 0:numPrep;
            if numel(stages) > 3
                stages = unique([0, ceil(numPrep / 2), numPrep]);   % at most three figures
            end
            addPlot(report, keep, words.Title + " by preprocessing stage", 100, ...
                @() patworks.plot.preprocessing(model, cal, Steps=stages, ColorBy=responseName, ...
                Visible="off"));
        else
            report.addText("The model has no preprocessing steps.");
        end
    end

    if noSearch && ~allSections
        report.addSection("Model selection");
        report.addText("How to read: this section shows how the model was chosen. It needs the " + ...
            "result of the search: pass Search= (a plsPathSearch, gridSearch or screenPLS result).", ...
            Style="note");
    end
    if include("selection") && ~isempty(options.Search)
        report.addSection("Model selection");
        report.addText("How to read: lower cross-validated error is better, but prefer the " + ...
            "fewest components whose error is close to the lowest; the chosen model is marked.", ...
            Style="note");
        patworks.report.internal.guarded(report, "Search result", ...
            @() addSearch(report, keep, options.Search, cal, units));
    end

    if include("performance")
        report.addSection("Performance");
        if hasTestReference
            limitsHint = "The residual limits are the bias ± 2 SD and the Bland-Altman limits of " + ...
                "agreement the bias ± 1.96 SD of the same differences (prediction − reference); " + ...
                "check whether they are acceptable for the intended use.";
        else
            limitsHint = "The residual limits are the bias ± 2 SD of the differences " + ...
                "(prediction − reference); check whether they are acceptable for the intended use.";
        end
        report.addText("How to read: points should follow the 1:1 line with a slope near 1 and " + ...
            "a bias near 0; residuals should scatter randomly around zero. " + limitsHint, Style="note");
        report.addMetrics(displayMetrics, Caption="Prediction metrics per set (predictionMetrics; errors" + ...
            unitsText + "; SlopeSE = Syx / sqrt(sum((y - mean(y))²)); RPD = ReferenceSD / RMSE)");
        report.addText("RPD is the sample SD of each set's reference values divided by its RMSE (SD/RMSE). " + ...
            "RPDC uses fitted pairs, RPDCV uses out-of-fold pairs and RPDP uses held-out pairs. " + ...
            "Compare reference ranges and sample counts before comparing ratios.",Style="note");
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
            addPlot(report, keep, "Agreement with the reference method (test set; bias ± 1.96 SD)", 60, ...
                @() patworks.plot.blandAltman(model, test, Response=r, Visible="off"));
        elseif hasCV
            addPlot(report, keep, "Residuals of the cross-validated predictions (limits: bias ± 2 SD)", 80, ...
                @() patworks.plot.residuals(cvAll, cal, Limits=true, Response=r, Visible="off"));
        else
            addPlot(report, keep, "Residuals of the calibration set (limits: bias ± 2 SD)", 80, ...
                @() patworks.plot.residuals(model, cal, Limits=true, Response=r, Visible="off"));
        end
        if groups.HasTime
            if hasTestReference && any(string(test.Samples.Properties.VariableNames) == "Time")
                addPlot(report, keep, "Residuals of the test set against time", 80, ...
                    @() patworks.plot.residuals(model, test, Versus="time", Response=r, Visible="off"));
            elseif hasCV
                addPlot(report, keep, "Residuals of the cross-validated predictions against time", 80, ...
                    @() patworks.plot.residuals(cvAll, cal, Versus="time", Response=r, Visible="off"));
            else
                addPlot(report, keep, "Residuals of the calibration set against time", 80, ...
                    @() patworks.plot.residuals(model, cal, Versus="time", Response=r, Visible="off"));
            end
        end
        if groups.Kind == "column"
            patworks.report.internal.guarded(report, "Errors per group", ...
                @() report.addTable(groupErrors(groups, hasCV, calReference, calPrediction, ...
                cvPrediction, testReference, testPrediction), Caption="Errors per group (Samples." + groups.Column + ...
                "): RMSE and bias" + unitsBracket + "; bias = mean of prediction − reference", MaxRows=60));
        end
    end

    if include("diagnostics")
        report.addSection("Diagnostics");
        % Draw first: the reading hint describes only what the model supports.
        hasMap = ~isempty(outliers);
        cooksCaption = "Cook's distance of the calibration samples";
        [cooks, cooksProblem, cooksIdentifier, cooksExpected] = patworks.report.internal.tryPlot( ...
            @() patworks.plot.distances(model, cal, Statistic="cooks", Response=r, Visible="off"));
        hint = strings(1, 0);
        if ~hasMap
            hint(end+1) = "the table lists the samples with the largest prediction errors; look " + ...
                "for a shared cause (a batch, a date, an extreme reference value).";
        else
            hint(end+1) = "samples right of the T² limit are extreme within the model, " + ...
                "samples above the Q limit contain structure the model lacks; both limits (" + ...
                percentText(outliers.Confidence) + ") are set on the calibration data, so about " + ...
                percentText(1 - outliers.Confidence) + " of samples per limit fall outside by chance. " + ...
                "The map and the table use the T² limit in its form for new samples for every " + ...
                "sample; the Summary counts the calibration samples against the slightly lower " + ...
                "form that is exact for them.";
        end
        if ~isempty(cooks)
            hint(end+1) = "Cook's distance shows which calibration samples move the model most.";
        end
        hint(1) = "How to read: " + hint(1);
        report.addText(strjoin(hint, " "), Style="note");
        if hasMap
            h = addPlot(report, keep, "Outlier map: Hotelling T² against Q", 60, ...
                @() patworks.plot.outlierMap(model, combined, Calibration=cal, ColorBy="role", ...
                Visible="off"));
            if ~isempty(h)
                patworks.report.internal.guarded(report, "Samples outside the T² or Q limit", ...
                    @() report.addTable(flaggedSamples(h.Data, roles), Caption=flaggedCaption(h.Info)));
            end
        else
            patworks.report.internal.guarded(report, "Largest prediction errors", ...
                @() report.addTable(largestErrors(cal, test, hasCV, calReference, calPrediction, ...
                cvPrediction, testReference, testPrediction), Caption="Largest prediction errors" + ...
                unitsBracket + ": error = prediction − reference; at most 10 samples"));
        end
        missingItems = strings(1, 0);
        missingReasons = strings(1, 0);
        missingIdentifiers = strings(1, 0);
        missingExpected = false(1, 0);
        if ~hasMap
            missingItems(end+1) = "Outlier map: Hotelling T² against Q";
            missingReasons(end+1) = outlierProblem;
            missingIdentifiers(end+1) = outlierIdentifier;
            missingExpected(end+1) = outlierExpected;
        end
        if isempty(cooks)
            missingItems(end+1) = cooksCaption;
            missingReasons(end+1) = cooksProblem;
            missingIdentifiers(end+1) = cooksIdentifier;
            missingExpected(end+1) = cooksExpected;
        else
            patworks.report.internal.addFigures(report, keep, cooksCaption, 80, cooks);
        end
        report.addNotShown(missingItems, missingReasons, Identifier=missingIdentifiers, ...
            Expected=missingExpected);
    end

    if include("interpretation")
        report.addSection("Interpretation");
        % Draw first: the reading hint describes only what the model supports.
        scoresCaption = "Scores of the calibration samples";
        if ~isempty(test)
            scoresCaption = "Scores of calibration and test samples";
        end
        plan = struct( ...
            'Caption', {"Regression vector", "Variable importance (VIP)", ...
            "Loadings of the first components", scoresCaption}, ...
            'Width', {100, 100, 100, 60}, ...
            'Draw', {@() patworks.plot.coefficients(model, cal, Response=r, Visible="off"), ...
            @() patworks.plot.importance(model, cal, Visible="off"), ...
            @() patworks.plot.loadings(model, cal, Visible="off"), ...
            @() patworks.plot.scores(model, combined, ColorBy="role", Visible="off")}, ...
            'H', [], 'Problem', "", 'Identifier', "", 'Expected', true);
        for k = 1:numel(plan)
            [plan(k).H, plan(k).Problem, plan(k).Identifier, plan(k).Expected] = ...
                patworks.report.internal.tryPlot(plan(k).Draw);
        end
        drawn = ~cellfun(@isempty, {plan.H});
        permuted = [];
        permutedProblem = [];
        if ~drawn(1) && ~drawn(2)   % no regression vector and no VIP: ask the model itself
            try
                permuted = permutationEvidence(model, cal, test, r);
            catch permutedProblem
            end
        end
        report.addText(interpretationHint(drawn, ~isempty(permuted)), Style="note");
        for k = find(drawn)
            patworks.report.internal.addFigures(report, keep, plan(k).Caption, plan(k).Width, plan(k).H);
        end
        if ~isempty(permuted)
            caption = "Permutation importance on the " + permuted.Source + ": increase of RMSE" + ...
                unitsBracket + " when a region is shuffled between samples";
            addPlot(report, keep, caption, 100, @() patworks.explain.plotImportance(permuted.Result, ...
                Title="Permutation importance", Visible="off"));
            report.addTable(permuted.Table, Caption=caption + " (mean and SD of " + ...
                permuted.NumRepeats + " shuffles, Seed " + permuted.Seed + ", " + permuted.NumRows + " samples)");
        end
        if any(~drawn)
            report.addNotShown([plan(~drawn).Caption], [plan(~drawn).Problem], ...
                Identifier=[plan(~drawn).Identifier], Expected=[plan(~drawn).Expected]);
        end
        if ~isempty(permutedProblem)
            [reason, expected, identifier] = patworks.report.internal.failureReason(permutedProblem);
            report.addNotShown("Permutation importance", reason, Identifier=identifier, Expected=expected);
        end
    end

    if noBootstrap && ~allSections
        report.addSection("Uncertainty");
        report.addText("How to read: this section shows how stable the model is under resampling. " + ...
            "It needs a bootstrap: pass Bootstrap= (a bootstrapPLS result).", Style="note");
    end
    if include("uncertainty") && ~isempty(options.Bootstrap)
        report.addSection("Uncertainty");
        report.addText("How to read: the inner band is the pointwise interval, the wider band " + ...
            "holds for all variables at once; variables whose band excludes zero (or stays above " + ...
            "the VIP threshold) matter beyond resampling noise.", Style="note");
        patworks.report.internal.guarded(report, "Bootstrap result", ...
            @() addBootstrap(report, keep, options.Bootstrap, cal));
    end

    if include("provenance")
        report.addSection("Provenance");
        report.addText("How to read: what produced this report, so that it can be reproduced.", ...
            Style="note");
        patworks.report.internal.guarded(report, "Software, data and model", ...
            @() addProvenance(report, model, estimator, cal, test, options, cvNote));
        patworks.report.internal.guarded(report, "Settings of every step", ...
            @() patworks.report.internal.addSettings(report, model));
    end
    report.Provenance = provenanceStruct(model, estimator, cal, test, options, cvNote);

    files = struct();
    if strlength(target) > 0
        files = report.save(target, TargetKind=targetKind, Format=options.Format, ...
            Overwrite=options.Overwrite, Resolution=options.Resolution);
    end
    patworks.report.internal.warnIfFailed(report);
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
        error('patworks:report:NoResponse', ['CAL has no reference values (Y). Build it with ' ...
            'patworks.SpectralData(X, Y=y); names, units and an axis are optional.']);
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

function [prediction, note, outOfFold, pooled] = crossValidatedPredictions(options, cal, r)
    % Out-of-fold predictions of a supplied result, or of crossValidate run
    % on a fresh Template (never on the supplied fitted model). PREDICTION is
    % the column of response R; OUTOFFOLD all columns, for the plots.
    prediction = [];
    outOfFold = [];
    pooled = table();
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
        [pooled, pooledNote] = patworks.report.internal.pooledMetricsRow(cv, cal, r);
        if isempty(pooled)
            pooledNote = "Cross-validation supplied neither one prediction per row nor complete " + ...
                "pooled pairs. RMSECV and RPDCV are not reported.";
        end
        note = strip(note + " " + pooledNote);   % after the note on the report's own run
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
        card.(metrics.RPDLabel(k)) = metrics.RPD(k);
        labels(end+1) = metrics.RPDLabel(k) + " (SD/RMSE)"; %#ok<AGROW>
    end
    card.SEP = primary.SEP;
    card.Bias = primary.Bias;
    card.Slope = primary.Slope;
    card.Syx = primary.Syx;
    card.R2 = primary.R2;
    labels = [labels, "SEP" + suffix, "Bias" + suffix, "Slope", "Syx" + suffix, "R²"];
end

function bullets = checks(metrics, primary, outliers, outlierProblem, roles, calReference, ...
        testReference, units, testNote, pooledOnly)
    % One bullet per check; "Flag:" marks the ones that fail. The rules are
    % written into the sentence so that no threshold is hidden. POOLEDONLY:
    % the cross-validation holds pooled predictions, which METRICS leaves out.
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
                countOf(row.N, "sample with a reference value", "samples with reference values") + ...
                " (at least " + minimum + " are needed).";
        end
    end
    if isempty(checked) && any(sets == "cross-validation")
        row = metrics(sets == "cross-validation", :);
        if row.N >= minimum
            checked = row;
        end
    end
    if isempty(checked)
        if ~any(sets == "test") && pooledOnly
            bullets(end+1) = "- Slope and bias are not checked: the cross-validation result holds " + ...
                "repeated or partial predictions, not one out-of-fold prediction per calibration " + ...
                "sample, and repeated predictions of one sample are not independent. They need a " + ...
                "test set or a cross-validation that tests every sample once.";
        elseif ~any(sets == "test") && ~any(sets == "cross-validation")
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
        if ~isfinite(checked.Slope) || ~isfinite(se)
            bullets(end+1) = "- Slope is not checked on the " + setName + " predictions: it needs " + ...
                "reference values that differ, and the " + checked.N + " values are all equal.";
        elseif abs(checked.Slope - 1) > 2 * se + 1e-12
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

    statistics = [primary.SEP, primary.Slope, primary.Syx, primary.R2];
    if any(~isfinite(statistics))
        labels = ["SEP", "slope", "Syx", "R²"];
        shownAs = "are shown as –.";
        if nnz(~isfinite(statistics)) == 1
            shownAs = "is shown as –.";
        end
        bullets(end+1) = "- " + strjoin(labels(~isfinite(statistics)), ", ") + " of the " + primary.Set + ...
            " set cannot be computed from its " + countOf(primary.N, "reference value", ...
            "reference values") + " (too few, or all equal) and " + shownAs;
    end

    if isempty(outliers)
        bullets(end+1) = "- T² and Q are not available for this model: " + outlierProblem;
    else
        isCal = roles == "calibration";
        calOutside = outliers.T2 > outliers.T2CalibrationLimit | outliers.Q > outliers.QLimit;
        limitText = @(v) string(sprintf('%.4g', v));   % as in the caption under Diagnostics
        bullets(end+1) = "- " + nnz(calOutside & isCal) + " of " + nnz(isCal) + " calibration " + ...
            "samples " + isAre(nnz(calOutside & isCal)) + " outside the " + ...
            percentText(outliers.Confidence) + " T² limit for calibration samples (" + ...
            limitText(outliers.T2CalibrationLimit) + ") or the Q limit (" + limitText(outliers.QLimit) + ...
            "); about " + percentText(1 - outliers.Confidence) + " per limit are expected by chance. " + ...
            "The map under Diagnostics draws the T² limit for new samples (" + ...
            limitText(outliers.T2Limit) + ").";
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
        if count == 1
            bullets(end+1) = "- **Flag:** 1 test sample has a reference value outside " + ...
                "the calibration range (" + rangeText + "): its prediction is an extrapolation.";
        elseif count > 1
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
    if n == 1
        % One sample: say where it is, not "0 of 1 test samples".
        limits = percentText(confidence) + " T² and Q limits set on the calibration data";
        if k == 0
            sentence = "The one test sample is inside the " + limits + ".";
        else
            sentence = "The one test sample is outside one of the " + limits + ...
                "; a single sample does so by chance with probability " + ...
                string(sprintf('%.2g', p)) + ". It is listed under Diagnostics.";
        end
        return
    end
    sentence = k + " of " + n + " test samples " + isAre(k) + " outside the " + ...
        percentText(confidence) + " T² or Q limits set on the calibration data; about " + ...
        string(sprintf('%.3g', 100 * p)) + " % (" + string(sprintf('%.2g', n * p)) + ...
        " samples) are expected by chance";
    if k == 0
        % Nothing is outside: no probability to weigh and nothing to list.
        sentence = sentence + ".";
    elseif k == 1
        sentence = sentence + ", and 1 or more has probability " + tailText(tail, flagged) + ...
            " (binomial; flag below 0.01). The sample is listed under Diagnostics.";
    else
        sentence = sentence + ", and " + k + " or more has probability " + ...
            tailText(tail, flagged) + " (binomial; flag below 0.01). The samples are " + ...
            "listed under Diagnostics.";
    end
end

function shown = tailText(tail, flagged)
    % A flagged probability must not print as the value it is compared with.
    shown = string(sprintf('%.2g', tail));
    if flagged && str2double(shown) >= 0.01
        shown = "just under 0.01";
    end
end

function phrase = countOf(n, one, many)
    % "1 sample" or "3 samples": the count with the noun that fits it.
    if n == 1
        phrase = n + " " + one;
    else
        phrase = n + " " + many;
    end
end

function verb = isAre(n)
    verb = "are";
    if n == 1
        verb = "is";
    end
end

function shown = percentText(fraction)
    % 0.95 as "95 %".
    shown = string(sprintf('%.4g', 100 * fraction)) + " %";
end

function guide = errorGuide(hasTestReference, hasCV)
    % Which error estimates the error on future samples, naming only the
    % sets this report has.
    if hasTestReference
        guide = "RMSEP on the test set estimates the error on future samples, RMSEC is optimistic";
    elseif hasCV
        guide = "RMSECV estimates the error on future samples of the kind in the calibration " + ...
            "set (it is not an independent test), RMSEC is optimistic";
    else
        guide = "RMSEC is optimistic because it is computed on the samples the model was " + ...
            "fitted to, and this report has no test reference values and no cross-validation " + ...
            "to estimate the error on future samples";
    end
end

function caption = flaggedCaption(info)
    % One sentence: the two T² limits, their values and the samples each is
    % applied to (the same numbers as the check in the Summary).
    level = percentText(info.Confidence);
    caption = "Samples outside the T² limit of the map (" + string(sprintf('%.4g', info.T2Limit)) + ...
        ": the " + level + " limit for new samples, applied here to every sample) or the Q limit (" + ...
        string(sprintf('%.4g', info.QLimit)) + "); the Summary counts the calibration samples " + ...
        "against the " + level + " T² limit for calibration samples (" + ...
        string(sprintf('%.4g', info.T2CalibrationLimit)) + ")";
end

function [stats, problem, identifier, expected] = outlierStatistics(model, combined, cal)
    % T² and Q of every sample with 95 % limits set on CAL, exactly as
    % patworks.plot.outlierMap computes them; empty when not available, with
    % the reason (EXPECTED false when the reason is not "does not apply").
    stats = [];
    problem = "";
    identifier = "";
    expected = true;
    try
        stats = patworks.plot.internal.bOutlierStats(model, combined, cal);
    catch failure
        stats = [];
        [problem, expected, identifier] = patworks.report.internal.failureReason(failure);
    end
end

function note = notIncluded(noSearch, noBootstrap)
    % One line naming the sections left out and the option that adds each.
    parts = strings(1, 0);
    if noSearch
        parts(end+1) = "Model selection (pass Search=, a plsPathSearch, gridSearch or screenPLS result)";
    end
    if noBootstrap
        parts(end+1) = "Uncertainty (pass Bootstrap=, a bootstrapPLS result)";
    end
    note = "Not included: " + strjoin(parts, " and ") + ".";
end

function words = dataWords(cal)
    % "spectrum"/"spectra", or plain words for a few unnamed variables
    % (process or laboratory variables), where "spectrum" would mislead.
    words = struct('One', "spectrum", 'Many', "spectra", 'Title', "Spectra");
    if cal.NumVariables <= 20 && cal.AxisName == "Variable index"
        words = struct('One', "sample", 'Many', "variable profiles", 'Title', "Variable profiles");
    end
end

function description = describeSet(d)
    if isempty(d)
        description = "none";
        return
    end
    description = "n = " + d.NumSamples;
    if ~ismissing(d.Name) && strlength(d.Name) > 0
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
    h = patworks.report.internal.addPlot(report, keep, caption, widthPercent, draw);
end

function steps = stepsTable(model)
    pipe = model;
    if ~isa(pipe, 'patworks.Pipeline')
        pipe = patworks.Pipeline.fromFittedSteps({model});
    end
    steps = summary(pipe);
end

function hint = interpretationHint(drawn, hasPermutation)
    % The reading hint for the plots that exist: DRAWN flags the regression
    % vector, VIP, loadings and scores.
    parts = strings(1, 0);
    if drawn(1) && drawn(2)
        parts(end+1) = "the regression vector and VIP show which variables drive the " + ...
            "prediction (VIP above 1: more than average)";
    elseif drawn(1)
        parts(end+1) = "the regression vector shows which variables drive the prediction";
    elseif drawn(2)
        parts(end+1) = "VIP shows which variables drive the prediction (above 1: more than average)";
    end
    if drawn(3)
        parts(end+1) = "loadings show what each component describes";
    end
    if drawn(4)
        parts(end+1) = "scores show how the samples group";
    end
    hint = "";
    if ~isempty(parts)
        hint = "How to read: " + strjoin(parts, "; ") + ". All are in the preprocessed space.";
    end
    if hasPermutation
        sentence = "permutation importance shows how much the prediction error grows when a " + ...
            "region of variables is shuffled between samples: the larger, the more the model " + ...
            "relies on that region (correlated regions share their importance).";
        if strlength(hint) == 0
            hint = "How to read: " + sentence;
        else
            hint = hint + " The model has no regression vector, so " + sentence;
        end
    end
    if strlength(hint) == 0
        hint = "How to read: this model has no regression vector, loadings or scores to plot; " + ...
            "the reasons are listed below.";
    end
end

function evidence = permutationEvidence(model, cal, test, r)
    % Permutation importance of at most 12 contiguous regions, for a model
    % without a regression vector or VIP: on the test set when it has at
    % least 5 reference values, else on the calibration set (optimistic).
    d = cal;
    source = "calibration set (optimistic: the model was fitted to it)";
    if ~isempty(test) && nnz(isfinite(test.Y(:, r))) >= 5
        d = test;
        source = "test set";
    end
    usable = find(isfinite(d.Y(:, r)) & all(isfinite(d.X), 2));
    limit = 200;   % rows: keeps the number of predictions small
    if numel(usable) > limit
        usable = usable(round(linspace(1, numel(usable), limit)));
    end
    if numel(usable) < 5
        error('patworks:report:TooFewSamples', ...
            'Permutation importance needs at least 5 samples with finite spectra and reference values.');
    end
    subset = d.rows(usable);
    p = subset.NumVariables;
    numRegions = min(p, 12);
    edges = round(linspace(1, p + 1, numRegions + 1));
    regions = cell(1, numRegions);
    regionNames = strings(1, numRegions);
    axisValues = subset.Axis;
    for k = 1:numRegions
        regions{k} = edges(k):edges(k + 1) - 1;
        first = axisValues(edges(k));
        last = axisValues(edges(k + 1) - 1);
        if first == last
            regionNames(k) = string(sprintf('%.5g', first));
        else
            regionNames(k) = string(sprintf('%.5g–%.5g', first, last));
        end
    end
    regionNames = matlab.lang.makeUniqueStrings(regionNames);
    numRepeats = 5;
    seed = 2300;
    result = patworks.explain.permutationImportance(model, subset.X, subset.Y(:, r), ...
        VariableGroups=regions, VariableGroupNames=regionNames, NumRepeats=numRepeats, Seed=seed, ...
        Response=r, Metadata=subset.metadata());
    evidence = struct('Result', result, 'Source', source, 'NumRepeats', numRepeats, 'Seed', seed, ...
        'NumRows', numel(usable));
    evidence.Table = table(reshape(regionNames, [], 1), reshape(result.MeanImportance, [], 1), ...
        reshape(result.StandardDeviation, [], 1), ...
        'VariableNames', {'Region', 'MeanIncreaseOfRMSE', 'SD'});
end

function errors = largestErrors(cal, test, hasCV, calReference, calPrediction, cvPrediction, ...
        testReference, testPrediction)
    % The (at most) 10 samples with the largest absolute error of the most
    % honest predictions available: test, else cross-validation, else calibration.
    if any(isfinite(testReference))
        setName = "test";
        identifiers = string(test.SampleID);
        reference = testReference;
        prediction = testPrediction;
    elseif hasCV
        setName = "cross-validation";
        identifiers = string(cal.SampleID);
        reference = calReference;
        prediction = cvPrediction;
    else
        setName = "calibration";
        identifiers = string(cal.SampleID);
        reference = calReference;
        prediction = calPrediction;
    end
    reference = double(reference(:));
    prediction = double(prediction(:));
    difference = patworks.report.internal.zeroToRounding(prediction - reference, ...
        max(abs(reference), [], 'omitnan'));
    usable = find(isfinite(difference));
    [~, order] = sort(abs(difference(usable)), 'descend');
    chosen = usable(order(1:min(10, numel(order))));
    errors = table(reshape(identifiers(chosen), [], 1), repmat(setName, numel(chosen), 1), ...
        reference(chosen), prediction(chosen), difference(chosen), ...
        'VariableNames', {'SampleID', 'Set', 'Reference', 'Predicted', 'Error'});
end

function errors = groupErrors(groups, hasCV, calReference, calPrediction, cvPrediction, ...
        testReference, testPrediction)
    % N, RMSE and bias per group and set: calibration (optimistic), the
    % cross-validated predictions, and the test set when its groups are
    % known and it has reference values.
    errors = errorsOfSet("calibration", groups.CalGroups, calReference, calPrediction);
    if hasCV
        errors = [errors; errorsOfSet("cross-validation", groups.CalGroups, calReference, cvPrediction)];
    end
    if ~isempty(groups.TestGroups) && any(isfinite(testReference))
        errors = [errors; errorsOfSet("test", groups.TestGroups, testReference, testPrediction)];
    end
end

function errors = errorsOfSet(setName, labels, reference, prediction)
    difference = double(prediction(:)) - double(reference(:));
    usable = isfinite(difference);
    labels = labels(usable);
    difference = difference(usable);
    responseScale = max(abs(double(reference(:))), [], 'omitnan');
    names = unique(labels, 'stable');
    numGroups = numel(names);
    [number, rmse, bias] = deal(zeros(numGroups, 1));
    for k = 1:numGroups
        member = difference(labels == names(k));
        number(k) = numel(member);
        rmse(k) = sqrt(mean(member .^ 2));
        bias(k) = mean(member);
    end
    rmse = patworks.report.internal.zeroToRounding(rmse, responseScale);
    bias = patworks.report.internal.zeroToRounding(bias, responseScale);
    errors = table(names, repmat(string(setName), numGroups, 1), number, rmse, bias, ...
        'VariableNames', {'Group', 'Set', 'N', 'RMSE', 'Bias'});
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
        reference = NaN;
        if d.NumResponses >= r
            reference = d.Y(:, r);
        end
        responseMin(k) = min(reference, [], 'omitnan');
        responseMax(k) = max(reference, [], 'omitnan');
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
    values(ismissing(values)) = "–";
    if ~isempty(names)
        report.addKeyValue(names, values, Caption="Search result");
    end
end

function addBootstrap(report, keep, result, cal)
    [h, problem, identifier, expected] = patworks.report.internal.tryPlot( ...
        @() patworks.plot.bootstrap(result, cal, Visible="off"));
    if isempty(h)   % e.g. variable selection: the bootstrap axis differs from CAL's
        [h, problem, identifier, expected] = patworks.report.internal.tryPlot( ...
            @() patworks.plot.bootstrap(result, Visible="off"));
    end
    if isempty(h)
        report.addNotShown("bootstrap bands", problem, Identifier=identifier, Expected=expected);
    else
        patworks.report.internal.addFigures(report, keep, "Bootstrap confidence bands", 100, h);
    end
    names = strings(0, 1);
    values = strings(0, 1);
    for field = ["Type", "NumComponents", "NumBootstraps", "NumValid", "Method", "Resample", ...
            "Confidence", "Seed"]
        if isfield(result, field)
            value = result.(field);
            if (isscalar(value) && (isnumeric(value) || islogical(value) || isstring(value))) || ...
                    (ischar(value) && isrow(value))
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
    values(ismissing(values)) = "–";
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
    recorded = false;
    for k = 1:numel(fields)
        value = cal.Provenance.(fields(k));
        if isstring(value) || ischar(value)
            entry = strjoin(reshape(string(value), 1, []), " ");
            if ~ismissing(entry) && strlength(entry) > 0
                names(end+1, 1) = "Data " + fields(k); %#ok<AGROW>
                values(end+1, 1) = entry; %#ok<AGROW>
                recorded = true;
            end
        end
    end
    if ~recorded
        names(end+1, 1) = "Data provenance";
        values(end+1, 1) = "not recorded";
    end
    report.addKeyValue(names, values, Caption="Software, data and model");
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
