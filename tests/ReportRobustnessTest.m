classdef ReportRobustnessTest < matlab.unittest.TestCase
    %ReportRobustnessTest - patworks.report over many models, data sets and levels of metadata
    %   Every case builds a small synthetic data set from a local
    %   RandStream, fits a model and writes the report. The checks: the
    %   report is written without an error; nothing it shows is an artefact
    %   (NaN, <missing>, <undefined>, empty parentheses, an invented unit);
    %   every section has content; every item left out is recorded with a
    %   documented reason (Report.NotShown.Expected); the headline numbers
    %   equal an independent computation and agree between the Report
    %   object, toStruct and the HTML; and the report leaves no figure, no
    %   change of the global random stream or the warning state, and no
    %   file outside its target.
    %
    %   With the environment variable PATWORKS_CI_PROFILE set (the CI
    %   workflow sets it), the reports of the cases listed in exportedCases
    %   (at most 14) are also copied to
    %   artifacts/ci/<profile>/reports/<case>.html for visual review;
    %   otherwise everything stays in a temporary folder.
    %
    %   The exported cases have every section and, when they are exported,
    %   capture their figures at the default resolution, as a user gets
    %   them. Every other report is captured at 50 dpi, and the cases that
    %   are not exported ask only for the sections their checks are about,
    %   to keep the run short.

    properties (TestParameter)
        RegressionCase = {'barePLS', 'plsFull', 'pcr', 'mlrThreeVariables', 'svr', 'randomForest', ...
            'knn', 'gaussianProcess', 'kernelPLS', 'locallyWeightedPLS', 'biasCorrected', ...
            'testOfOne', 'testOfTwo', 'testWithoutReference', 'constantTestReference', ...
            'twoResponses', 'unnamedCalibrationResponse', 'moreVariablesThanSamples', ...
            'ramanDescendingAxis', 'nirProcess', 'nirProcessSplitReplicates', 'batchesHeldOut', ...
            'textHazards', 'selectorPipeline', 'scalerOnly'}
        ClassificationCase = {'plsdaTwoClass', 'plsdaThreeClassImbalanced', 'simcaTwoClass', ...
            'simcaThreeClass', 'simcaOverlappingClasses', 'svmda', 'knnNumericLabels', 'randomForestClasses', ...
            'discriminantFourVariables', 'testWithoutClasses', 'unseenTestClass', ...
            'classAbsentFromTest', 'barePLSDA', 'pipelinePLSDA', 'plsdaBatches'}
    end

    methods (TestClassSetup)
        function setup(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Test)
        % ------------------------------------------------------------ matrix
        function calibrationReportDegradesGracefully(testCase, RegressionCase)
            c = regressionCase(RegressionCase);
            folder = temporaryFolder(testCase);
            target = fullfile(folder, string(RegressionCase) + ".html");
            extra = [c.Options, {'Sections', c.Sections, 'OutputFile', target}, captureOptions(c)];
            state = globalState();
            [r, files] = patworks.report.calibration(c.Model, c.Cal, c.Test, extra{:});
            verifyStateUnchanged(testCase, state);
            verifyOnlyFile(testCase, folder, string(RegressionCase) + ".html");
            html = readText(files.HTMLFile);
            verifyClean(testCase, r, html);
            verifyExpectations(testCase, r, html, c);

            % Headline numbers: an independent computation, the Report
            % object, toStruct and the HTML agree.
            cardBlock = findBlock(r, "Summary", "metrics");
            card = cardBlock.Values;
            overview = r.toStruct();
            summarySection = overview.Sections{1};
            cardCopy = summarySection.Metrics{1}.Values;
            perSet = table();   % the metrics per set, when Performance is included
            if any(c.Sections == "performance")
                metricsBlock = findBlock(r, "Performance", "metrics");
                perSet = metricsBlock.Table;
            end
            [rmse, bias, r2] = errorsOf(c, c.Cal);
            testCase.verifyEqual(card.RMSEC, rmse, RelTol=1e-9);
            testCase.verifyEqual(cardCopy.RMSEC, card.RMSEC);
            testCase.verifyTrue(contains(html, tile(card.RMSEC)), 'RMSEC is not in the HTML card.');
            % A bias is a number or exactly 0, never rounding error (3.3e-16).
            noise = 1e-12 * max(abs(c.Cal.Y(:, c.Response)));
            testCase.verifyTrue(card.Bias == 0 || abs(card.Bias) >= noise, ...
                sprintf('The card shows a bias of %g.', card.Bias));
            if ~isempty(perSet)
                row = perSet(perSet.Set == "calibration", :);
                testCase.verifyEqual(row.RMSE, rmse, RelTol=1e-9);
                testCase.verifyEqual(row.Bias, bias, AbsTol=1e-9);
                testCase.verifyEqual(row.R2, r2, AbsTol=1e-9);
                testCase.verifyTrue(all(perSet.Bias == 0 | abs(perSet.Bias) >= noise), ...
                    'The metrics table shows a bias that is rounding error.');
            end
            if string(RegressionCase) == "barePLS"
                % A centred model: the calibration bias is zero by construction.
                testCase.verifyEqual(card.Bias, 0);
                testCase.verifyEqual(perSet.Bias(perSet.Set == "calibration"), 0);
                testCase.verifyLessThan(abs(bias), noise);
            end
            if string(RegressionCase) == "plsFull"
                verifyLimitsAgree(testCase, r, c);
            end
            verifySettings(testCase, r, c, "NumComponents");
            hasTestReference = ~isempty(c.Test) && c.Test.NumResponses >= c.Response && ...
                any(isfinite(c.Test.Y(:, c.Response)));
            testCase.verifyEqual(isfield(card, 'RMSEP'), hasTestReference);
            if hasTestReference
                [rmse, bias] = errorsOf(c, c.Test);
                testCase.verifyEqual(card.RMSEP, rmse, RelTol=1e-9);
                testCase.verifyEqual(card.Bias, bias, AbsTol=1e-9);
                testCase.verifyEqual(cardCopy.RMSEP, card.RMSEP);
                testCase.verifyTrue(contains(html, tile(card.RMSEP)), 'RMSEP is not in the HTML card.');
            end
            if ~isempty(perSet)
                testCase.verifyEqual(any(perSet.Set == "test"), hasTestReference);
            end
            if ~isempty(perSet) && hasTestReference
                row = perSet(perSet.Set == "test", :);
                testCase.verifyEqual(row.RMSE, rmse, RelTol=1e-9);
                testCase.verifyEqual(row.Bias, bias, AbsTol=1e-9);
            end

            if string(RegressionCase) == "textHazards"
                % User text is escaped, never interpreted; non-ASCII survives.
                testCase.verifyFalse(contains(html, "<b>bold</b>"));
                testCase.verifyFalse(contains(html, "<QC>"));
                testCase.verifyTrue(contains(html, "API &lt;b&gt;bold&lt;/b&gt; &amp; more"));
                testCase.verifyTrue(contains(html, "Åse &amp; Søn &lt;QC&gt;"));
                testCase.verifyTrue(contains(html, "µg/°C"));
                testCase.verifyTrue(contains(html, "Bølgetal æøå"));
                testCase.verifyTrue(contains(html, "cm⁻¹"));
            end
            exportForReview(c.Export, files.HTMLFile, "calibration-" + string(RegressionCase));
        end

        function classificationReportDegradesGracefully(testCase, ClassificationCase)
            c = classificationCase(ClassificationCase);
            folder = temporaryFolder(testCase);
            target = fullfile(folder, string(ClassificationCase) + ".html");
            extra = [c.Options, {'Sections', c.Sections, 'OutputFile', target}, captureOptions(c)];
            state = globalState();
            [r, files] = patworks.report.classification(c.Model, c.Cal, c.Test, extra{:});
            verifyStateUnchanged(testCase, state);
            verifyOnlyFile(testCase, folder, string(ClassificationCase) + ".html");
            html = readText(files.HTMLFile);
            verifyClean(testCase, r, html);
            verifyExpectations(testCase, r, html, c);

            % Accuracy: an independent computation, the Report object,
            % toStruct and the HTML agree.
            cardBlock = findBlock(r, "Summary", "metrics");
            card = cardBlock.Values;
            overview = r.toStruct();
            summarySection = overview.Sections{1};
            cardCopy = summarySection.Metrics{1}.Values;
            accuracy = accuracyOf(c, c.Cal);
            testCase.verifyEqual(card.Accuracy_calibration, accuracy, AbsTol=1e-12);
            testCase.verifyEqual(cardCopy.Accuracy_calibration, card.Accuracy_calibration);
            testCase.verifyTrue(contains(html, tile(card.Accuracy_calibration)));
            if isfinite(c.MinAccuracy)
                testCase.verifyGreaterThanOrEqual(card.Accuracy_calibration, c.MinAccuracy, ...
                    'This case is meant to show well separated classes.');
            end
            verifySettings(testCase, r, c, "NumComponents");
            accuracy = NaN;
            if ~isempty(c.Test)
                accuracy = accuracyOf(c, c.Test);
            end
            testCase.verifyEqual(isfield(card, 'Accuracy_test'), isfinite(accuracy), ...
                'A test set is scored exactly when it has true classes.');
            if isfinite(accuracy)
                testCase.verifyEqual(card.Accuracy_test, accuracy, AbsTol=1e-12);
                testCase.verifyTrue(contains(html, tile(card.Accuracy_test)));
            end
            exportForReview(c.Export, files.HTMLFile, "classification-" + string(ClassificationCase));
        end

        % ----------------------------------------------------- the builder
        function missingValuesAreShownAsADash(testCase)
            r = patworks.report.Report("Gaps");
            r.addSection("Numbers and text");
            r.addMetrics(struct('RMSE', NaN, 'N', 3), Caption="Card");
            r.addTable(table([1; NaN], ["a"; missing], categorical(["x"; missing]), ...
                [datetime(2026, 1, 1); NaT], 'VariableNames', {'A', 'B', 'C', 'D'}), Caption="Table");
            r.addKeyValue(["first", "second"], [string(missing), "value"]);
            r.addText(["A sentence."; string(missing)]);
            files = r.save(fullfile(temporaryFolder(testCase), "gaps.html"), Format=["html", "md"]);
            html = readText(files.HTMLFile);
            verifyClean(testCase, r, html);
            testCase.verifyEqual(count(html, "– = not available"), 2, 'One line per card or table with a gap.');
            markdown = readText(files.MarkdownFile);
            testCase.verifyTrue(isempty(regexp(char(markdown), '\<NaN\>|\<NaT\>|missing>|undefined>', 'once')));
            testCase.verifyTrue(contains(markdown, "not available"));
        end

        function aFailingBlockIsReportedAndDoesNotStopTheReport(testCase)
            r = patworks.report.Report("Guard");
            r.addSection("One");
            ok = patworks.report.internal.guarded(r, "A table", @() raise('patworks:test:Boom', 'broken on purpose'));
            testCase.verifyFalse(ok);
            h = patworks.report.internal.addPlot(r, false, "A plot", 100, ...
                @() raise('MATLAB:badsubscript', 'Index exceeds the number of array elements.'));
            testCase.verifyEmpty(h);
            h = patworks.report.internal.addPlot(r, false, "Scores", 100, ...
                @() raise('patworks:plot:NoScores', 'The model has no scores.'));
            testCase.verifyEmpty(h);
            r.addNotShown(["First", "Second"], ["reason one.", "reason two."]);

            notShown = r.NotShown;
            testCase.verifyEqual(notShown.Item, ["A table"; "A plot"; "Scores"; "First"; "Second"]);
            testCase.verifyEqual(notShown.Expected, [false; false; true; true; true]);
            testCase.verifyEqual(notShown.Identifier(1:3), ...
                ["patworks:test:Boom"; "MATLAB:badsubscript"; "patworks:plot:NoScores"]);
            testCase.verifyTrue(all(notShown.Section == "One"));
            testCase.verifyTrue(contains(notShown.Reason(1), "patworks:test:Boom"));
            testCase.verifyTrue(contains(notShown.Reason(1), "broken on purpose"));
            testCase.verifyEqual(notShown.Reason(3), "The model has no scores.");
            testCase.verifyWarning(@() patworks.report.internal.warnIfFailed(r), ...
                'patworks:report:BlockFailed');

            files = r.save(fullfile(temporaryFolder(testCase), "guard.html"));
            html = readText(files.HTMLFile);
            testCase.verifyTrue(contains(html, "Not shown (A table): it could not be produced"));
            testCase.verifyTrue(contains(html, "Not shown (Scores): The model has no scores."));
            testCase.verifyTrue(contains(html, "<li>First: reason one.</li>"));
            overview = r.toStruct();
            testCase.verifyNumElements(overview.NotShown, 5);
            testCase.verifyError(@() r.addNotShown(["a", "b"], "one reason"), 'patworks:report:NotShown');

            clean = patworks.report.Report("Clean");
            clean.addSection("One");
            clean.addNotShown("Scores", "The model has no scores.");
            testCase.verifyWarningFree(@() patworks.report.internal.warnIfFailed(clean));
        end

        function aNoteNeverShowsThePlaceholderOfAMissingValue(testCase)
            % MATLAB writes <missing> and <undefined> in its own messages.
            r = patworks.report.Report("Placeholders");
            r.addSection("One");
            patworks.report.internal.addPlot(r, false, "A card", 100, ...
                @() raise('MATLAB:string:MissingNotSupported', '<missing> string element not supported.'));
            patworks.report.internal.addPlot(r, false, "Classes", 100, ...
                @() raise('patworks:plot:Classes', 'The class of row 3 is <undefined>.'));
            notShown = r.NotShown;
            testCase.verifyEqual(notShown.Expected, [false; true]);
            testCase.verifyFalse(any(contains(notShown.Reason, ["<missing>", "<undefined>"])));
            testCase.verifyTrue(contains(notShown.Reason(1), "MATLAB:string:MissingNotSupported"));
            testCase.verifyTrue(contains(notShown.Reason(1), "missing string element not supported."));
            testCase.verifyEqual(notShown.Reason(2), "The class of row 3 is undefined.");
            files = r.save(fullfile(temporaryFolder(testCase), "placeholders.html"));
            html = readText(files.HTMLFile);
            testCase.verifyFalse(contains(html, ["&lt;missing&gt;", "&lt;undefined&gt;", "<missing>"]));
        end

        function figuresTakeTheSamePlaceAtEveryResolution(testCase)
            % The image carries the width it has at 150 dpi, so a capture at
            % 50 dpi is not a small picture in a wide frame.
            widths = zeros(1, 2);
            resolutions = [50, 150];
            for k = 1:2
                r = patworks.report.Report("Width", Resolution=resolutions(k));
                r.addSection("One");
                fig = figure(Visible="off", Units="inches", Position=[1 1 6 4]);
                plot(axes(fig), 1:3, [1 3 2]);
                r.addFigure(fig, Caption="A line", Close=true);
                files = r.save(fullfile(temporaryFolder(testCase), "width.html"));
                html = readText(files.HTMLFile);
                token = regexp(html, '<img src="[^"]*" alt="A line" width="(\d+)">', 'tokens', 'once');
                testCase.verifyNotEmpty(token);
                widths(k) = str2double(token);
            end
            testCase.verifyGreaterThan(widths(2), 300);
            testCase.verifyEqual(widths(1), widths(2), 'AbsTol', 0.04 * widths(2), ...
                'The same figure takes a different place at 50 dpi and at 150 dpi.');
            testCase.verifyTrue(contains(html, "figure{margin-left:0;width:fit-content}"));
        end

        % ------------------------------------------------- output and options
        function everyOutputTargetIsWritten(testCase)
            c = regressionCase('barePLS');
            folder = temporaryFolder(testCase);
            [r, files] = patworks.report.calibration(c.Model, c.Cal, [], ...
                Sections="summary", OutputFolder=fullfile(folder, "out"), Resolution=50);
            testCase.verifyTrue(isfile(fullfile(folder, "out", "index.html")));
            testCase.verifyTrue(isfile(files.JSONFile));
            decoded = jsondecode(fileread(files.JSONFile));
            testCase.verifyTrue(isfield(decoded, 'NotShown'));
            testCase.verifyEqual(string(decoded.Title), "Calibration report: Response 1");

            extraFiles = r.save(fullfile(folder, "report.md"), Format=["md", "json"]);
            testCase.verifyTrue(isfile(extraFiles.MarkdownFile));
            testCase.verifyTrue(isfile(extraFiles.JSONFile));
            markdown = readText(extraFiles.MarkdownFile);
            testCase.verifyTrue(isempty(regexp(char(markdown), '\<NaN\>|missing>|undefined>', 'once')));
            testCase.verifyError(@() r.save(fullfile(folder, "report.md")), 'patworks:report:Exists');
            r.save(fullfile(folder, "report.md"), Overwrite=true);
            testCase.verifyError(@() patworks.report.calibration(c.Model, c.Cal, [], ...
                Sections="summary", OutputFolder=fullfile(folder, "out")), 'patworks:report:Exists');
        end

        function sectionsAskedForByNameSayWhatTheyNeed(testCase)
            c = regressionCase('barePLS');
            r = patworks.report.calibration(c.Model, c.Cal, [], Sections=["selection", "uncertainty"]);
            testCase.verifyEqual([r.Sections.Title], ["Model selection", "Uncertainty"]);
            testCase.verifyTrue(contains(sectionText(r, "Model selection"), "pass Search="));
            testCase.verifyTrue(contains(sectionText(r, "Uncertainty"), "pass Bootstrap="));
            % With the default section list the summary names them instead
            % (case barePLS of calibrationReportDegradesGracefully).
        end

        function badInputsGiveReportErrors(testCase)
            c = regressionCase('plsFull');
            calibration = @(varargin) patworks.report.calibration(c.Model, c.Cal, varargin{:});
            testCase.verifyError(@() calibration(c.Test, GroupColumn="NoSuchColumn"), ...
                'patworks:report:GroupColumn');
            testCase.verifyError(@() calibration(c.Test, Search=42), 'patworks:report:Search');
            testCase.verifyError(@() calibration(c.Test, Bootstrap=42), 'patworks:report:Bootstrap');
            testCase.verifyError(@() calibration(c.Test, CrossValidation=struct('Other', 1)), ...
                'patworks:report:CrossValidation');
            testCase.verifyError(@() calibration(c.Test, OutputFile="a.html", OutputFolder="b"), ...
                'patworks:report:Output');
            narrow = patworks.SpectralData(c.Cal.X(:, 1:10), Y=c.Cal.Y);
            testCase.verifyError(@() calibration(narrow), 'patworks:report:Data');
            testCase.verifyError(@() calibration(42), 'patworks:report:Data');
            withoutY = patworks.SpectralData(c.Cal.X);
            testCase.verifyError(@() patworks.report.calibration(c.Model, withoutY), ...
                'patworks:report:NoResponse');
            testCase.verifyError(@() patworks.report.calibration(42, c.Cal), 'patworks:report:Model');

            k = classificationCase('plsdaTwoClass');
            classification = @(varargin) patworks.report.classification(k.Model, k.Cal, varargin{:});
            testCase.verifyError(@() classification([], ClassColumn="NoSuchColumn"), ...
                'patworks:report:NoClasses');
            testCase.verifyError(@() classification([], GroupColumn="NoSuchColumn"), ...
                'patworks:report:GroupColumn');
            narrow = patworks.SpectralData(k.Cal.X(:, 1:10));
            testCase.verifyError(@() classification(narrow), 'patworks:report:Data');
            testCase.verifyError(@() classification([], CrossValidation=struct('Other', 1)), ...
                'patworks:report:CrossValidation');
            testCase.verifyError(@() patworks.report.classification(c.Model, k.Cal), ...
                'patworks:report:NotClassifier');
            testCase.verifyError(@() patworks.report.calibration(k.Model, c.Cal), ...
                'patworks:report:NotRegression');
            unlabelled = k.Cal.Samples;
            unlabelled.Class(:) = missing;
            noClasses = patworks.SpectralData(k.Cal.X, Samples=unlabelled);
            testCase.verifyError(@() patworks.report.classification(k.Model, noClasses), ...
                'patworks:report:NoClasses');
        end

        function exportedCasesAreAtMostFourteen(testCase)
            % The visual review reads every exported report: keep the list short.
            exported = exportedCases();
            testCase.verifyLessThanOrEqual(numel(exported), 14);
            testCase.verifyEqual(numel(unique(exported)), numel(exported));
            known = ["calibration-" + string(testCase.RegressionCase), ...
                "classification-" + string(testCase.ClassificationCase)];
            testCase.verifyEmpty(setdiff(exported, known), 'An exported case is not a test case.');
        end
    end
