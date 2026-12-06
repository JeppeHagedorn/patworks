classdef ReportReviewFixesTest < matlab.unittest.TestCase
    %ReportReviewFixesTest - patworks.report fixes from the plot/report review
    %   Responses matched by name, the T²/Q test flag against chance, skipped
    %   checks explained, figures captured once, clean folder overwrite,
    %   plot bugs not hidden, unlabelled classes left out, Markdown escaped.

    properties
        Data     % two responses (API, Moisture), Role calibration/test
        PLS2     % MeanCenter + PLS(2) fitted on both responses
        PLS1     % the same fitted on API only (matrix input)
    end

    methods (TestClassSetup)
        function setup(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.Data = PlotApiReviewFixesTest.twoResponses();
            cal = testCase.Data.role("calibration");
            template = patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                patworks.regression.PLS(NumComponents=2)});
            testCase.PLS2 = fit(template, cal);
            testCase.PLS1 = fit(template, cal.X, cal.Y(:, 1));
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Test)
        % ------------------------------------------------------------- C5
        function testResponsesAreMatchedByName(testCase)
            cal = testCase.Data.role("calibration");
            test = testCase.Data.role("test");
            swapped = patworks.SpectralData(test.X, Axis=test.Axis, Y=test.Y(:, [2 1]), ...
                ResponseNames=["Moisture", "API"], Samples=test.Samples);
            r = patworks.report.calibration(testCase.PLS2, cal, swapped, Response="API", ...
                Sections=["summary", "performance"]);
            block = findBlock(r, "Performance", "metrics");
            metrics = block.Table;
            P = predict(testCase.PLS2, test);
            row = metrics(metrics.Set == "test", :);
            testCase.verifyEqual(row.RMSE, sqrt(mean((P(:, 1) - test.Y(:, 1)).^2)), RelTol=1e-10);
        end

        function aMissingTestResponseIsExplained(testCase)
            cal = testCase.Data.role("calibration");
            test = testCase.Data.role("test");
            moistureOnly = patworks.SpectralData(test.X, Axis=test.Axis, Y=test.Y(:, 2), ...
                ResponseNames="Moisture", Samples=test.Samples);
            r = patworks.report.calibration(testCase.PLS2, cal, moistureOnly, Response="API", ...
                Sections=["summary", "data"]);
            summary = sectionText(r, "Summary");
            testCase.verifyTrue(contains(summary, "RMSEP and the test-set checks are not reported"));
            testCase.verifyTrue(contains(summary, "no response named ""API"""));
            testCase.verifyTrue(contains(sectionText(r, "Data"), "No test reference values"));
            card = findBlock(r, "Summary", "metrics");
            testCase.verifyFalse(isfield(card.Values, 'RMSEP'));
        end

        % ------------------------------------------------------------- C1
        function reportRefusesAModelOfAnotherResponse(testCase)
            cal = testCase.Data.role("calibration");
            testCase.verifyError(@() patworks.report.calibration(testCase.PLS1, cal, [], ...
                Response="Moisture", Sections="summary"), 'patworks:plot:ResponseMismatch');
        end

        % ------------------------------------------------------------- M1
        function testFlagComparesWithTheChanceCount(testCase)
            cal = testCase.Data.role("calibration");
            test = testCase.Data.role("test");
            r = patworks.report.calibration(testCase.PLS2, cal, test, Sections="summary");
            stats = patworks.plot.internal.bOutlierStats(testCase.PLS2, test, cal);
            k = nnz(stats.T2 > stats.T2Limit | stats.Q > stats.QLimit);
            n = test.NumSamples;
            p = 1 - 0.95^2;
            tail = 1;
            if k > 0
                tail = sum(arrayfun(@(j) nchoosek(n, j) * p^j * (1 - p)^(n - j), k:n));
            end
            lines = splitlines(sectionText(r, "Summary"));
            bullet = lines(contains(lines, "test samples") & contains(lines, "T² or Q limits"));
            testCase.verifyNumElements(bullet, 1);
            testCase.verifyTrue(startsWith(erase(bullet, "**Flag:** "), "- " + k + " of " + n + " test samples"));
            testCase.verifyEqual(startsWith(bullet, "- **Flag:**"), tail < 0.01);
            % The probability of "k or more" is given only when k > 0.
            testCase.verifyEqual(contains(bullet, "binomial"), k > 0);
            testCase.verifyTrue(contains(bullet, "9.75 %"));
        end

        % ------------------------------------------------------------- M11
        function skippedChecksSayWhy(testCase)
            cal = testCase.Data.role("calibration");
            test = testCase.Data.role("test");
            two = test.rows(1:2);
            r = patworks.report.calibration(testCase.PLS2, cal, two, Sections="summary");
            testCase.verifyTrue(contains(sectionText(r, "Summary"), ...
                "not checked on the test set: it has only 2 samples"));
        end

        % ------------------------------------------------------------- M7
        function figuresAreCapturedOnceAtAdd(testCase)
            r = patworks.report.Report("Capture");
            r.addSection("Figures");
            fig = figure(Visible="off");
            ax = axes(fig);
            plot(ax, 1:3, [1 2 3]);
            r.addFigure(fig, Caption="first");
            cla(ax);
            plot(ax, 1:3, [3 1 2], 'LineWidth', 6);
            r.addFigure(fig, Caption="second");
            cla(ax);   % edited after both adds: must not reach the report
            folder = fullfile(temporaryFolder(testCase), "out");
            r.save(folder);
            first = readBytes(fullfile(folder, "figures", "figure-01.png"));
            second = readBytes(fullfile(folder, "figures", "figure-02.png"));
            testCase.verifyNotEqual(first, second, 'The first figure was re-exported at save.');
            testCase.verifyEqual(first, r.Sections(1).Blocks{1}.PNG);
            testCase.verifyEqual(second, r.Sections(1).Blocks{2}.PNG);
            testCase.verifyTrue(isgraphics(fig), 'Close=false must leave the figure open.');
        end

        % ------------------------------------------------------------- M8
        function folderOverwriteLeavesNoStaleFiles(testCase)
            parent = temporaryFolder(testCase);
            folder = fullfile(parent, "out");
            big = patworks.report.Report("Two figures");
            big.addSection("Figures");
            for k = 1:2
                fig = figure(Visible="off");
                plot(axes(fig), 1:3, k * [1 2 3]);
                big.addFigure(fig, Close=true);
            end
            big.save(folder);
            testCase.verifyTrue(isfile(fullfile(folder, "figures", "figure-02.png")));
            small = patworks.report.Report("One figure");
            small.addSection("Figures");
            fig = figure(Visible="off");
            plot(axes(fig), 1:3, [3 2 1]);
            small.addFigure(fig, Close=true);
            files = small.save(folder, Overwrite=true);
            testCase.verifyTrue(isfile(fullfile(folder, "figures", "figure-01.png")));
            testCase.verifyFalse(isfile(fullfile(folder, "figures", "figure-02.png")), ...
                'A figure of the older report was left behind.');
            testCase.verifyTrue(contains(string(fileread(files.HTMLFile)), "One figure"));
            listing = dir(parent);
            testCase.verifyEqual(sort(string({listing.name})), [".", "..", "out"], ...
                'A staging or backup folder was left next to the report.');
            inside = dir(fullfile(folder, "**", "*.partial"));
            testCase.verifyEmpty(inside);
        end

        % ------------------------------------------------------------- M9
        function plotBugsAreNotHidden(testCase)
            % Changed with the report hardening: one failing figure must not
            % stop a report, so tryPlot no longer rethrows. A defect stays
            % visible instead: the reason names the error identifier, the
            % item is recorded as not expected, and the report functions
            % warn (patworks:report:BlockFailed).
            [h, message, identifier, expected] = patworks.report.internal.tryPlot( ...
                @() raiseFromPlot('patworks:plot:SomeBug', 'index out of range'));
            testCase.verifyEmpty(h);
            testCase.verifyEqual(identifier, "patworks:plot:SomeBug");
            testCase.verifyFalse(expected);
            testCase.verifyTrue(contains(message, "patworks:plot:SomeBug"));
            testCase.verifyTrue(contains(message, "index out of range"));
            outOfRange = @() subsref(1:2, substruct('()', {3}));
            [h, message, identifier, expected] = patworks.report.internal.tryPlot(outOfRange);
            testCase.verifyEmpty(h);
            testCase.verifyEqual(identifier, "MATLAB:badsubscript");
            testCase.verifyFalse(expected);
            testCase.verifyTrue(contains(message, "MATLAB:badsubscript"));
            [h, message, identifier, expected] = patworks.report.internal.tryPlot( ...
                @() raiseFromPlot('patworks:plot:NoScores', 'The model has no scores.'));
            testCase.verifyEmpty(h);
            testCase.verifyEqual(message, "The model has no scores.");
            testCase.verifyEqual(identifier, "patworks:plot:NoScores");
            testCase.verifyTrue(expected);
            [~, ids] = patworks.report.internal.notApplicable(MException('a:b', 'c'));
            testCase.verifyTrue(all(startsWith(ids, "patworks:")));
        end

        % ------------------------------------------------------------- M10
        function unlabelledSamplesAreLeftOutOfAccuracy(testCase)
            d = patworks.datasets.load("iris");
            cal = d.rows(1:2:150);
            test = d.rows(2:2:150);
            samples = test.Samples;
            samples.Class(1) = missing;   % <undefined>: no true class
            unlabelled = patworks.SpectralData(test.X, Axis=test.Axis, Samples=samples);
            model = fit(patworks.classification.PLSDA(NumComponents=3), cal.X, cal.Samples.Class);
            r = patworks.report.classification(model, cal, unlabelled, ...
                Sections=["summary", "misclassified"]);
            predicted = string(predict(model, test.X));
            truth = string(test.Samples.Class);
            card = findBlock(r, "Summary", "metrics");
            testCase.verifyEqual(card.Values.Accuracy_test, mean(predicted(2:end) == truth(2:end)), ...
                AbsTol=1e-12);
            testCase.verifyTrue(contains(sectionText(r, "Summary"), ...
                "1 of 75 test samples has no true class and is left out"));
            wrong = findBlock(r, "Misclassified samples", "table");
            testCase.verifyFalse(any(wrong.Table.SampleID == string(test.SampleID(1)) & ...
                wrong.Table.Set == "test"));
        end

        % ---------------------------------------------------------- minor
        function markdownIsEscaped(testCase)
            r = patworks.report.Report("Batch_7 *draft*");
            r.addSection("A [link]");
            r.addTable(table(["a|b"; "two" + newline + "lines"], 'VariableNames', {'Note'}), ...
                Caption="x_y");
            files = r.save(fullfile(temporaryFolder(testCase), "notes.md"));
            md = string(fileread(files.MarkdownFile));
            testCase.verifyTrue(contains(md, "# Batch\_7 \*draft\*"));
            testCase.verifyTrue(contains(md, "A \[link\]"));
            testCase.verifyTrue(contains(md, "| a\|b |"));
            testCase.verifyTrue(contains(md, "| two lines |"));
            testCase.verifyTrue(contains(md, "**x\_y**"));
        end
    end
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
    content = strjoin(parts, newline);
end

function bytes = readBytes(file)
    fid = fopen(file, 'r');
    closer = onCleanup(@() fclose(fid));
    bytes = fread(fid, Inf, '*uint8').';
end

function h = raiseFromPlot(id, message)
    % A plot function that fails: it has an output, as tryPlot calls h = draw().
    h = [];
    error(id, message);
end
