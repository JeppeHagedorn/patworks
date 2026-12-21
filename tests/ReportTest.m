classdef ReportTest < matlab.unittest.TestCase
    %ReportTest - patworks.report: the Report builder, its output formats and
    %   the one-call calibration and classification reports

    properties
        Cal          % beer calibration SpectralData
        Test         % beer test SpectralData
        Model        % fitted Pipeline: SNV + PLS (4 LV)
        Template     % the same pipeline, unfitted
        Splits       % 5 CV splits of the calibration set
        CV           % crossValidate result of Template on Splits
    end

    methods (TestClassSetup)
        function setup(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            d = patworks.datasets.load("beer");
            testCase.Cal = d.role("calibration");
            testCase.Test = d.role("test");
            testCase.Template = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=4)});
            testCase.Model = fit(testCase.Template, testCase.Cal);
            testCase.Splits = patworks.modelSelection.makeSplits(testCase.Cal.NumSamples, NumFolds=5);
            testCase.CV = patworks.modelSelection.crossValidate(testCase.Template, ...
                testCase.Cal.X, testCase.Cal.Y, Splits=testCase.Splits, NJobs=1);
        end
    end

    methods (TestMethodSetup)
        function closeFigures(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
        end
    end

    methods (Test)
        % ------------------------------------------------------------ builder
        function builderWritesOneSelfContainedHtml(testCase)
            folder = testCase.temporaryFolder();
            r = smallReport();
            file = fullfile(folder, "report.html");
            files = r.save(file);
            testCase.verifyEqual(files.HTMLFile, file);
            testCase.verifyEqual(files.JSONFile, "");
            html = string(fileread(file));

            % Self-contained: every src/href is embedded data or an anchor.
            external = regexp(html, '(?:src|href)="(?!data:|#)[^"]*"', 'match');
            testCase.verifyEmpty(external);
            testCase.verifyFalse(contains(html, "<link"));
            testCase.verifyTrue(contains(html, "<style>"));
            images = regexp(html, '<img src="data:image/png;base64,([A-Za-z0-9+/=]+)"', 'tokens');
            testCase.verifyNumElements(images, 1);
            bytes = matlab.net.base64decode(images{1}{1});
            testCase.verifyEqual(double(bytes(1:8)), [137 80 78 71 13 10 26 10], 'Not a PNG.');

            % The table of contents lists every section, in order, with its anchor.
            nav = extractBetween(html, "<nav class=""pw-toc"">", "</nav>");
            entries = regexp(nav, '<a href="#section-(\d+)">([^<]*)</a>', 'tokens');
            testCase.verifyNumElements(entries, numel(r.Sections));
            for k = 1:numel(r.Sections)
                testCase.verifyEqual(string(entries{k}{1}), string(k));
                testCase.verifyEqual(string(entries{k}{2}), r.Sections(k).Title);
                testCase.verifyTrue(contains(html, "<section id=""section-" + k + """>"));
            end

            % Markdown-light text, metrics card, key values and table.
            testCase.verifyTrue(contains(html, "<strong>bold</strong>"));
            testCase.verifyTrue(contains(html, "<code>x &lt; 1</code>"));
            testCase.verifyTrue(contains(html, "<li>first item</li>"));
            testCase.verifyTrue(contains(html, "<div class=""pw-name"">R²</div>"));
            testCase.verifyTrue(contains(html, "<th>Owner</th><td>QC lab</td>"));
            testCase.verifyTrue(contains(html, "<td>beta</td>"));
            testCase.verifyTrue(contains(html, "Showing 2 of 3 rows."));
            testCase.verifyTrue(contains(html, "data:text/csv;base64,"));
        end

        function folderTargetWritesIndexEvidenceAndFigures(testCase)
            folder = fullfile(testCase.temporaryFolder(), "report");
            r = patworks.report.Report("Folder test");
            r.addSection("Prediction");
            h = patworks.plot.predicted(testCase.Model, testCase.Cal, testCase.Test, Visible="off");
            r.addFigure(h, Caption="Predicted", Close=true);
            testCase.verifyFalse(isgraphics(h.Figure), 'Close=true leaves the figure open.');
            r.addTable(h.Info.Metrics, Caption="Metrics");
            files = r.save(folder);

            testCase.verifyTrue(isfile(fullfile(folder, "index.html")));
            testCase.verifyTrue(isfile(fullfile(folder, "report.json")));
            testCase.verifyTrue(isfile(fullfile(folder, "figures", "figure-01.png")));
            testCase.verifyTrue(isfile(fullfile(folder, "evidence", "figure-01-data.csv")));
            testCase.verifyTrue(isfile(fullfile(folder, "evidence", "table-01.csv")));
            testCase.verifyEqual(numel(files.FigureFiles), 1);
            testCase.verifyEqual(numel(files.EvidenceFiles), 2);
            html = string(fileread(fullfile(folder, "index.html")));
            testCase.verifyTrue(contains(html, "src=""figures/figure-01.png"""));
            testCase.verifyTrue(contains(html, "href=""evidence/table-01.csv"""));

            % The plotted data is the Plot's Data table.
            plotted = readtable(fullfile(folder, "evidence", "figure-01-data.csv"), TextType="string");
            testCase.verifyEqual(plotted.Predicted, h.Data.Predicted, RelTol=1e-12);
            testCase.verifyEqual(plotted.Reference, h.Data.Reference, RelTol=1e-12);
        end

        function saveRefusesToOverwrite(testCase)
            folder = testCase.temporaryFolder();
            r = smallReport();
            file = fullfile(folder, "report.html");
            r.save(file);
            testCase.verifyError(@() r.save(file), "patworks:report:Exists");
            testCase.verifyError(@() r.save(fullfile(folder, "report.json"), Format=["json" "html"]), ...
                "patworks:report:Exists");
            files = r.save(file, Overwrite=true);
            testCase.verifyTrue(isfile(files.HTMLFile));

            % A folder target must be new or empty.
            nonEmpty = fullfile(folder, "taken");
            mkdir(nonEmpty);
            writelines("keep me", fullfile(nonEmpty, "notes.txt"));
            testCase.verifyError(@() r.save(nonEmpty), "patworks:report:Exists");
            testCase.verifyTrue(startsWith(string(fileread(fullfile(nonEmpty, "notes.txt"))), "keep me"));
            testCase.verifyError(@() r.save(fullfile(folder, "report.txt")), "patworks:report:Format");
        end

        function jsonRoundTrips(testCase)
            folder = testCase.temporaryFolder();
            r = smallReport();
            files = r.save(fullfile(folder, "summary.json"));
            s = jsondecode(fileread(files.JSONFile));
            testCase.verifyEqual(string(s.Title), r.Title);
            testCase.verifyEqual(string(s.Subtitle), r.Subtitle);
            testCase.verifyEqual(string(s.Author), r.Author);
            testCase.verifyEqual(string({s.Sections.Title}), [r.Sections.Title]);
            testCase.verifyEqual([s.Sections.Level], [r.Sections.Level]);
            second = s.Sections(2);
            testCase.verifyEqual(second.Metrics.Values.RMSE, 0.25);
            testCase.verifyEqual(second.Metrics.Values.R2, 0.875);
            testCase.verifyEqual(string({second.KeyValues.Items.Name}), ["Owner" "Batches"]);
            testCase.verifyEqual(string({second.KeyValues.Items.Value}), ["QC lab" "3"]);
            testCase.verifyEqual(second.Tables.NumRows, 3);
            testCase.verifyEqual(string(s.Sections(1).Figures.Caption), "A line");
            testCase.verifyEqual(s, jsondecode(jsonencode(r.toStruct())), ...
                'The saved JSON differs from toStruct.');
        end

        function markdownWritesPngsNextToIt(testCase)
            folder = testCase.temporaryFolder();
            r = smallReport();
            files = r.save(fullfile(folder, "notes.md"));
            testCase.verifyTrue(isfile(fullfile(folder, "notes-figure-01.png")));
            md = string(fileread(files.MarkdownFile));
            testCase.verifyTrue(contains(md, "# Builder test"));
            testCase.verifyTrue(contains(md, "](notes-figure-01.png)"));
            testCase.verifyTrue(contains(md, "| Index | Label |"));
        end

        function pdfIsProduced(testCase)
            folder = testCase.temporaryFolder();
            r = smallReport();
            files = r.save(fullfile(folder, "figures.pdf"), PDFMode="figures");
            testCase.verifyEqual(files.PDFMode, "figures");
            info = dir(files.PDFFile);
            testCase.verifyGreaterThan(info.bytes, 1000);
            % "auto" uses MATLAB Report Generator when present, else figures only.
            files = r.save(fullfile(folder, "auto.pdf"));
            testCase.verifyTrue(isfile(files.PDFFile));
            testCase.verifyTrue(ismember(files.PDFMode, ["full" "figures"]));
        end

        function builderValidatesInput(testCase)
            r = patworks.report.Report();
            testCase.verifyError(@() r.addText("orphan"), "patworks:report:NoSection");
            r.addSection("One");
            testCase.verifyError(@() r.addFigure(42), "patworks:report:Figure");
            testCase.verifyError(@() r.addKeyValue(["a" "b"], "1"), "patworks:report:KeyValue");
            testCase.verifyError(@() r.addMetrics(struct('A', 1), Labels=["x" "y"]), ...
                "patworks:report:Metrics");
        end

        % -------------------------------------------------------- calibration
        function calibrationReportMatchesItsEvidence(testCase)
            folder = fullfile(testCase.temporaryFolder(), "beer");
            before = findall(groot, 'Type', 'figure');
            [r, files] = patworks.report.calibration(testCase.Model, testCase.Cal, testCase.Test, ...
                CrossValidation=testCase.CV, OutputFolder=folder, Resolution=60, ...
                Notes="Synthetic **note**.");
            testCase.verifyEmpty(setdiff(findall(groot, 'Type', 'figure'), before), ...
                'The report left figures open.');

            titles = [r.Sections.Title];
            testCase.verifyEqual(titles, ["Summary" "Data" "Pipeline" "Preprocessing" ...
                "Performance" "Diagnostics" "Interpretation" "Provenance"]);
            html = string(fileread(files.HTMLFile));
            testCase.verifyEqual(count(html, "<p class=""pw-note"">How to read"), numel(titles));
            testCase.verifyFalse(contains(html, "Not shown ("), 'A plot of the PLS report failed.');
            testCase.verifyTrue(contains(html, "Synthetic <strong>note</strong>."));

            % Summary metrics in the JSON equal predictionMetrics on the same predictions.
            s = jsondecode(fileread(files.JSONFile));
            card = s.Sections(1).Metrics(1).Values;
            cal = testCase.Cal;
            test = testCase.Test;
            calibrationStats = patworks.regression.internal.predictionMetrics(cal.Y, ...
                predict(testCase.Model, cal.X));
            cvStats = patworks.regression.internal.predictionMetrics(cal.Y, testCase.CV.OutOfFoldPredictions);
            testStats = patworks.regression.internal.predictionMetrics(test.Y, predict(testCase.Model, test.X));
            testCase.verifyEqual(card.NumCalibration, cal.NumSamples);
            testCase.verifyEqual(card.NumTest, test.NumSamples);
            testCase.verifyEqual(card.RMSEC, calibrationStats.RMSE, RelTol=1e-10);
            testCase.verifyEqual(card.RMSECV, cvStats.RMSE, RelTol=1e-10);
            testCase.verifyEqual(card.RMSEP, testStats.RMSE, RelTol=1e-10);
            testCase.verifyEqual(card.SEP, testStats.SEP, RelTol=1e-10);
            testCase.verifyEqual(card.Bias, testStats.Bias, AbsTol=1e-10);
            testCase.verifyEqual(card.Slope, testStats.Slope, RelTol=1e-10);
            testCase.verifyEqual(card.Syx, testStats.Syx, RelTol=1e-10);
            testCase.verifyEqual(card.R2, testStats.R2, RelTol=1e-10);

            % The flagged-samples table matches outlierMap on each set with
            % limits from the calibration set.
            block = findBlock(r, "Diagnostics", "table");
            flagged = block.Table;
            sets = {cal, test};
            names = ["calibration" "test"];
            for k = 1:2
                m = patworks.plot.outlierMap(testCase.Model, sets{k}, Calibration=cal, Visible="off");
                expected = m.Data(m.Data.Quadrant ~= "regular", :);
                got = flagged(flagged.Set == names(k), :);
                testCase.verifyEqual(got.SampleID, expected.SampleID);
                testCase.verifyEqual(got.T2, expected.T2, RelTol=1e-10);
                testCase.verifyEqual(got.Q, expected.Q, RelTol=1e-10);
                testCase.verifyEqual(got.Quadrant, expected.Quadrant);
            end

            % Folder evidence: one PNG per figure and the metrics table as CSV.
            numFigures = numel(dir(fullfile(folder, "figures", "*.png")));
            testCase.verifyEqual(numFigures, numel(files.FigureFiles));
            testCase.verifyGreaterThanOrEqual(numFigures, 10);
            testCase.verifyEqual(r.Provenance.ModelRefitted, false);
        end

        function calibrationComputesCrossValidationFromTemplate(testCase)
            r = patworks.report.calibration(testCase.Model, testCase.Cal, [], ...
                Splits=testCase.Splits, Template=testCase.Template, Sections="summary", Resolution=60);
            testCase.verifyEqual([r.Sections.Title], "Summary");
            block = findBlock(r, "Summary", "metrics");
            card = block.Values;
            cv = patworks.modelSelection.crossValidate(testCase.Template, testCase.Cal.X, ...
                testCase.Cal.Y, Splits=testCase.Splits, NJobs=1, Seed=2300);
            expected = patworks.metrics.rmse(testCase.Cal.Y, cv.OutOfFoldPredictions);
            testCase.verifyEqual(card.RMSECV, expected, RelTol=1e-10);
            testCase.verifyFalse(isfield(card, 'RMSEP'));
            testCase.verifyTrue(contains(r.Provenance.CrossValidation, "Template"));
        end

        function calibrationValidatesInputs(testCase)
            cal = testCase.Cal;
            testCase.verifyError(@() patworks.report.calibration(testCase.Model, cal, [], ...
                Splits=testCase.Splits), "patworks:report:NeedTemplate");
            testCase.verifyError(@() patworks.report.calibration(testCase.Template, cal), ...
                "patworks:report:NotFitted");
            testCase.verifyError(@() patworks.report.calibration(testCase.Model, cal, [], ...
                Response="nothing"), "patworks:report:NoResponse");
            classes = repmat(["low"; "high"], cal.NumSamples / 2, 1);
            classifier = fit(patworks.classification.PLSDA(NumComponents=2), cal.X, classes);
            testCase.verifyError(@() patworks.report.calibration(classifier, cal), ...
                "patworks:report:NotRegression");
        end

        % ----------------------------------------------------- classification
        function classificationReportOnIris(testCase)
            d = patworks.datasets.load("iris");
            cal = d.rows(1:2:150);
            test = d.rows(2:2:150);
            model = fit(patworks.classification.PLSDA(NumComponents=3), cal.X, cal.Samples.Class);
            before = findall(groot, 'Type', 'figure');
            r = patworks.report.classification(model, cal, test, Resolution=60);
            testCase.verifyEmpty(setdiff(findall(groot, 'Type', 'figure'), before));
            testCase.verifyEqual([r.Sections.Title], ["Summary" "Data" "Performance" ...
                "Class distances" "Scores" "Misclassified samples" "Provenance"]);

            % Per-class sensitivity and precision of the test set, computed independently.
            block = findBlock(r, "Performance", "metrics");
            perClass = block.Table;
            predicted = string(predict(model, test.X));
            truth = string(test.Samples.Class);
            testRows = perClass(perClass.Set == "test", :);
            for k = 1:height(testRows)
                c = testRows.Class(k);
                testCase.verifyEqual(testRows.Sensitivity(k), mean(predicted(truth == c) == c), AbsTol=1e-12);
                testCase.verifyEqual(testRows.Precision(k), mean(truth(predicted == c) == c), AbsTol=1e-12);
                testCase.verifyEqual(testRows.Specificity(k), mean(predicted(truth ~= c) ~= c), AbsTol=1e-12);
            end
            block = findBlock(r, "Misclassified samples", "table");
            wrong = block.Table;
            testCase.verifyEqual(nnz(wrong.Set == "test"), nnz(predicted ~= truth));
        end

        function classificationReportKeepsClassesAbsentFromTheTestSet(testCase)
            % A test set of one class, all predicted as it: the other model
            % classes are an empty set difference that must still stack.
            % They stay in the per-class table with N = 0 and an undefined
            % (NaN) sensitivity, distinct from a class that is never found (0).
            d = patworks.datasets.load("iris");
            cal = d.rows(1:2:150);
            candidates = d.rows(2:2:150);
            model = fit(patworks.classification.PLSDA(NumComponents=3), cal.X, cal.Samples.Class);
            predicted = string(predict(model, candidates.X));
            truth = string(candidates.Samples.Class);
            only = truth == "setosa" & predicted == "setosa";
            testCase.assertGreaterThan(nnz(only), 0);
            test = candidates.rows(only);
            r = patworks.report.classification(model, cal, test, Resolution=60, ...
                Sections=["summary" "performance"]);
            block = findBlock(r, "Performance", "metrics");
            testRows = block.Table(block.Table.Set == "test", :);
            testCase.verifyEqual(testRows.Class, ["setosa"; "versicolor"; "virginica"]);
            testCase.verifyEqual(testRows.N, [nnz(only); 0; 0]);
            testCase.verifyEqual(testRows.Sensitivity(1), 1);
            testCase.verifyTrue(all(isnan(testRows.Sensitivity(2:3))), ...
                'A class without test samples has an undefined sensitivity.');
            testCase.verifyEqual(testRows.Specificity(2:3), [1; 1]);

            % The same spectra labelled versicolor: versicolor is present and
            % never found (sensitivity 0); virginica stays undefined.
            samples = test.Samples;
            samples.Class = repmat("versicolor", height(samples), 1);
            relabelled = patworks.SpectralData(test.X, Axis=test.Axis, Samples=samples);
            r = patworks.report.classification(model, cal, relabelled, Resolution=60, ...
                Sections=["summary" "performance"]);
            block = findBlock(r, "Performance", "metrics");
            testRows = block.Table(block.Table.Set == "test", :);
            testCase.verifyEqual(testRows.N, [0; nnz(only); 0]);
            testCase.verifyEqual(testRows.Sensitivity(2), 0);
            testCase.verifyTrue(isnan(testRows.Sensitivity(1)) && isnan(testRows.Sensitivity(3)));
            testCase.verifyEqual(testRows.Precision(1), 0);
        end
    end

    methods (Access = private)
        function folder = temporaryFolder(testCase)
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            folder = string(fixture.Folder);
        end
    end
end

function r = smallReport()
    % Two sections with every kind of content and one small figure.
    r = patworks.report.Report("Builder test", Subtitle="Every block once", Author="Tester");
    r.addSection("Text and figure");
    r.addText(["A paragraph with **bold** and `x < 1`."; ""; "- first item"; "- second item"]);
    fig = figure(Visible="off");
    plot(axes(fig), 1:3, [2 1 3]);
    r.addFigure(fig, Caption="A line", Width=50, Close=true);
    r.addSection("Numbers", 2);
    r.addMetrics(struct('RMSE', 0.25, 'R2', 0.875), Caption="Card");
    r.addKeyValue(["Owner" "Batches"], {"QC lab", 3});
    r.addTable(table((1:3).', ["alpha"; "beta"; "gamma"], 'VariableNames', {'Index', 'Label'}), ...
        Caption="Three rows", MaxRows=2);
end

function block = findBlock(r, sectionTitle, kind)
    % First block of KIND in the section titled SECTIONTITLE.
    section = r.Sections([r.Sections.Title] == sectionTitle);
    for k = 1:numel(section.Blocks)
        if section.Blocks{k}.Kind == kind
            block = section.Blocks{k};
            return
        end
    end
    error('ReportTest:NoBlock', 'No %s block in section %s.', kind, sectionTitle);
end