end

% ============================================================================
% Cases

function names = exportedCases()
    % The reports copied to artifacts/ci/<profile>/reports for visual review
    % (at most 14): the settings a report will certainly meet. Each has all
    % sections.
    names = ["calibration-barePLS", "calibration-plsFull", "calibration-mlrThreeVariables", ...
        "calibration-svr", "calibration-testWithoutReference", "calibration-ramanDescendingAxis", ...
        "calibration-nirProcess", "calibration-batchesHeldOut", "calibration-textHazards", ...
        "classification-plsdaTwoClass", "classification-plsdaThreeClassImbalanced", ...
        "classification-simcaTwoClass", "classification-simcaThreeClass", ...
        "classification-testWithoutClasses"];
end

function c = emptyCase()
    c = struct('Model', [], 'Cal', [], 'Test', [], 'Options', {{}}, 'Response', 1, 'UseMatrix', true, ...
        'Phrases', strings(1, 0), 'Absent', strings(1, 0), 'Missing', strings(1, 0), ...
        'Shown', strings(1, 0), 'NothingMissing', false, 'Export', false, 'MinAccuracy', NaN, ...
        'Sections', ["summary", "diagnostics", "interpretation"]);
end

function extra = captureOptions(c)
    % A report that is exported for review is captured as a user gets it
    % (the default resolution); every other report at 50 dpi, which is
    % faster. Nothing is exported without PATWORKS_CI_PROFILE.
    extra = {};
    if ~(c.Export && strlength(reviewProfile()) > 0)
        extra = {'Resolution', 50};
    end
