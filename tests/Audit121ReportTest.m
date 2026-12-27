classdef Audit121ReportTest < matlab.unittest.TestCase
    %Audit121ReportTest - Findings of the 1.2.0 audit in patworks.report and the validation plots
    %   Pooled cross-validation in the calibration report, an unused
    %   cross-validation result in the classification report, output targets,
    %   the wording of a probability just under its rule, and limit lines of
    %   the validation plots that lie beyond the data. Expected texts and
    %   numbers follow from hand-made folds, the file system and the binomial
    %   distribution.

    methods (TestClassSetup)
        function addRepository(testCase)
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
        % -------------------------------------------- pooled cross-validation
        function pooledCVKeepsTheFoldStatement(testCase)
            % Six batches of five rows. Rows 4 and 5 are B1, rows 6 and 7 B2:
            % the first split divides two batches, the second none.
            [cal, model] = batchCase();
            result = pooledResult(cal, {(4:7).', (11:15).'});
            r = patworks.report.calibration(model, cal, [], Sections="summary", CrossValidation=result);
            text = sectionText(r, "Summary");
            testCase.verifySubstring(text, ...
                "**Flag:** cross-validation split 2 of 6 groups between training and test (B1, B2)");
            testCase.verifySubstring(text, "Slope and bias are not checked: the cross-validation " + ...
                "result holds repeated or partial predictions");
            testCase.verifyFalse(contains(text, "they need a test set or cross-validation"));

            % Whole batches in every test set, one batch tested twice.
            result = pooledResult(cal, {(1:10).', (6:15).'});
            r = patworks.report.calibration(model, cal, [], Sections="summary", CrossValidation=result);
            text = sectionText(r, "Summary");
            testCase.verifySubstring(text, "Cross-validation kept every group in one fold (2 splits)");
            testCase.verifyFalse(contains(text, "**Flag:** cross-validation split"));

            % Without recorded folds the report says that it cannot tell.
            r = patworks.report.calibration(model, cal, [], Sections="summary", ...
                CrossValidation=rmfield(result, 'Splits'));
            testCase.verifySubstring(sectionText(r, "Summary"), ...
                "The cross-validation result does not record its folds");

            % With a test set, slope and bias are checked there.
            r = patworks.report.calibration(model, cal, cal.rows(1:3:30), Sections="summary", ...
                CrossValidation=result);
            text = sectionText(r, "Summary");
            testCase.verifySubstring(text, "slope of the test predictions");
            testCase.verifyFalse(contains(text, "Slope and bias are not checked"));
        end

        function ownCVNoteSurvivesAPooledDesign(testCase)
            [cal, model, template] = batchCase();
            splits = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5, NumRepeats=3);
            testCase.assertNumElements(splits, 15);
            r = patworks.report.calibration(model, cal, [], Sections="summary", ...
                Splits=splits, Template=template);
            note = string(r.Provenance.CrossValidation);
            testCase.verifySubstring(note, "computed for this report by crossValidate");
            testCase.verifySubstring(note, "(15 splits, Seed 2300). RMSECV and RPDCV use " + ...
                "90 pooled prediction pairs for 30 distinct calibration rows.");
        end

        % ------------------------------------------- unused cross-validation
        function calibrationSaysWhyCVIsNotUsed(testCase)
            % Neither one prediction per row nor pooled pairs: the summary
            % says so instead of leaving the result out without a word.
            [cal, model] = batchCase();
            reason = "Cross-validation supplied neither one prediction per row nor complete pooled pairs";
            r = patworks.report.calibration(model, cal, [], Sections="summary", ...
                CrossValidation=struct('OutOfFoldPredictions', []));
            testCase.verifySubstring(sectionText(r, "Summary"), reason);
            testCase.verifySubstring(string(r.Provenance.CrossValidation), reason);

            % Without a cross-validation result there is nothing to explain.
            r = patworks.report.calibration(model, cal, [], Sections="summary");
            testCase.verifyFalse(contains(sectionText(r, "Summary"), "Cross-validation supplied"));
        end

        function classificationSaysWhyCVIsNotUsed(testCase)
            d = patworks.datasets.load("iris");
            samples = table((1:150).', string(d.Samples.Class), repmat(["A"; "B"; "C"], 50, 1), ...
                'VariableNames', {'SampleID', 'Class', 'Batch'});
            d = patworks.SpectralData(d.X, Axis=d.Axis, Samples=samples);
            cal = d.rows(1:2:150);
            test = d.rows(2:2:150);
            model = fit(patworks.classification.PLSDA(NumComponents=3), cal.X, cal.Samples.Class);
            % One partial test set, which divides every batch.
            result = struct('OutOfFoldPredictions', [], 'Seed', 17, 'Splits', ...
                struct('TrainIndices', (31:75).', 'TestIndices', (1:30).'));
            sections = ["summary", "performance", "provenance"];
            r = patworks.report.classification(model, cal, [], CrossValidation=result, ...
                Sections=sections, Resolution=50);
            text = sectionText(r, "Summary");
            testCase.verifySubstring(text, "no single out-of-fold prediction per calibration sample");
            testCase.verifySubstring(text, "Accuracy is from the calibration set only: the supplied " + ...
                "cross-validation result is not used");
            testCase.verifyFalse(contains(text, "or cross-validation for an honest estimate"));
            testCase.verifyFalse(contains(text, "cross-validation split"));
            missingItem = r.NotShown(r.NotShown.Item == "Confusion matrix: cross-validation", :);
            testCase.assertEqual(height(missingItem), 1);
            testCase.verifyTrue(missingItem.Expected);
            testCase.verifyEqual(seedLine(r), "CrossValidation: Seed = 17 (result not used: no " + ...
                "out-of-fold prediction per sample)");

            % With a scored test set the note stays and the accuracy is honest.
            r = patworks.report.classification(model, cal, test, CrossValidation=result, ...
                Sections="summary", Resolution=50);
            text = sectionText(r, "Summary");
            testCase.verifySubstring(text, "so no cross-validated confusion matrix or accuracy is reported");
            testCase.verifyFalse(contains(text, "from the calibration set only"));

            % Without a cross-validation result nothing changes.
            r = patworks.report.classification(model, cal, [], Sections=sections, Resolution=50);
            text = sectionText(r, "Summary");
            testCase.verifySubstring(text, "or cross-validation for an honest estimate");
            testCase.verifyFalse(contains(text, "no single out-of-fold prediction"));
            testCase.verifyFalse(any(r.NotShown.Item == "Confusion matrix: cross-validation"));
        end

        % ---------------------------------------------------- output targets
        function outputFolderMayContainADot(testCase)
            [cal, model] = batchCase();
            root = temporaryFolder(testCase);
            build = @(varargin) patworks.report.calibration(model, cal, [], 'Sections', "summary", varargin{:});
            for name = ["beer-1.2.0", "out.html"]
                folder = fullfile(root, name);
                [~, files] = build('OutputFolder', folder);
                testCase.verifyTrue(isfile(fullfile(folder, "index.html")), name);
                testCase.verifyTrue(isfile(fullfile(folder, "report.json")), name);
                testCase.verifyTrue(isfile(files.HTMLFile), name);
            end
            [~, files] = build('OutputFolder', fullfile(root, "out.html"), 'Overwrite', true, 'Format', "json");
            testCase.verifyTrue(isfile(files.JSONFile));
            testCase.verifyFalse(isfile(fullfile(root, "out.html", "index.html")), ...
                'A replaced folder keeps nothing of the older report.');
        end

        function unusableTargetsAreRefusedBeforeTheReportIsBuilt(testCase)
            % The cross-validation result is invalid too: it raises
            % patworks:report:CrossValidation when the report gets that far.
            [cal, model] = batchCase();
            root = temporaryFolder(testCase);
            build = @(varargin) patworks.report.calibration(model, cal, [], 'Sections', "summary", ...
                'CrossValidation', struct(), varargin{:});
            testCase.verifyError(@() build('OutputFile', fullfile(root, "fine.html")), ...
                'patworks:report:CrossValidation');
            testCase.verifyError(@() build('OutputFile', fullfile(root, "report")), 'patworks:report:Format');
            testCase.verifyError(@() build('OutputFile', fullfile(root, "report.txt")), 'patworks:report:Format');

            taken = fullfile(root, "taken");
            mkdir(taken);
            writelines("keep me", fullfile(taken, "notes.txt"));
            testCase.verifyError(@() build('OutputFolder', taken), 'patworks:report:Exists');
            testCase.verifyError(@() build('OutputFolder', fullfile(taken, "notes.txt")), ...
                'patworks:report:Exists');

            writelines("old", fullfile(root, "r.html"));
            writelines("old", fullfile(root, "s.json"));
            testCase.verifyError(@() build('OutputFile', fullfile(root, "r.html")), 'patworks:report:Exists');
            testCase.verifyError(@() build('OutputFile', fullfile(root, "s.html"), ...
                'Format', ["html" "json"]), 'patworks:report:Exists');
            testCase.verifyFalse(isfile(fullfile(root, "s.html")));

            [~, files] = patworks.report.calibration(model, cal, [], Sections="summary", ...
                OutputFile=fullfile(root, "r.html"), Overwrite=true);
            testCase.verifySubstring(string(fileread(files.HTMLFile)), "Calibration report");

            % The classification report checks its target the same way.
            d = patworks.datasets.load("iris");
            classifier = fit(patworks.classification.PLSDA(NumComponents=2), d.X, d.Samples.Class);
            testCase.verifyError(@() patworks.report.classification(classifier, d, [], ...
                CrossValidation=struct(), OutputFile=fullfile(root, "report")), 'patworks:report:Format');
        end

        function targetKindDecidesBetweenFileAndFolder(testCase)
            root = temporaryFolder(testCase);
            r = patworks.report.Report("Targets");
            r.addSection("One");
            r.addText("Text.");
            dotted = fullfile(root, "beer-1.2.0");
            testCase.verifyError(@() r.save(dotted), 'patworks:report:Format');
            files = r.save(dotted, TargetKind="folder");
            testCase.verifyTrue(isfile(fullfile(dotted, "index.html")));
            testCase.verifyTrue(isfile(files.JSONFile));
            testCase.verifyError(@() r.save(dotted, TargetKind="folder"), 'patworks:report:Exists');
            testCase.verifyError(@() r.save(fullfile(root, "plain"), TargetKind="file"), 'patworks:report:Format');
            testCase.verifyError(@() r.save(fullfile(root, "x.txt")), 'patworks:report:Format');
            testCase.verifyError(@() r.save(""), 'patworks:report:Target');
            files = r.save(fullfile(root, "page.htm"), TargetKind="file", Format=["html" "json"]);
            testCase.verifyEqual(files.HTMLFile, fullfile(root, "page.htm"));
            testCase.verifyEqual(files.JSONFile, fullfile(root, "page.json"));
            testCase.verifyTrue(isfile(files.HTMLFile) && isfile(files.JSONFile));
            % A last part without extension is still a folder by itself.
            r.save(fullfile(root, "plain"));
            testCase.verifyTrue(isfile(fullfile(root, "plain", "index.html")));
        end

        % --------------------------------------------------------- the checks
        function tailJustUnderTheRuleIsNotPrintedAsTheRule(testCase)
            % P(X >= 6) for 20 samples at 1 - 0.95² each is 0.00998 (scipy:
            % binom.sf(5, 20, 0.0975) = 0.0099794146): below 0.01, and "0.01"
            % with two digits.
            tail = betainc(0.0975, 6, 15);
            testCase.assertEqual(tail, 0.0099794146, AbsTol=1e-9);
            testCase.assertEqual(sprintf('%.2g', tail), '0.01');

            [cal, model] = batchCase();
            map = patworks.plot.outlierMap(model, cal, Calibration=cal, Visible="off");
            distance = max(map.Data.T2 / map.Info.T2Limit, map.Data.Q / map.Info.QLimit);
            [distance, order] = sort(distance);
            testCase.assertLessThan(distance(20), 1);
            rows = order(1:20);
            X = cal.X(rows, :);
            X(15:20, 10) = X(15:20, 10) + 25;   % a spike the model does not know
            test = patworks.SpectralData(X, Y=cal.Y(rows, :), ResponseNames=cal.ResponseNames);
            r = patworks.report.calibration(model, cal, test, Sections="summary");
            text = sectionText(r, "Summary");
            testCase.verifySubstring(text, "**Flag:** 6 of 20 test samples are outside");
            testCase.verifySubstring(text, "6 or more has probability just under 0.01 (binomial; flag below 0.01)");
            testCase.verifyFalse(contains(text, "probability 0.01"));
        end

        % --------------------------------------------------- validation plots
        function performanceLimitsAreInView(testCase)
            % Errors within ±15 and SDs of about 1.4 to 12, limits far beyond.
            study = precisionStudy();
            settings = {'ErrorLimit', 40, 'ProjectedErrorLimit', 60, 'PrecisionLimit', 100, 'NumSimulations', 0};
            assessment = patworks.validation.assessMethodPerformance(study, settings{:});
            fig = patworks.validation.plotMethodPerformance(assessment, Visible="off");
            testCase.verifyLinesInView(fig, [-60 -40 0 40 60 100]);
            app = patworks.validation.methodPerformanceApp(study, 'Visible', "off", settings{:});
            testCase.addTeardown(@delete, app.Figure);
            testCase.verifyLinesInView(app.Figure, [-60 -40 0 40 60 100]);

            % Without limits the error axis stays automatic.
            assessment = patworks.validation.assessMethodPerformance(study, NumSimulations=0);
            fig = patworks.validation.plotMethodPerformance(assessment, Visible="off");
            zero = testCase.verifyLinesInView(fig, 0);
            testCase.verifyEqual(string(zero.Parent.YLimMode), "auto");
        end

        function challengeLimitIsInView(testCase)
            model = fit(patworks.regression.PLS(NumComponents=2), ...
                [1 2 3; 2 1 4; 3 3 2; 4 2 5], [1; 2; 3; 4]);
            for limit = [100 1e-3]   % above and below every response
                result = patworks.validation.challengeModel(model, [2 2 3; 3 2 4], "gain", ...
                    [-0.2 -0.1 0.1 0.2], Limit=limit);
                fig = patworks.validation.plotChallenge(result, Visible="off");
                line = testCase.verifyLinesInView(fig, limit);
                frame = line.Parent.YLim;
                testCase.verifyEqual(frame(1), 0);
                testCase.verifyGreaterThanOrEqual(frame(2), max(result.Summary.CriterionValue));
            end
        end

        function spectralPrecisionTargetIsInView(testCase)
            % The scan plan of the first channel: SD 3, floor sqrt(7).
            study = precisionStudy();
            X = [study.Result, 2 * study.Result + 7];
            design = table(study.Reference, study.Preparation, study.Day, study.Lab, ...
                'VariableNames', {'Material', 'Preparation', 'Day', 'Lab'});
            result = patworks.validation.assessSpectralPrecision(X, design, Model=[1; 0], ...
                TargetSD=100, NumSimulations=0);
            fig = patworks.validation.plotSpectralPrecision(result, Visible="off");
            testCase.verifyLinesInView(fig, [sqrt(7) 100]);
        end
    end

    methods (Access = private)
        function lines = verifyLinesInView(testCase, fig, expected)
            % The constant lines of FIG are at EXPECTED and inside their axes.
            drawnow
            lines = findall(fig, 'Type', 'constantline');
            % A window that is being laid out hides its axes for a moment,
            % and hidden axes report the limits -1 to 1.
            started = tic;
            while toc(started) < 20 && ~all(arrayfun(@(line) string(line.Parent.Visible) == "on", lines))
                pause(0.1)
            end
            testCase.assertTrue(all(arrayfun(@(line) string(line.Parent.Visible) == "on", lines)), ...
                'The axes are still hidden.');
            values = arrayfun(@(line) double(line.Value), lines);
            testCase.verifyEqual(sort(reshape(values, 1, [])), expected, AbsTol=1e-9);
            for k = 1:numel(lines)
                frame = lines(k).Parent.YLim;
                testCase.verifyTrue(values(k) > frame(1) && values(k) < frame(2), ...
                    sprintf('The line at %g is outside the axis from %g to %g.', values(k), frame));
            end
        end
    end
