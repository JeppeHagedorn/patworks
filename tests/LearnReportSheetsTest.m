classdef LearnReportSheetsTest < matlab.unittest.TestCase
    %LearnReportSheetsTest - Verify the lesson on documenting a calibration
    %   tabletsFromModelToReport builds a tablet API calibration with a
    %   small preprocessing search and documents it: summary table,
    %   pipeline diagram, search path, out-of-fold predictions, the
    %   calibration report and a custom one-page Report. The structure test
    %   reads the sheet text; the integration test runs it and checks what
    %   the lesson promises: the step table agrees with transformThrough,
    %   the drawn path is the search's choice, crossValidate reproduces the
    %   search's RMSECV, the reports are self-contained HTML under tempdir,
    %   their checks follow the stated rules, and only the sheet's own
    %   figures stay open.

    properties (Constant)
        Sheet = "tabletsFromModelToReport"
    end

    methods (TestClassSetup)
        function addSource(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function sheetIsAStructuredLiveScript(testCase)
            contents = fileread(sheetFile(testCase.Sheet));
            sections = regexp(contents, '(?m)^%\[text\] ## (?!Recap\s*$)', 'match');  % lesson sections; the Recap is outline

            testCase.verifyTrue(startsWith(contents, '%[text] # '));
            testCase.verifyGreaterThanOrEqual(numel(sections), 5);
            testCase.verifyLessThanOrEqual(numel(sections), 10);
            testCase.verifyNotEmpty(regexp(contents, '(?m)^%\[text\] ## Try this', 'once'));
            testCase.verifyTrue(contains(contents, 'patworks.datasets.load("tablets")'));
            for call = ["summary(model)", "patworks.plot.pipeline(", "patworks.plot.searchPath(", ...
                    "patworks.modelSelection.crossValidate(", "patworks.report.calibration(", ...
                    "patworks.report.Report(", ".toStruct()", "addSection(", "addText(", ...
                    "addFigure(", "addMetrics("]
                testCase.verifyTrue(contains(contents, call), "The sheet does not use " + call);
            end
            testCase.verifyTrue(contains(contents, "learnResult = struct('Name', """ + testCase.Sheet + """"));
            testCase.verifyFalse(contains(contents, ["onCleanup", "restoreSession", "learnFigures", "loadStudy("]));
            testCase.verifyEmpty(regexp(contents, '(?m)^\s*(clear\s+all|close\s+all|addpath\s*\(|cd\s*\()', 'once'));
            testCase.verifyEmpty(regexp(contents, '[A-Za-z]:[\\/]', 'once'));
            testCase.verifyEmpty(regexp(contents, '(?m)^function\s', 'once'));
            % Every file the sheet writes is named under tempdir.
            testCase.verifyTrue(contains(contents, 'folder = fullfile(tempdir, '));
            testCase.verifyNotEmpty(regexp(contents, ['%\[appendix\]\{"version":"1.0"\}\s*%---\s*' ...
                '%\[metadata:view\]\s*%   data: \{"layout":"inline"\}\s*%---\s*$'], 'once'));
        end
    end

    methods (Test, TestTags = {'Integration', 'Learn'})
        function sheetDocumentsTheCalibrationItBuilt(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            learnBefore = listing(fullfile(root, 'examples', 'learn'));
            hereBefore = listing(pwd);
            w = runSheet(testCase, testCase.Sheet);
            metrics = w.learnResult.Metrics;

            % Data and the search.
            testCase.verifyEqual(w.cal.NumSamples, 195);
            testCase.verifyEqual(w.test.NumSamples, 460);
            testCase.verifyEqual(height(w.search.Results), 3 * 8);
            testCase.verifyTrue(ismember(metrics.Recipe, [w.recipes.Name]));
            testCase.verifyEqual(metrics.NumComponents, w.search.BestNumComponents);

            % The summary table: one row per fitted step (the recipe is
            % nested), widths as transformThrough gives them.
            steps = w.steps;
            prefix = w.model.Steps{1};
            testCase.verifyClass(prefix, 'patworks.Pipeline');
            testCase.verifyEqual(height(steps), numel(prefix.Steps) + 1);
            testCase.verifyEqual(steps.WidthIn(1), w.cal.NumVariables);
            for k = 1:numel(prefix.Steps)
                testCase.verifyEqual(steps.WidthIn(k), size(prefix.transformThrough(w.cal, k - 1), 2));
                testCase.verifyEqual(steps.WidthOut(k), size(prefix.transformThrough(w.cal, k), 2));
            end
            testCase.verifyEqual(steps.WidthIn(end), steps.WidthOut(end - 1));
            testCase.verifyEqual(steps.WidthOut(end), w.search.BestNumComponents);
            testCase.verifyTrue(all(steps.Group(1:end-1) ~= ""));
            testCase.verifyEqual(steps.Group(end), "");

            % The pipeline diagram draws the same steps and the CV card.
            diagram = w.pipelinePlot;
            testCase.verifyEqual(diagram.Data.WidthOut(2:end), steps.WidthOut);
            testCase.verifyEqual(diagram.Info.NumGroups, 1);
            testCase.verifyEqual(diagram.Info.Metrics.RMSECV, w.cv.PooledScore, RelTol=1e-10);

            % crossValidate of an unfitted copy reproduces the search's RMSECV.
            testCase.verifySize(w.cv.OutOfFoldPredictions, [195 1]);
            testCase.verifyEqual(w.cv.PooledScore, w.search.BestScore, RelTol=1e-6);

            % The search path traces the search's own choice.
            trail = w.pathPlot.Info;
            testCase.verifyEqual(trail.ChosenRow, w.search.BestIndex);
            testCase.verifyEqual(trail.ChosenPath, [w.search.BestPreprocessingIndex, w.search.BestNumComponents]);
            testCase.verifyEqual(trail.ChosenScore, w.search.BestScore, AbsTol=1e-12);
            chosen = w.pathPlot.Data(w.pathPlot.Data.OnChosenPath, :);
            testCase.verifyEqual(chosen.Option, [metrics.Recipe; metrics.NumComponents + " LV"]);

            % The calibration report: a self-contained HTML file under tempdir.
            html = string(fileread(w.reportFiles.HTMLFile));
            testCase.verifyTrue(startsWith(w.reportFiles.HTMLFile, string(tempdir)));
            testCase.verifyEmpty(regexp(html, '(?:src|href)="(?!data:|#)[^"]*"', 'match'));
            testCase.verifyFalse(contains(html, "<link"));
            testCase.verifyEqual(count(html, "<img src=""data:image/png;base64,"), metrics.ReportFigures);
            testCase.verifyTrue(any([w.calReport.Sections.Title] == "Model selection"));
            testCase.verifyEqual(metrics.ReportSections, numel(w.calReport.Sections));

            % The card holds the errors of the model as it is (never refitted).
            testCase.verifyEqual(metrics.RMSEC, patworks.metrics.rmse(w.cal.Y, predict(w.model, w.cal)), RelTol=1e-10);
            testCase.verifyEqual(metrics.RMSECV, w.cv.PooledScore, RelTol=1e-10);
            testCase.verifyEqual(metrics.RMSEP, patworks.metrics.rmse(w.test.Y, predict(w.model, w.test)), RelTol=1e-10);

            % The checks follow the stated rules.
            checks = w.checks;
            slopeFlagged = any(contains(checks, "**Flag:**") & contains(checks, "slope"));
            biasFlagged = any(contains(checks, "**Flag:**") & contains(checks, "bias"));
            testCase.verifyEqual(slopeFlagged, abs(metrics.Slope - 1) > 2 * w.slopeSE);
            testCase.verifyEqual(biasFlagged, abs(metrics.Bias) > 2 * w.biasSE);
            outsideTest = nnz(w.mapPlot.Data.Quadrant ~= "regular");
            numTest = w.test.NumSamples;
            chance = 1;   % P(X >= k), X ~ Binomial(n, 1 - 0.95^2): the report's rule
            if outsideTest > 0
                chance = 1 - sum(arrayfun(@(j) exp(gammaln(numTest + 1) - gammaln(j + 1) - ...
                    gammaln(numTest - j + 1) + j*log(1 - 0.95^2) + (numTest - j)*log(0.95^2)), ...
                    0:outsideTest - 1));
            end
            testCase.verifyEqual(any(contains(checks, "**Flag:**") & contains(checks, "test samples are outside")), ...
                chance < 0.01);
            testCase.verifyEqual(metrics.NumFlags, nnz(contains(checks, "**Flag:**")));

            % The one-page summary.
            testCase.verifyTrue(startsWith(w.summaryFiles.HTMLFile, string(tempdir)));
            summaryHTML = string(fileread(w.summaryFiles.HTMLFile));
            testCase.verifyEqual(count(summaryHTML, "<img src=""data:image/png;base64,"), 1);
            testCase.verifyEqual([w.onePage.Sections.Title], ["Model" "Test tablets" "Decision"]);
            testCase.verifyFalse(isgraphics(w.testPlot.Figure), 'Close=true left the figure open.');

            % Nothing was written next to the sheet or in the current folder.
            testCase.verifyEqual(listing(fullfile(root, 'examples', 'learn')), learnBefore);
            testCase.verifyEqual(listing(pwd), hereBefore);

            verifyResult(testCase, w, testCase.Sheet, 3);
        end
    end
end

function verifyResult(testCase, w, name, figureCount)
    result = w.learnResult;
    testCase.verifyEqual(string(result.Name), name);
    testCase.verifyEqual(string(result.Status), "passed");
    testCase.verifyNumElements(result.Figures, figureCount);
    testCase.verifyTrue(all(isgraphics(result.Figures, 'figure')));
    names = fieldnames(result.Metrics);
    for index = 1:numel(names)
        value = result.Metrics.(names{index});
        numeric = (isnumeric(value) || islogical(value)) && isscalar(value) && isreal(value) && isfinite(value);
        text = isstring(value) && isscalar(value) && ~ismissing(value);
        testCase.verifyTrue(numeric || text, names{index} + " must be a finite scalar or scalar text.");
    end
    testCase.verifyNotEmpty(jsonencode(result.Metrics));
end

function w = runSheet(testCase, name)
    % Run the sheet and return its variables; the caller's path, random
    % stream and figures must be left alone, and only the sheet's own
    % figures may stay open.
    originalFigures = findall(groot, 'Type', 'figure');
    visibility = get(groot, 'DefaultFigureVisible');
    testCase.addTeardown(@() set(groot, 'DefaultFigureVisible', visibility));
    testCase.addTeardown(@() closeCreated(originalFigures));
    set(groot, 'DefaultFigureVisible', 'off');
    originalPath = path;
    originalStream = RandStream.getGlobalStream;
    originalState = originalStream.State;

    w = sheetWorkspace(sheetFile(name));

    testCase.verifyEqual(path, originalPath);
    testCase.verifySameHandle(RandStream.getGlobalStream, originalStream);
    testCase.verifyEqual(originalStream.State, originalState);
    created = setdiff(findall(groot, 'Type', 'figure'), originalFigures);
    testCase.verifyTrue(all(ismember(w.learnResult.Figures, created)));
    testCase.verifyNumElements(created, numel(w.learnResult.Figures), ...
        'The sheet left figures open that are not its own.');
end

function sheetVariables = sheetWorkspace(sheetSource)
    % Run a Learn sheet in this workspace and return every variable it leaves.
    run(sheetSource);
    sheetNames = setdiff(who, {'sheetSource'});
    sheetVariables = struct();
    for sheetIndex = 1:numel(sheetNames)
        sheetVariables.(sheetNames{sheetIndex}) = eval(sheetNames{sheetIndex});
    end
end

function source = sheetFile(name)
    root = fileparts(fileparts(mfilename('fullpath')));
    source = char(fullfile(root, 'examples', 'learn', name + ".m"));
end

function names = listing(folder)
    entries = dir(folder);
    names = sort(string({entries.name}));
end

function closeCreated(original)
    figures = findall(groot, 'Type', 'figure');
    for index = 1:numel(figures)
        if ~any(figures(index) == original)
            delete(figures(index));
        end
    end
end