end

function ciProfile = reviewProfile()
    % The CI profile that asks for the review copies; "" outside CI.
    ciProfile = string(getenv('PATWORKS_CI_PROFILE'));
end

function c = regressionCase(name)
    c = emptyCase();
    everything = ["summary", "data", "pipeline", "preprocessing", "selection", "performance", ...
        "diagnostics", "interpretation", "uncertainty", "provenance"];
    dataSections = ["summary", "performance"];
    [X, Y, wavelengths] = simulateSpectra(101, 36, 60);
    y = Y(:, 1);
    calPick = 1:24;
    testPick = 25:36;
    cal = namedData(X, y, wavelengths, calPick, "Calibration lot");
    test = namedData(X, y, wavelengths, testPick, "Test lot");
    latentPlots = ["Variable importance (VIP)", "Outlier map: Hotelling T² against Q"];
    switch string(name)
        case "barePLS"
            % No metadata at all: no names, units, axis, sample IDs or test set.
            c.Cal = patworks.SpectralData(X(calPick, :), Y=y(calPick));
            c.Model = fit(patworks.regression.PLS(NumComponents=3), c.Cal.X, c.Cal.Y);
            c.Sections = everything;
            c.NothingMissing = true;
            c.Phrases = ["Calibration report: Response 1", "axis: Variable index, the 1-based column number", ...
                "Samples are treated as independent", "they need a test set or cross-validation", ...
                "Not included: Model selection", "not recorded", "Scores of the calibration samples", ...
                "RMSEC is optimistic because", "the axis range of the calibration set", ...
                "the options of its constructor"];
            % No test set: no caption or hint names one.
            c.Absent = ["g/100 g", "Wavelength", "It needs the result of the search", ...
                "RMSEP on the test set", "test range", "calibration and test samples", ...
                "Bland-Altman", "short public properties"];
        case "plsFull"
            template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=3)});
            c.Cal = cal;
            c.Test = test;
            c.Model = fit(template, cal);
            c.UseMatrix = false;
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, Method="venetian", NumFolds=4);
            cv = patworks.modelSelection.crossValidate(template, cal, Splits=splits, NJobs=1);
            c.Options = {'CrossValidation', cv, 'Author', "QC lab", 'Notes', "Synthetic example."};
            c.Sections = everything;
            c.NothingMissing = true;
            c.Phrases = ["Calibration report: Protein", "g/100 g", "QC lab", "Synthetic example.", ...
                "RMSECV", "axis: Wavelength (nm)", "Not included: Model selection", ...
                "RMSEP on the test set estimates", "Scores of calibration and test samples", ...
                "the test range lies inside the calibration range", ...
                "limit for new samples, applied here to every sample", ...
                "T² limit for calibration samples (", ...
                "The map under Diagnostics draws the T² limit for new samples"];
        case "pcr"
            c.Cal = cal;
            c.Test = test;
            c.Model = fit(patworks.regression.PCR(NumComponents=3, NJobs=1), cal.X, cal.Y);
            c.Phrases = "3 PC";
            c.Missing = latentPlots;
            c.Shown = "Regression vector";
        case "mlrThreeVariables"
            % Three process variables, not spectra.
            Xp = processVariables(102, y);
            c.Cal = patworks.SpectralData(Xp(calPick, :), Y=y(calPick));
            c.Test = patworks.SpectralData(Xp(testPick, :), Y=y(testPick));
            c.Model = fit(patworks.regression.MLR(NJobs=1), c.Cal.X, c.Cal.Y);
            c.Sections = everything;
            c.Phrases = ["Variable profiles coloured by", "Largest prediction errors", ...
                "the regression vector shows which variables drive the prediction"];
            c.Absent = ["each spectrum", "T² limit are extreme"];
            c.Missing = [latentPlots, "Loadings of the first components", ...
                "Scores of calibration and test samples"];
            c.Shown = "Regression vector";
        case "svr"
            c.Cal = cal;
            c.Test = test;
            c.Model = fit(patworks.regression.SVR(Kernel="rbf", NJobs=1), cal.X, cal.Y);
            c.Sections = everything;
            c.Phrases = ["Permutation importance on the test set", "Largest prediction errors", ...
                "permutation importance shows how much the prediction error grows"];
            c.Absent = "T² limit are extreme";
            c.Missing = [latentPlots, "Regression vector"];
        case "randomForest"
            c.Cal = cal;
            c.Model = fit(patworks.regression.RandomForest(NumTrees=10, NJobs=1), cal.X, cal.Y);
            c.Phrases = "Permutation importance on the calibration set (optimistic";
            c.Missing = [latentPlots, "Regression vector"];
        case "knn"
            c.Cal = cal;
            c.Test = test;
            c.Model = fit(patworks.regression.KNN(NumNeighbors=3), cal.X, cal.Y);
            c.Phrases = "Permutation importance on the test set";
            c.Missing = [latentPlots, "Regression vector"];
        case "gaussianProcess"
            c.Cal = cal;
            c.Test = test;
            c.Model = fit(patworks.regression.GaussianProcess(Optimize=false), cal.X, cal.Y);
            c.Missing = latentPlots;
        case "kernelPLS"
            c.Cal = cal;
            c.Test = test;
            c.Model = fit(patworks.regression.KernelPLS(NumComponents=2), cal.X, cal.Y);
            c.Missing = latentPlots;
        case "locallyWeightedPLS"
            c.Cal = cal;
            c.Test = test;
            c.Model = fit(patworks.regression.LocallyWeightedPLS(NumComponents=2, NJobs=1), cal.X, cal.Y);
            c.Missing = latentPlots;
        case "biasCorrected"
            % A wrapper without NumFeaturesOut: the step table must not fail.
            base = fit(patworks.regression.PLS(NumComponents=3), cal.X, cal.Y);
            c.Cal = cal;
            c.Test = test;
            c.Model = patworks.regression.correctBias(base, cal.X, cal.Y);
            c.Sections = ["summary", "pipeline", "interpretation"];
            c.Shown = "Steps of the fitted model";
        case "testOfOne"
            c.Cal = cal;
            c.Test = namedData(X, y, wavelengths, 25, "One sample");
            c.Model = fit(patworks.regression.PLS(NumComponents=3), cal.X, cal.Y);
            c.Sections = dataSections;
            c.Phrases = ["it has only 1 sample with a reference value", ...
                "cannot be computed from its 1 reference value (", "– = not available"];
            % The plot is drawn with "n/a" on its card; limits of agreement
            % need two samples.
            c.Shown = "Predicted against reference: calibration and test";
            c.Missing = "Agreement with the reference method (test set; bias ± 1.96 SD)";
        case "testOfTwo"
            c.Cal = cal;
            c.Test = namedData(X, y, wavelengths, 25:26, "Two samples");
            c.Model = fit(patworks.regression.PLS(NumComponents=3), cal.X, cal.Y);
            c.Sections = dataSections;
            c.Phrases = ["it has only 2 samples with reference values", "– = not available", ...
                "Syx of the test set cannot be computed from its 2 reference values (too few, " + ...
                "or all equal) and is shown as –"];
            c.Shown = ["Predicted against reference: calibration and test", ...
                "Agreement with the reference method (test set; bias ± 1.96 SD)"];
        case "testWithoutReference"
            c.Cal = cal;
            c.Test = patworks.SpectralData(X(testPick, :), Axis=wavelengths, AxisName="Wavelength", ...
                AxisUnits="nm", Name="New samples");
            c.Model = fit(patworks.regression.PLS(NumComponents=3), cal.X, cal.Y);
            c.Sections = everything;
            c.Phrases = ["RMSEP and the test-set checks are not reported", "No test reference values", ...
                "the test set has no reference values", "Scores of calibration and test samples", ...
                "RMSEC is optimistic because"];
            % The test set has spectra only: nothing reads as if it were scored.
            c.Absent = ["RMSEP on the test set estimates", "Bland-Altman limits of agreement", ...
                "test range lies inside"];
        case "constantTestReference"
            c.Cal = cal;
            c.Test = namedData(X, 10 * ones(size(y)), wavelengths, testPick, "Constant reference");
            c.Model = fit(patworks.regression.PLS(NumComponents=3), cal.X, cal.Y);
            c.Sections = dataSections;
            c.Phrases = ["Slope is not checked on the test predictions", "– = not available"];
            c.Shown = ["Predicted against reference: calibration and test", ...
                "Agreement with the reference method (test set; bias ± 1.96 SD)"];
        case "twoResponses"
            c.Cal = patworks.SpectralData(X(calPick, :), Axis=wavelengths, Y=Y(calPick, :), ...
                ResponseNames=["Protein", "Moisture"], ResponseUnits=["g/100 g", "%"]);
            c.Test = patworks.SpectralData(X(testPick, :), Axis=wavelengths, Y=Y(testPick, :), ...
                ResponseNames=["Protein", "Moisture"], ResponseUnits=["g/100 g", "%"]);
            c.Model = fit(patworks.regression.PLS(NumComponents=3), c.Cal.X, c.Cal.Y);
            c.Options = {'Response', "Moisture"};
            c.Response = 2;
            c.Sections = ["summary", "performance"];
            c.Phrases = "Calibration report: Moisture";
        case "unnamedCalibrationResponse"
            % The calibration response has no name, the test response has
            % one: they are matched by position and the test set is scored.
            c.Cal = patworks.SpectralData(X(calPick, :), Axis=wavelengths, AxisName="Wavelength", ...
                AxisUnits="nm", Y=y(calPick));
            c.Test = test;
            c.Model = fit(patworks.regression.PLS(NumComponents=3), c.Cal.X, c.Cal.Y);
            c.Sections = ["summary", "performance"];
            c.Phrases = "Calibration report: Response 1";
            c.Absent = ["RMSEP and the test-set checks are not reported", "g/100 g"];
        case "moreVariablesThanSamples"
            [Xw, Yw, wide] = simulateSpectra(103, 16, 120);
            c.Cal = namedData(Xw, Yw(:, 1), wide, 1:12, "Few samples");
            c.Test = namedData(Xw, Yw(:, 1), wide, 13:16, "Four samples");
            c.Model = fit(patworks.regression.PLS(NumComponents=2), c.Cal.X, c.Cal.Y);
            c.Sections = ["summary", "diagnostics"];
        case "ramanDescendingAxis"
            % A descending, unevenly spaced wavenumber axis; baseline-heavy
            % spectra; baseline correction and normalisation before PLS.
            [Xr, yr, shifts] = simulateRaman(104, 36, 80);
            c.Cal = ramanData(Xr, yr, shifts, calPick, "Raman calibration");
            c.Test = ramanData(Xr, yr, shifts, testPick, "Raman test");
            template = patworks.Pipeline({patworks.preprocessing.AsLS(Lambda=1e4), ...
                patworks.preprocessing.VectorNormalizer(), patworks.regression.PLS(NumComponents=3)});
            c.Model = fit(template, c.Cal);
            c.UseMatrix = false;
            splits = patworks.modelSelection.makeSplits(c.Cal.NumSamples, Method="venetian", NumFolds=4);
            cv = patworks.modelSelection.crossValidate(template, c.Cal, Splits=splits, NJobs=1);
            c.Options = {'CrossValidation', cv};
            c.Sections = everything;
            c.Phrases = ["axis: Raman shift (cm⁻¹)", "mg/mL", "Concentration"];
        case {'nirProcess', 'nirProcessSplitReplicates'}
            % Time-ordered scans of a process with drift: three replicate
            % scans per reference sample, a Time column.
            [d, sampleNumber] = processScans(105);
            c.Cal = d.rows(sampleNumber <= 12);
            c.Test = d.rows(sampleNumber > 12);
            template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=3)});
            c.Model = fit(template, c.Cal);
            c.UseMatrix = false;
            if string(name) == "nirProcess"
                splits = patworks.modelSelection.makeSplits(c.Cal.NumSamples, Method="group", ...
                    Groups=string(c.Cal.SampleID), NumFolds=4);
                c.Sections = everything;
                c.Phrases = ["repeated sample IDs", "replicate scans of one sample", ...
                    "Cross-validation kept every sample ID in one fold", "Samples.Time is present", ...
                    "No test sample ID occurs in the calibration set", ...
                    "Residuals of the test set against time"];
            else
                splits = patworks.modelSelection.makeSplits(c.Cal.NumSamples, Method="venetian", NumFolds=4);
                c.Sections = "summary";   % the checks are about the bullets of the summary
                c.Phrases = ["repeated sample IDs", "cross-validation split", ...
                    "is optimistic for a new sample ID"];
            end
            cv = patworks.modelSelection.crossValidate(template, c.Cal, Splits=splits, NJobs=1);
            c.Options = {'CrossValidation', cv};
        case "batchesHeldOut"
            % Batches of very unequal size, one with a single sample; the
            % test set is two whole batches that are not in calibration.
            [Xb, Yb, wb] = simulateSpectra(106, 40, 60);
            batchNames = [repmat("B1", 12, 1); repmat("B2", 9, 1); repmat("B3", 6, 1); "B4"; ...
                repmat("B5", 8, 1); repmat("B6", 4, 1)];
            samples = table("T" + string((1:40).'), categorical(batchNames), ...
                'VariableNames', {'SampleID', 'Batch'});
            d = patworks.SpectralData(Xb, Axis=wb, AxisName="Wavelength", AxisUnits="nm", Y=Yb(:, 1), ...
                ResponseNames="Assay", ResponseUnits="mg", Samples=samples, Name="Batch study");
            c.Cal = d.rows(1:28);
            c.Test = d.rows(29:40);
            template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=2)});
            c.Model = fit(template, c.Cal);
            c.UseMatrix = false;
            splits = patworks.modelSelection.makeSplits(c.Cal.NumSamples, Method="group", ...
                Groups=string(c.Cal.Samples.Batch), NumFolds=3);
            cv = patworks.modelSelection.crossValidate(template, c.Cal, Splits=splits, NJobs=1);
            c.Options = {'CrossValidation', cv};
            c.Sections = everything;
            c.Phrases = ["The calibration samples form 4 groups by Samples.Batch (1 to 12 samples per group); " + ...
                "1 with a single sample (B4)", "The test set holds 2 whole groups that are not in the " + ...
                "calibration set (B5, B6)", "Cross-validation kept every group in one fold", ...
                "Errors per group (Samples.Batch)", "Samples per group (Samples.Batch) and set"];
        case "textHazards"
            % Markup, quotes, non-ASCII letters and a very long name in
            % every user text.
            longName = "S" + string(repmat('x', 1, 150));
            identifiers = "<s" + string(calPick(:)) + ">";
            identifiers(1) = longName;
            lots = repmat("Lot <A> & co", numel(calPick), 1);
            samples = table(identifiers, lots, 'VariableNames', {'SampleID', 'Batch'});
            c.Cal = patworks.SpectralData(X(calPick, :), Axis=wavelengths, AxisName="Bølgetal æøå", ...
                AxisUnits="cm⁻¹", Y=y(calPick), ResponseNames="API <b>bold</b> & more", ...
                ResponseUnits="µg/°C", Samples=samples, Name="Lot & <Co> ""quoted""");
            c.Test = patworks.SpectralData(X(testPick, :), Axis=wavelengths, AxisName="Bølgetal æøå", ...
                AxisUnits="cm⁻¹", Y=y(testPick), ResponseNames="API <b>bold</b> & more", ...
                ResponseUnits="µg/°C", Name="Test <set>");
            c.Model = fit(patworks.regression.PLS(NumComponents=3), c.Cal.X, c.Cal.Y);
            c.Options = {'Author', "Åse & Søn <QC>", 'Notes', "A note with <tag> & ampersand.", ...
                'Title', "Report <1> & ""more"""};
            c.Sections = everything;
            c.Phrases = ["Lot &lt;A&gt; &amp; co", "A note with &lt;tag&gt; &amp; ampersand.", ...
                "The calibration samples form 1 group by Samples.Batch", ...
                "The test set has no Samples.Batch column"];
        case "selectorPipeline"
            template = patworks.Pipeline({patworks.preprocessing.RangeSelector(Start=1300, End=2100), ...
                patworks.preprocessing.SNV(), patworks.regression.PLS(NumComponents=3)});
            c.Cal = cal;
            c.Test = test;
            c.Model = fit(template, cal);
            c.UseMatrix = false;
            c.Sections = ["summary", "pipeline", "preprocessing", "interpretation"];
        case "scalerOnly"
            template = patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=2)});
            c.Cal = cal;
            c.Test = test;
            c.Model = fit(template, cal);
            c.UseMatrix = false;
            c.Sections = ["summary", "pipeline", "preprocessing"];
        otherwise
            error('patworks:test:UnknownCase', 'Unknown regression case "%s".', name);
    end
    c.Export = any(exportedCases() == "calibration-" + string(name));