end

function [cal, model, template] = batchCase()
    % 30 spectra in six batches of five and a two-component PLS.
    stream = RandStream('mt19937ar', 'Seed', 121);
    channels = 1:20;
    y = 5 + 10 * rand(stream, 30, 1);
    interferent = rand(stream, 30, 1);
    X = 0.1 * y * exp(-((channels - 6) / 3).^2) + interferent * exp(-((channels - 14) / 4).^2) + ...
        0.01 * randn(stream, 30, 20);
    samples = table((1:30).', repelem("B" + string((1:6).'), 5), 'VariableNames', {'SampleID', 'Batch'});
    cal = patworks.SpectralData(X, Y=y + 0.05 * randn(stream, 30, 1), ResponseNames="Assay", ...
        Samples=samples);
    template = patworks.regression.PLS(NumComponents=2);
    model = fit(template, cal);
end

function result = pooledResult(cal, testRows)
    % A crossValidate result of a design that does not test every row once.
    everyRow = (1:cal.NumSamples).';
    splits = struct('TrainIndices', cell(1, numel(testRows)), 'TestIndices', cell(1, numel(testRows)));
    for k = 1:numel(testRows)
        splits(k).TestIndices = testRows{k};
        splits(k).TrainIndices = setdiff(everyRow, testRows{k});
    end
    index = vertcat(testRows{:});
    result = struct('OutOfFoldPredictions', [], 'PooledTruth', cal.Y(index, :), ...
        'PooledPredictions', cal.Y(index, :) + 0.1, 'PooledSampleIndices', index, 'Splits', splits);
end

function study = precisionStudy()
    % 2 scans x 2 preparations x 2 days x 2 laboratories at reference 50,
    % with effects of ±1, ±2, ±4 and ±8.
    [scan, preparation, day, lab] = ndgrid([-1; 1], [-1; 1], [-1; 1], [-1; 1]);
    result = 50 + scan(:) + 2 * preparation(:) + 4 * day(:) + 8 * lab(:);
    study = table(repmat(50, 16, 1), result, findgroups(lab(:), day(:), preparation(:)), ...
        findgroups(lab(:), day(:)), findgroups(lab(:)), ...
        'VariableNames', {'Reference', 'Result', 'Preparation', 'Day', 'Lab'});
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

function value = seedLine(r)
    % The "Random seeds" value of the provenance section.
    section = r.Sections([r.Sections.Title] == "Provenance");
    value = "";
    for k = 1:numel(section.Blocks)
        block = section.Blocks{k};
        if block.Kind == "keyvalue" && any(block.Names == "Random seeds")
            value = block.ValueText(block.Names == "Random seeds");
        end
    end
end

function folder = temporaryFolder(testCase)
    fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
    folder = string(fixture.Folder);
end