end

function c = classificationCase(name)
    c = emptyCase();
    everything = ["summary", "data", "performance", "distances", "scores", "misclassified", "provenance"];
    c.Sections = ["summary", "performance", "misclassified"];
    latentPlots = ["Class distances (Coomans plot)", "Scores coloured by class"];
    switch string(name)
        case "plsdaTwoClass"
            [X, labels, wavelengths] = simulateClasses(201, [24 24], 60, 1);
            d = classData(X, categorical(labels), wavelengths);
            c.Cal = d.rows(1:2:48);
            c.Test = d.rows(2:2:48);
            template = patworks.classification.PLSDA(NumComponents=2);
            calLabels = labels(1:2:48);   % the class column is categorical, the model labels text
            c.Model = fit(template, c.Cal.X, calLabels);
            splits = patworks.modelSelection.makeSplits(c.Cal.NumSamples, Method="venetian", NumFolds=4);
            cv = patworks.modelSelection.crossValidate(template, c.Cal.X, calLabels, ...
                Splits=splits, NJobs=1);
            c.Options = {'CrossValidation', cv};
            c.Sections = everything;
            c.NothingMissing = true;
            c.Phrases = ["Accuracy (cross-validation)", "Confusion matrix: cross-validation", ...
                "Samples are treated as independent"];
        case "plsdaThreeClassImbalanced"
            % Three classes, one with few samples; two calibration samples
            % without a true class.
            [X, labels, wavelengths] = simulateClasses(202, [28 18 7], 60, 1);
            d = classData(X, labels, wavelengths);
            calPick = [1:20, 29:40, 47:50];
            testPick = [21:28, 41:46, 51:53];
            calLabels = labels(calPick);
            c.Model = fit(patworks.classification.PLSDA(NumComponents=3), X(calPick, :), calLabels);
            samples = d.Samples(calPick, :);
            samples.Class([3 25]) = missing;
            c.Cal = patworks.SpectralData(X(calPick, :), Axis=wavelengths, AxisName="Wavelength", ...
                AxisUnits="nm", Samples=samples, Name="Three materials");
            c.Test = d.rows(testPick);
            c.Sections = everything;
            c.Phrases = ["2 of 36 calibration samples have no true class", "No true class"];
        case "simcaTwoClass"
            % A strict SIMCA model; the test set also holds a material the
            % model was not trained on.
            [X, labels, wavelengths] = simulateClasses(203, [20 20 5], 60, 1);
            d = classData(X, labels, wavelengths);
            calPick = [1:14, 21:34];
            testPick = [15:20, 35:40, 41:45];
            c.Cal = d.rows(calPick);
            c.Test = d.rows(testPick);
            c.Model = fit(patworks.classification.SIMCA(NumComponents=2, NJobs=1, ...
                PredictionRule="strict"), c.Cal.X, labels(calPick));
            c.Sections = everything;
            c.MinAccuracy = 0.7;   % two well separated classes
            c.Phrases = ["5 test samples belong to a class the model was not trained on (Gamma)", ...
                "Assignments per set", "assigned to no single class", ...
                "a SIMCA model has one principal component model per class", ...
                "see Class distances for the distance of each sample to the class models"];
            c.Absent = "must be a fitted latent-variable model";
            c.Shown = "Class distances (Coomans plot)";
            c.Missing = "Scores coloured by class";
        case "simcaThreeClass"
            % Three well separated classes of unequal size: what a SIMCA
            % report normally looks like.
            [X, labels, wavelengths] = simulateClasses(215, [20 18 12], 60, 1);
            d = classData(X, labels, wavelengths);
            calPick = [1:14, 21:32, 39:46];
            testPick = [15:20, 33:38, 47:50];
            c.Cal = d.rows(calPick);
            c.Test = d.rows(testPick);
            c.Model = fit(patworks.classification.SIMCA(NumComponents=2, NJobs=1, ...
                PredictionRule="strict"), c.Cal.X, labels(calPick));
            c.Sections = everything;
            c.MinAccuracy = 0.7;
            c.Phrases = ["a SIMCA model has one principal component model per class", ...
                "see Class distances for the distance of each sample to the class models"];
            c.Absent = "must be a fitted latent-variable model";
            c.Shown = "Class distances (Coomans plot)";
            c.Missing = "Scores coloured by class";
        case "simcaOverlappingClasses"
            % A hard case: the first two classes have the same band (the
            % spectra cannot tell them apart, so a strict model accepts their
            % samples in both and assigns them to neither); the third has
            % five calibration samples.
            [X, labels, wavelengths] = simulateClasses(204, [20 18 8], 60, 0);
            d = classData(X, labels, wavelengths);
            calPick = [1:14, 21:32, 39:43];
            testPick = [15:20, 33:38, 44:46];
            c.Cal = d.rows(calPick);
            c.Test = d.rows(testPick);
            c.Model = fit(patworks.classification.SIMCA(NumComponents=2, NJobs=1, ...
                PredictionRule="strict"), c.Cal.X, labels(calPick));
            c.Sections = ["summary", "performance", "scores"];
            c.Phrases = ["Assignments per set", "assigned to no single class", ...
                "shows the distance of each sample to the class models"];
            c.Missing = "Scores coloured by class";
        case "svmda"
            [c, labels] = threeClassSets(c, 205);
            c.Model = fit(patworks.classification.SVMDA(NJobs=1), c.Cal.X, labels);
            c.Sections = ["summary", "distances", "scores"];
            c.Missing = latentPlots;
            c.Phrases = ["class distances are drawn for SIMCA and PLS-DA models", ...
                "scores are drawn for models with latent variables"];
        case "knnNumericLabels"
            [X, labels, wavelengths] = simulateClasses(206, [16 16 16], 60, 1);
            [~, ~, numeric] = unique(labels);
            samples = table("N" + string((1:48).'), numeric, 'VariableNames', {'SampleID', 'Class'});
            d = patworks.SpectralData(X, Axis=wavelengths, Samples=samples);
            c.Cal = d.rows(1:2:48);
            c.Test = d.rows(2:2:48);
            c.Model = fit(patworks.classification.KNN(NumNeighbors=3), c.Cal.X, c.Cal.Samples.Class);
            c.Sections = ["summary", "data", "performance", "scores"];
            c.Missing = "Scores coloured by class";
        case "randomForestClasses"
            [c, labels] = threeClassSets(c, 207);
            c.Model = fit(patworks.classification.RandomForest(NumTrees=10, NJobs=1), c.Cal.X, labels);
            c.Sections = ["summary", "distances"];
            c.Missing = "Class distances (Coomans plot)";
        case "discriminantFourVariables"
            % Four unnamed variables, not spectra.
            stream = RandStream('mt19937ar', 'Seed', 208);
            labels = [repmat("low", 20, 1); repmat("high", 20, 1)];
            X = randn(stream, 40, 4) + [zeros(20, 4); 3 * ones(20, 4)];
            samples = table(labels, 'VariableNames', {'Class'});
            d = patworks.SpectralData(X, Samples=samples);
            c.Cal = d.rows(1:2:40);
            c.Test = d.rows(2:2:40);
            c.Model = fit(patworks.classification.DiscriminantAnalysis(), c.Cal.X, labels(1:2:40));
            c.Sections = ["summary", "data", "misclassified"];
            c.Phrases = "variable profiles are coloured by their true class";
        case "testWithoutClasses"
            [c, labels] = threeClassSets(c, 209);
            c.Test = patworks.SpectralData(c.Test.X, Axis=c.Test.Axis, AxisName="Wavelength", ...
                AxisUnits="nm", Name="New samples");
            c.Model = fit(patworks.classification.PLSDA(NumComponents=3), c.Cal.X, labels);
            c.Sections = everything;
            c.Phrases = ["The test set is predicted but not scored", "it has no Samples.Class column", ...
                "Predicted classes of the test set"];
            c.Missing = "Confusion matrix: test";
        case "unseenTestClass"
            [X, labels, wavelengths] = simulateClasses(210, [20 20 6], 60, 1);
            d = classData(X, labels, wavelengths);
            c.Cal = d.rows([1:14, 21:34]);
            c.Test = d.rows([15:20, 35:40, 41:46]);
            c.Model = fit(patworks.classification.PLSDA(NumComponents=2), c.Cal.X, labels([1:14, 21:34]));
            c.Phrases = "6 test samples belong to a class the model was not trained on (Gamma)";
        case "classAbsentFromTest"
            [X, labels, wavelengths] = simulateClasses(211, [20 20], 60, 1);
            d = classData(X, labels, wavelengths);
            c.Cal = d.rows([1:14, 21:34]);
            c.Test = d.rows(15:20);
            c.Model = fit(patworks.classification.PLSDA(NumComponents=2), c.Cal.X, labels([1:14, 21:34]));
            c.Phrases = "the test set has no samples of Beta, so its sensitivity is not tested";
        case "barePLSDA"
            % Only spectra and a class column: no axis, names, IDs or test set.
            [X, labels] = simulateClasses(212, [15 15], 60, 1);
            c.Cal = patworks.SpectralData(X, Samples=table(labels, 'VariableNames', {'Class'}));
            c.Model = fit(patworks.classification.PLSDA(NumComponents=2), X, labels);
            c.Sections = everything;
            c.NothingMissing = true;
            c.Phrases = ["Accuracy is from the calibration set only", "Samples are treated as independent", ...
                "calibration accuracy is optimistic because"];
            c.Absent = ["accuracy on the test set", "test samples should fall"];
        case "pipelinePLSDA"
            [c, labels] = threeClassSets(c, 213);
            template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.classification.PLSDA(NumComponents=3)});
            c.Model = fit(template, c.Cal.X, labels);
            c.Sections = ["summary", "performance", "scores"];
        case "plsdaBatches"
            % Batches as a grouping variable, grouped folds, a held-out batch.
            [X, labels, wavelengths] = simulateClasses(214, [24 24], 60, 1);
            batchNames = repmat(["B1"; "B2"; "B3"; "B4"], 12, 1);
            samples = table("P" + string((1:48).'), labels, batchNames, ...
                'VariableNames', {'SampleID', 'Class', 'Batch'});
            d = patworks.SpectralData(X, Axis=wavelengths, AxisName="Wavelength", AxisUnits="nm", ...
                Samples=samples, Name="Batches");
            c.Cal = d.rows(batchNames ~= "B4");
            c.Test = d.rows(batchNames == "B4");
            template = patworks.classification.PLSDA(NumComponents=2);
            calLabels = labels(batchNames ~= "B4");
            c.Model = fit(template, c.Cal.X, calLabels);
            splits = patworks.modelSelection.makeSplits(c.Cal.NumSamples, Method="group", ...
                Groups=string(c.Cal.Samples.Batch), NumFolds=3);
            cv = patworks.modelSelection.crossValidate(template, c.Cal.X, calLabels, Splits=splits, NJobs=1);
            c.Options = {'CrossValidation', cv};
            c.Sections = ["summary", "data"];
            c.Phrases = ["The calibration samples form 3 groups by Samples.Batch", ...
                "The test set holds 1 whole group that is not in the calibration set (B4)", ...
                "Cross-validation kept every group in one fold"];
        otherwise
            error('patworks:test:UnknownCase', 'Unknown classification case "%s".', name);
    end
    c.Export = any(exportedCases() == "classification-" + string(name));
end

function [c, calLabels] = threeClassSets(c, seed)
    % Three well separated classes, every other sample in the test set.
    [X, labels, wavelengths] = simulateClasses(seed, [16 16 16], 60, 1);
    d = classData(X, labels, wavelengths);
    c.Cal = d.rows(1:2:48);
    c.Test = d.rows(2:2:48);
    calLabels = labels(1:2:48);
end

% ============================================================================
% Synthetic data (local random streams only)

function [X, Y, wavelengths] = simulateSpectra(seed, n, p)
    % Two overlapping bands on an offset; Y(:,1) scales the first band,
    % Y(:,2) the second.
    stream = RandStream('mt19937ar', 'Seed', seed);
    wavelengths = linspace(1100, 2300, p);
    analyte = 5 + 10 * rand(stream, n, 1);
    other = rand(stream, n, 1);
    firstBand = exp(-((wavelengths - 1500) / 90) .^ 2);
    secondBand = exp(-((wavelengths - 1950) / 140) .^ 2);
    offset = 0.2 + 0.05 * rand(stream, n, 1);
    X = 0.02 * analyte * firstBand + 0.3 * other * secondBand + offset * ones(1, p) + ...
        0.002 * randn(stream, n, p);
    Y = [analyte + 0.05 * randn(stream, n, 1), 4 * other + 0.02 * randn(stream, n, 1)];
end

function X = processVariables(seed, y)
    % Three process variables, one of them related to the response.
    stream = RandStream('mt19937ar', 'Seed', seed);
    n = numel(y);
    X = [y + 0.5 * randn(stream, n, 1), 3 * rand(stream, n, 1), 20 + randn(stream, n, 1)];
end

function [X, y, shifts] = simulateRaman(seed, n, p)
    % Narrow bands on a strong, curved background; the wavenumber axis is
    % descending and unevenly spaced.
    stream = RandStream('mt19937ar', 'Seed', seed);
    shifts = 3200 - cumsum(4 + 6 * rand(stream, 1, p));
    y = 1 + 4 * rand(stream, n, 1);
    position = (shifts - min(shifts)) / (max(shifts) - min(shifts));
    background = (20 + 10 * rand(stream, n, 1)) * (1 + 2 * position .^ 2);
    band = exp(-((shifts - 2900) / 25) .^ 2);
    reference = exp(-((shifts - 3050) / 20) .^ 2);
    X = background + 3 * y * band + 8 * ones(n, 1) * reference + 0.05 * randn(stream, n, p);
end

function d = ramanData(X, y, shifts, pick, setName)
    d = patworks.SpectralData(X(pick, :), Axis=shifts, AxisName="Raman shift", AxisUnits="cm⁻¹", ...
        Y=y(pick), ResponseNames="Concentration", ResponseUnits="mg/mL", ...
        SampleIDs="R" + string(pick(:)), Name=setName);
end

function [d, sampleNumber] = processScans(seed)
    % 16 reference samples, three replicate scans each, in time order with
    % a slow drift of the offset; Samples.Time in minutes.
    [Xs, Ys, wavelengths] = simulateSpectra(seed, 16, 60);
    stream = RandStream('mt19937ar', 'Seed', seed + 1000);
    sampleNumber = repelem((1:16).', 3);
    n = numel(sampleNumber);
    scanTime = (1:n).' * 2;
    X = Xs(sampleNumber, :) + 0.0005 * scanTime * ones(1, 60) + 0.001 * randn(stream, n, 60);
    samples = table("P" + string(sampleNumber), scanTime, 'VariableNames', {'SampleID', 'Time'});
    d = patworks.SpectralData(X, Axis=wavelengths, AxisName="Wavelength", AxisUnits="nm", ...
        Y=Ys(sampleNumber, 1), ResponseNames="Moisture", ResponseUnits="%", Samples=samples, ...
        Name="Dryer run", Info=struct('TimeUnits', "min"));
end

function [X, labels, wavelengths] = simulateClasses(seed, sizes, p, separation)
    % One band per class, 300 nm apart; SEPARATION scales the distance
    % between the first two (0: the same band, classes that cannot be told
    % apart). The classes are named Alpha, Beta, Gamma and Delta.
    classNames = ["Alpha", "Beta", "Gamma", "Delta"];
    stream = RandStream('mt19937ar', 'Seed', seed);
    wavelengths = linspace(1100, 2300, p);
    centres = 1400 + 300 * (0:numel(sizes) - 1);
    centres(2) = centres(1) + separation * 300;
    X = zeros(0, p);
    labels = strings(0, 1);
    for k = 1:numel(sizes)
        band = exp(-((wavelengths - centres(k)) / 90) .^ 2);
        bandHeight = 1 + 0.08 * randn(stream, sizes(k), 1);
        X = [X; 0.3 + bandHeight * band + 0.01 * randn(stream, sizes(k), p)]; %#ok<AGROW>
        labels = [labels; repmat(classNames(k), sizes(k), 1)]; %#ok<AGROW>
    end
end

function d = classData(X, labels, wavelengths)
    n = size(X, 1);
    samples = table("C" + string((1:n).'), labels, 'VariableNames', {'SampleID', 'Class'});
    d = patworks.SpectralData(X, Axis=wavelengths, AxisName="Wavelength", AxisUnits="nm", ...
        Samples=samples, Name="Materials");
end

function d = namedData(X, y, wavelengths, pick, setName)
    d = patworks.SpectralData(X(pick, :), Axis=wavelengths, AxisName="Wavelength", AxisUnits="nm", ...
        Y=y(pick), ResponseNames="Protein", ResponseUnits="g/100 g", ...
        SampleIDs="S" + string(pick(:)), Name=setName);
end

% ============================================================================
% Checks

function verifyClean(testCase, r, html)
    % Nothing shown is an artefact, and every section has content.
    shown = visibleText(html);
    % ... and a count agrees with its noun ("1 test sample has"), no
    % probability is given for "0 or more", and a class is not "class Class A".
    patterns = ["\<NaN\>", "\<NaT\>", "&lt;missing&gt;", "&lt;undefined&gt;", "\<undefined\>", ...
        "\(\s*\)", "a\.u\.", "Error using", "MException", ...
        "(?<![\d.])1 (test |calibration )?samples (have|are|belong)\>", "(?<![\d.])1 samples\>", ...
        "(?<![\d.])0 or more has probability", "\<[Cc]lass Class\>"];
    for forbidden = patterns
        found = regexp(char(shown), char(forbidden), 'match', 'once');
        testCase.verifyTrue(isempty(found), "The report shows """ + string(found) + """.");
    end
    testCase.verifyFalse(contains(html, "<missing>"));
    % Every image states its display width (see Report: the width at 150 dpi).
    testCase.verifyEqual(numel(regexp(html, '<img src="[^"]*" alt="[^"]*" width="\d+">')), ...
        count(html, "<img src="), 'An image has no width.');
    testCase.verifyEqual(count(html, "<section id="), numel(r.Sections));
    testCase.verifyGreaterThan(numel(r.Sections), 0);
    for k = 1:numel(r.Sections)
        testCase.verifyGreaterThanOrEqual(numel(r.Sections(k).Blocks), 2, ...
            "Section """ + r.Sections(k).Title + """ has no content.");
    end
    testCase.verifyTrue(isempty(regexp(char(html), '<h[23]>[^<]*</h[23]>\s*</section>', 'once')), ...
        'A section is an empty heading.');
end

function verifyExpectations(testCase, r, html, c)
    % The sentences that replace missing content appear where expected, and
    % no item failed for an undocumented reason.
    notShown = r.NotShown;
    failed = notShown(~notShown.Expected, :);
    if ~isempty(failed)
        testCase.verifyFail("Items failed unexpectedly: " + strjoin(reshape(failed.Item + " [" + ...
            failed.Identifier + "] " + failed.Reason, 1, []), " | "));
    end
    shown = visibleText(html);
    for phrase = c.Phrases
        testCase.verifyTrue(contains(shown, phrase), "Missing in the report: " + phrase);
    end
    for phrase = c.Absent
        testCase.verifyFalse(contains(shown, phrase), "Should not be in the report: " + phrase);
    end
    for item = c.Missing
        testCase.verifyTrue(any(notShown.Item == item), "Expected a ""Not shown"" line for: " + item);
        testCase.verifyTrue(contains(shown, item), "No sentence in the report for: " + item);
    end
    for item = c.Shown
        testCase.verifyFalse(any(notShown.Item == item), "Should be shown: " + item);
    end
    if c.NothingMissing
        testCase.verifyEqual(height(notShown), 0, "Not shown: " + strjoin(reshape(notShown.Item, 1, []), ", "));
        testCase.verifyFalse(contains(shown, "Not shown"));
    end
end

function verifySettings(testCase, r, c, wanted)
    % The settings table of Provenance lists constructor options only:
    % nothing a fit produces, and the option WANTED when the model has it.
    if ~any(c.Sections == "provenance")
        return
    end
    block = findBlock(r, "Provenance", "table");
    if isempty(block)
        return   % a model without name-value options: one sentence instead
    end
    listed = block.Table.Setting;
    fitted = ["IsFitted", "NumFeaturesIn", "NumFeaturesOut", "Intercept", "Coef", "Coefficients", ...
        "XMean", "YMean", "XScores", "XLoadings", "YLoadings", "YWeights", "YRotations", ...
        "ExplainedXVarianceRatio", "NumIterations", "TerminationReason", "Classes", "ClassModels"];
    testCase.verifyEmpty(intersect(listed, fitted), 'The settings table lists fitted values.');
    testCase.verifyFalse(any(ismissing(block.Table.Value) | strlength(block.Table.Value) == 0));
    [~, estimator] = patworks.plot.internal.describeModel(c.Model);
    if isprop(estimator, wanted)
        testCase.verifyTrue(any(listed == wanted), "The settings table does not list " + wanted + ".");
    end
end

function verifyLimitsAgree(testCase, r, c)
    % The two T² limits are the same numbers in the Summary check and in
    % the caption of the Diagnostics table, each with the samples it applies to.
    stats = patworks.plot.internal.bOutlierStats(c.Model, c.Cal, c.Cal);
    forNew = string(sprintf('%.4g', stats.T2Limit));
    forCalibration = string(sprintf('%.4g', stats.T2CalibrationLimit));
    testCase.verifyNotEqual(forNew, forCalibration);
    check = sectionText(r, "Summary");
    testCase.verifyTrue(contains(check, "T² limit for calibration samples (" + forCalibration + ")"));
    testCase.verifyTrue(contains(check, "T² limit for new samples (" + forNew + ")"));
    block = findBlock(r, "Diagnostics", "table");
    testCase.verifyTrue(contains(block.Caption, "T² limit of the map (" + forNew + ": "));
    testCase.verifyTrue(contains(block.Caption, "limit for calibration samples (" + forCalibration + ")"));
end

function verifyOnlyFile(testCase, folder, expected)
    listing = dir(folder);
    names = string({listing.name});
    names = names(names ~= "." & names ~= "..");
    testCase.verifyEqual(names, expected, 'The report wrote something besides its output file.');
end

function state = globalState()
    stream = RandStream.getGlobalStream();
    state = struct('Stream', stream, 'State', stream.State, 'Warnings', warning(), ...
        'Figures', findall(groot, 'Type', 'figure'));
end

function verifyStateUnchanged(testCase, before)
    stream = RandStream.getGlobalStream();
    testCase.verifyTrue(stream == before.Stream, 'The global random stream was replaced.');
    testCase.verifyEqual(stream.State, before.State, 'The global random stream was used.');
    after = warning();
    identifiers = union(string({before.Warnings.identifier}), string({after.identifier}));
    for identifier = reshape(identifiers, 1, [])
        testCase.verifyEqual(warningState(after, identifier), warningState(before.Warnings, identifier), ...
            "The state of warning " + identifier + " changed.");
    end
    testCase.verifyEmpty(setdiff(findall(groot, 'Type', 'figure'), before.Figures), ...
        'The report left figures open.');
end

function state = warningState(list, identifier)
    % "on" or "off" for IDENTIFIER in a warning() state list. A warning that
    % was switched off and restored stays in the list, so the lists
    % themselves can differ while every state is the same.
    names = string({list.identifier});
    hit = find(names == identifier, 1, 'last');
    if isempty(hit)
        hit = find(names == "all", 1);
    end
    state = string(list(hit).state);
end

function [rmse, bias, r2] = errorsOf(c, d)
    % RMSE, bias and R² of the model on D, computed here from predict.
    if c.UseMatrix
        predicted = double(predict(c.Model, d.X));
    else
        predicted = double(predict(c.Model, d));
    end
    predicted = predicted(:, min(c.Response, size(predicted, 2)));
    reference = d.Y(:, c.Response);
    difference = predicted - reference;
    rmse = sqrt(mean(difference .^ 2));
    bias = mean(difference);
    r2 = 1 - sum(difference .^ 2) / sum((reference - mean(reference)) .^ 2);
end

function accuracy = accuracyOf(c, d)
    % Share of the samples with a true class that the model predicts
    % correctly; NaN when no sample has one.
    accuracy = NaN;
    if ~ismember('Class', d.Samples.Properties.VariableNames)
        return
    end
    raw = d.Samples.Class;
    truth = string(raw);
    labelled = ~ismissing(raw);
    if ~any(labelled)
        return
    end
    predicted = reshape(string(predict(c.Model, d.X)), [], 1);
    predicted(ismissing(predicted)) = "";
    accuracy = mean(predicted(labelled) == truth(labelled));
end

function fragment = tile(value)
    % The HTML of a metric tile showing VALUE, as the report formats numbers.
    if value == round(value)
        shown = string(sprintf('%d', value));
    else
        shown = string(sprintf('%.4g', value));
    end
    fragment = "<div class=""pw-value"">" + shown + "</div>";
end

function shown = visibleText(html)
    % The text a reader sees: no style sheet, no tags (which hold the
    % embedded base64 images and CSV links).
    shown = regexprep(html, '<style>.*?</style>', ' ');
    shown = regexprep(shown, '<[^>]*>', ' ');
    shown = regexprep(shown, '\s+', ' ');
end

function content = readText(file)
    % The file as text, decoded as UTF-8.
    fid = fopen(file, 'r');
    closer = onCleanup(@() fclose(fid));
    bytes = fread(fid, Inf, '*uint8').';
    content = string(native2unicode(bytes, 'UTF-8'));
end

function exportForReview(wanted, htmlFile, name)
    % Copy the self-contained report for visual review when CI asks for it.
    ciProfile = reviewProfile();
    if ~wanted || strlength(ciProfile) == 0
        return
    end
    root = fileparts(fileparts(mfilename('fullpath')));
    folder = fullfile(root, 'artifacts', 'ci', ciProfile, 'reports');
    if ~isfolder(folder)
        mkdir(folder);
    end
    copyfile(htmlFile, fullfile(folder, name + ".html"));
end

function folder = temporaryFolder(testCase)
    fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
    folder = string(fixture.Folder);
end

function block = findBlock(r, sectionTitle, kind)
    % First block of KIND in the section titled SECTIONTITLE.
    section = r.Sections([r.Sections.Title] == sectionTitle);
    block = [];
    for k = 1:numel(section.Blocks)
        if section.Blocks{k}.Kind == kind
            block = section.Blocks{k};
            return
        end
    end
end

function content = sectionText(r, sectionTitle)
    % All text blocks of a section, joined by newlines.
    section = r.Sections([r.Sections.Title] == sectionTitle);
    parts = strings(0, 1);
    for k = 1:numel(section.Blocks)
        if section.Blocks{k}.Kind == "text"
            parts = [parts; reshape(string(section.Blocks{k}.Text), [], 1)]; %#ok<AGROW>
        end
    end
    content = strjoin(reshape(parts, 1, []), newline);
end

function h = raise(identifier, message)
    % A block that fails: it has an output, as addPlot calls h = draw().
    h = [];
    error(identifier, '%s', message);
end
