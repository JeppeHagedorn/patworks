classdef SpectralDataOperationsTest < matlab.unittest.TestCase
    %SpectralDataOperationsTest - Indexing, stacking, joins, replicates,
    %   resampling, references, export, display and class labels of
    %   patworks.SpectralData, and classifiers that read their labels from it

    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        % ------------------------------------------------------------ indexing
        function parenthesesSelectRowsAndColumns(testCase)
            d = example();
            sub = d([5 2]);
            testCase.verifyClass(sub, 'patworks.SpectralData');
            testCase.verifyEqual(sub.X, d.X([5 2], :));
            testCase.verifyEqual(sub.Y, d.Y([5 2]));
            testCase.verifyEqual(sub.SampleID, ["S5"; "S2"]);
            both = d(logical([1 0 1 0 1 0]), [1 5]);
            testCase.verifyEqual(both.X, d.X([1 3 5], [1 5]));
            testCase.verifyEqual(both.Axis, [1000 1400]);
            last = d(end);
            testCase.verifyEqual(last.SampleID, "S6");
            corner = d(2:end, end);
            testCase.verifyEqual(corner.X, d.X(2:6, 5));
            third = d(3).X;
            testCase.verifyEqual(third, d.X(3, :));
            testCase.verifyEqual(numel(d), 1);
            testCase.verifySize(d, [1 1]);
            testCase.verifyTrue(isscalar(d));
        end

        function parenthesesDeleteAndRejectAssignment(testCase)
            d = example();
            trimmed = d;
            trimmed(1) = [];
            testCase.verifyEqual(trimmed.SampleID, ["S2"; "S3"; "S4"; "S5"; "S6"]);
            testCase.verifyEqual(trimmed.Y, d.Y(2:6));
            narrow = d;
            narrow(:, [1 2]) = [];
            testCase.verifyEqual(narrow.Axis, [1200 1300 1400]);
            testCase.verifyEqual(narrow.X, d.X(:, 3:5));
            testCase.verifyError(@() d(9), 'patworks:data:Index');
            testCase.verifyError(@() d(1, 2, 3), 'patworks:data:Index');
            testCase.verifyError(@() assignRow(d), 'patworks:data:Assign');
        end

        % ------------------------------------------------------------ stacking
        function stackingKeepsEverythingAligned(testCase)
            d = example();
            both = [d.rows(1:2); d.rows(3:4)];
            testCase.verifyEqual(both.X, d.X(1:4, :));
            testCase.verifyEqual(both.Y, d.Y(1:4));
            testCase.verifyEqual(both.Samples, d.Samples(1:4, :));
            testCase.verifyEqual(both.Axis, d.Axis);
            testCase.verifyEqual(both.ResponseUnits, "mg");
            testCase.verifyEqual(both.Name, "example");
            three = vertcat(d.rows(1), d.rows(2), d.rows(3));
            testCase.verifyEqual(three.X, d.X(1:3, :));
        end

        function stackingMatchesResponsesAndColumnsByName(testCase)
            d = example();
            first = d.rows(1:2);
            other = patworks.SpectralData(d.X(5:6, :), Axis=d.Axis, AxisUnits="nm", ...
                Y=[7 8; 9 10], ResponseNames=["Hardness" "API"], ResponseUnits=["kp" "mg"], ...
                Samples=table(["S5"; "S6"], [true; false], 'VariableNames', {'SampleID', 'Coated'}), ...
                Name="other");
            stacked = [first; other];
            testCase.verifyEqual(stacked.ResponseNames, ["API" "Hardness"]);
            testCase.verifyEqual(stacked.ResponseUnits, ["mg" "kp"]);
            testCase.verifyEqual(stacked.Y, [d.Y(1:2) NaN(2, 1); 8 7; 10 9]);
            testCase.verifyEqual(stacked.Samples.Properties.VariableNames, ...
                {'SampleID', 'Role', 'Batch', 'Coated'});
            testCase.verifyEqual(stacked.SampleID, ["S1"; "S2"; "S5"; "S6"]);
            testCase.verifyEqual(ismissing(stacked.Samples.Role), [false; false; true; true]);
            testCase.verifyEqual(stacked.Samples.Batch, [1; 2; NaN; NaN]);
            testCase.verifyEqual(stacked.Samples.Coated, [NaN; NaN; 1; 0]);
            testCase.verifyEqual(stacked.Name, "");

            plain = patworks.SpectralData(zeros(2, 5), Axis=d.Axis);
            mixed = [plain; first];
            testCase.verifyEqual(mixed.SampleID, ["1"; "2"; "S1"; "S2"]);
            testCase.verifyEqual(mixed.AxisUnits, "nm");
            testCase.verifyEqual(mixed.Y, [NaN; NaN; d.Y(1:2)]);
        end

        function stackingRejectsDifferentAxesAndUnits(testCase)
            d = example();
            testCase.verifyError(@() [d; d.window(1000, 1200)], 'patworks:data:AxisMismatch');
            shifted = patworks.SpectralData(d.X, Axis=d.Axis + 1, AxisUnits="nm");
            testCase.verifyError(@() [d; shifted], 'patworks:data:AxisMismatch');
            grams = patworks.SpectralData(d.X(1, :), Axis=d.Axis, AxisUnits="nm", Y=1, ...
                ResponseNames="API", ResponseUnits="g");
            testCase.verifyError(@() [d; grams], 'patworks:data:UnitMismatch');
            testCase.verifyError(@() [d, d], 'patworks:data:Concatenation');
            testCase.verifyError(@() [d; d.X], 'patworks:data:Concatenation');
            try
                [d; shifted]; %#ok<VUNUS>
            catch failure
                testCase.verifySubstring(failure.message, "resample");
            end
        end

        % ---------------------------------------------------------------- join
        function joinAddsColumnsByKey(testCase)
            d = example();
            extra = table(["S3"; "S1"; "S9"], [30; 10; 90], ["c"; "a"; "z"], ...
                'VariableNames', {'SampleID', 'Age', 'Code'});
            joined = d.join(extra);
            testCase.verifyEqual(joined.Samples.Age, [10; NaN; 30; NaN; NaN; NaN]);
            testCase.verifyEqual(joined.Samples.Code([1 3]), ["a"; "c"]);
            testCase.verifyEqual(ismissing(joined.Samples.Code), [false; true; false; true; true; true]);
            testCase.verifyEqual(joined.Samples(:, 1:3), d.Samples);
            testCase.verifyEqual(joined.X, d.X);
            levels = table([1; 2], ["low"; "high"], 'VariableNames', {'Batch', 'Level'});
            byBatch = d.join(levels, Key="Batch");
            testCase.verifyEqual(byBatch.Samples.Level, ["low"; "high"; "low"; "high"; "low"; "high"]);
        end

        function joinRejectsDuplicateKeysAndClashes(testCase)
            d = example();
            twice = table(["S1"; "S1"], [1; 2], 'VariableNames', {'SampleID', 'Age'});
            testCase.verifyError(@() d.join(twice), 'patworks:data:DuplicateKey');
            clash = table("S1", 5, 'VariableNames', {'SampleID', 'Batch'});
            testCase.verifyError(@() d.join(clash), 'patworks:data:ColumnExists');
            testCase.verifyError(@() d.join(twice, Key="Nope"), 'patworks:data:NoColumn');
        end

        % ---------------------------------------------------------- replicates
        function averageCombinesReplicates(testCase)
            d = replicates();
            m = d.average();
            testCase.verifyEqual(m.SampleID, ["A"; "B"]);
            testCase.verifyEqual(m.X, [5 6; 20 30], AbsTol=1e-12);
            testCase.verifyEqual(m.Y, [2; 6], AbsTol=1e-12);          % NaN reference ignored
            testCase.verifyEqual(m.Samples.NumReplicates, [3; 2]);
            testCase.verifyEqual(m.Samples.Batch, [1; 2]);
            testCase.verifyEqual(m.Axis, d.Axis);
            med = d.average(Statistic="median");
            testCase.verifyEqual(med.X, [3 4; 20 30], AbsTol=1e-12);
            testCase.verifyEqual(med.Y, [2; 6], AbsTol=1e-12);
            pooled = m.average(By="Site");
            testCase.verifyEqual(pooled.Samples.NumReplicates, 5);   % sums earlier counts
            testCase.verifyEqual(pooled.X, [12.5 18], AbsTol=1e-12);
            testCase.verifyError(@() d.average(By="Nope"), 'patworks:data:NoColumn');
        end

        % ---------------------------------------------------------------- axis
        function resampleInterpolatesOntoANewAxis(testCase)
            d = patworks.SpectralData([0 10 20 30; 1 3 5 7], Axis=[100 200 300 400], ...
                AxisName="Wavelength", AxisUnits="nm");
            r = d.resample([150 250 400]);
            testCase.verifyEqual(r.X, [5 15 30; 2 4 7], AbsTol=1e-12);
            testCase.verifyEqual(r.Axis, [150 250 400]);
            testCase.verifyEqual(r.AxisUnits, "nm");
            testCase.verifyEqual(r.AxisName, "Wavelength");
            downward = d.resample([350 150]);
            testCase.verifyEqual(downward.X, [25 5; 6 2], AbsTol=1e-12);
            descending = patworks.SpectralData(fliplr(d.X), Axis=[400 300 200 100]);
            fromDescending = descending.resample([150 250]);
            testCase.verifyEqual(fromDescending.X, [5 15; 2 4], AbsTol=1e-12);
            for method = ["pchip" "spline"]
                curved = d.resample([150 250], Method=method);   % exact on straight lines
                testCase.verifyEqual(curved.X, [5 15; 2 4], AbsTol=1e-10);
            end
            extrapolated = d.resample([50 450], Extrapolate=true);
            testCase.verifyEqual(extrapolated.X, [-5 35; 0 8], AbsTol=1e-12);
            testCase.verifyError(@() d.resample([50 150]), 'patworks:data:Extrapolation');
        end

        function resampleOntoAnotherDatasetAllowsStacking(testCase)
            d = patworks.SpectralData([0 10 20 30; 1 3 5 7], Axis=[100 200 300 400], AxisUnits="nm");
            target = patworks.SpectralData([1 1], Axis=[150 250], AxisUnits="nm");
            stacked = [target; d.resample(target)];
            testCase.verifyEqual(stacked.X, [1 1; 5 15; 2 4], AbsTol=1e-12);
            wavenumbers = patworks.SpectralData([1 1], Axis=[150 250], AxisUnits="cm^-1");
            testCase.verifyError(@() d.resample(wavenumbers), 'patworks:data:AxisMismatch');
            onePoint = patworks.SpectralData([1; 2], Axis=100);
            testCase.verifyError(@() onePoint.resample(100), 'patworks:data:Axis');
        end

        % ---------------------------------------------------------- references
        function referencesSelectRowsWithFiniteResponses(testCase)
            d = patworks.SpectralData(magic(4), Y=[1 NaN; 2 3; NaN 4; 5 6], ResponseNames=["a" "b"]);
            testCase.verifyEqual(d.hasReference(), [false; true; false; true]);
            testCase.verifyEqual(d.hasReference("a"), [true; true; false; true]);
            testCase.verifyEqual(d.hasReference(2), [false; true; true; true]);
            kept = d.withReferences("b");
            testCase.verifyEqual(kept.Y, [2 3; NaN 4; 5 6]);
            complete = d.withReferences();
            testCase.verifyEqual(complete.SampleID, [2; 4]);
            testCase.verifyError(@() d.hasReference("c"), 'patworks:data:UnknownResponse');
            testCase.verifyError(@() d.hasReference(3), 'patworks:data:UnknownResponse');
            none = patworks.SpectralData(magic(3));
            testCase.verifyEqual(none.hasReference(), false(3, 1));
        end

        % -------------------------------------------------------------- export
        function toTableHoldsSamplesResponsesAndSpectra(testCase)
            d = example();
            T = d.toTable();
            testCase.verifyEqual(T.Properties.VariableNames, {'SampleID', 'Role', 'Batch', 'API', 'X'});
            testCase.verifyEqual(T.X, d.X);
            testCase.verifyEqual(T.API, d.Y);
            testCase.verifyEqual(T.Properties.VariableUnits{4}, 'mg');
            wide = d.toTable(WideSpectra=true);
            testCase.verifyEqual(wide.Properties.VariableNames(5:end), {'1000', '1100', '1200', '1300', '1400'});
            testCase.verifyEqual(wide{:, 5:end}, d.X);
            clash = patworks.SpectralData(magic(2), Y=[1; 2], ResponseNames="Class", ...
                Samples=table(["a"; "b"], 'VariableNames', {'Class'}));
            clashTable = clash.toTable();
            testCase.verifyEqual(clashTable.Properties.VariableNames, {'SampleID', 'Class', 'Class_1', 'X'});
        end

        function exportWritesCsvAndMat(testCase)
            d = example();
            folder = tempname;
            mkdir(folder);
            testCase.addTeardown(@() rmdir(folder, 's'));
            file = fullfile(folder, "spectra.csv");
            d.export(file);
            csvLines = readlines(file);
            testCase.verifyEqual(csvLines(1), "SampleID,Role,Batch,API,1000,1100,1200,1300,1400");
            back = readtable(file, ReadVariableNames=true, VariableNamingRule="preserve", TextType="string");
            testCase.verifyEqual(back.SampleID, d.SampleID);
            testCase.verifyEqual(back.Role, d.Samples.Role);
            testCase.verifyEqual(back.API, d.Y, RelTol=1e-12);
            testCase.verifyEqual(back{:, 5:end}, d.X, RelTol=1e-12);
            matFile = fullfile(folder, "spectra.mat");
            d.export(matFile);
            saved = load(matFile);
            testCase.verifyClass(saved.data, 'patworks.SpectralData');
            testCase.verifyEqual(saved.data.X, d.X);
            testCase.verifyEqual(saved.data.Samples, d.Samples);
            testCase.verifyError(@() d.export(fullfile(folder, "spectra.xlsx")), 'patworks:data:FileType');
        end

        % ------------------------------------------------------------- display
        function displayIsCompact(testCase)
            d = example();
            printed = string(evalc('disp(d)'));
            testCase.verifySubstring(printed, "6 samples x 5 variables");
            testCase.verifySubstring(printed, "Wavelength 1000 to 1400 nm");
            testCase.verifySubstring(printed, "API (mg): 0.9 to 3.3");
            testCase.verifySubstring(printed, "calibration (4), test (2)");
            testCase.verifySubstring(printed, "1 (3), 2 (3)");
            testCase.verifyEqual(numel(splitlines(strip(printed))), 5);   % heading, axis, response, Role, Batch
            iris = patworks.datasets.load("iris");
            irisText = string(evalc('disp(iris)'));
            testCase.verifySubstring(irisText, "setosa (50)");
            testCase.verifySubstring(irisText, "[class labels]");
            repeated = replicates();
            testCase.verifySubstring(string(evalc('disp(repeated)')), "2 distinct, some repeated");
        end

        % --------------------------------------------------------- class labels
        function classLabelsComeFromTheClassColumn(testCase)
            d = example();
            testCase.verifyFalse(d.hasClassLabels());
            testCase.verifyError(@() d.classLabels(), 'patworks:data:NoClassLabels');
            byRole = d.withClassColumn("Role");
            testCase.verifyEqual(byRole.ClassColumn, "Role");
            testCase.verifyEqual(byRole.classLabels(), d.Samples.Role);
            subset = byRole.rows(1:2);
            testCase.verifyEqual(subset.classLabels(), d.Samples.Role(1:2));
            stacked = [byRole; d];
            testCase.verifyEqual(stacked.ClassColumn, "Role");
            % The first input that names a class column decides, wherever it is.
            later = [d; byRole];
            testCase.verifyEqual(later.ClassColumn, "Role");
            byBatch = d.withClassColumn("Batch");
            firstNamed = [d; byBatch; byRole];
            testCase.verifyEqual(firstNamed.ClassColumn, "Batch");
            testCase.verifyError(@() d.withClassColumn("Nope"), 'patworks:data:NoColumn');
            testCase.verifyError(@() patworks.SpectralData(d.X, ClassColumn="Nope"), 'patworks:data:NoColumn');

            numeric = patworks.SpectralData(magic(3), Samples=table([1; 2; 1], 'VariableNames', {'Class'}));
            testCase.verifyFalse(numeric.hasClassLabels());      % numbers only when named explicitly
            named = patworks.SpectralData(magic(3), Samples=table([1; 2; 1], 'VariableNames', {'Class'}), ...
                ClassColumn="Class");
            testCase.verifyEqual(named.classLabels(), [1; 2; 1]);
            iris = patworks.datasets.load("iris");
            testCase.verifyEqual(iris.classLabels(), iris.Samples.Class);
        end

        function classifiersMatchTheMatrixCall(testCase)
            d = classData();
            labels = d.Samples.Class;
            templates = {patworks.classification.PLSDA(NumComponents=2), ...
                patworks.classification.SIMCA(NumComponents=2, PredictionRule="mostprobable", NJobs=1), ...
                patworks.classification.SVMDA(NJobs=1), ...
                patworks.Pipeline({patworks.preprocessing.SNV(), patworks.classification.PLSDA(NumComponents=2)})};
            for k = 1:numel(templates)
                template = templates{k};
                name = class(template);
                fromData = template.fit(d);
                fromMatrix = template.fit(d.X, labels);
                testCase.verifyEqual(fromData.predict(d), fromMatrix.predict(d.X), name);
                testCase.verifyEqual(fromData.score(d), fromMatrix.score(d.X, labels), name, AbsTol=1e-12);
                testCase.verifyError(@() template.fit(withoutClasses(d)), ...
                    'patworks:data:NoClassLabels', name);
                testCase.verifyError(@() fromData.score(withoutClasses(d)), ...
                    'patworks:data:NoClassLabels', name);
            end
        end

        function pipelinesRouteLabelsThroughEveryEntryPoint(testCase)
            d = classData();
            labels = d.Samples.Class;
            pipe = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.classification.PLSDA(NumComponents=2)});
            [Ta, fittedA] = pipe.fitTransform(d);
            [Tb, fittedB] = pipe.fitTransform(d.X, labels);
            testCase.verifyEqual(Ta, Tb, AbsTol=1e-12);
            testCase.verifyEqual(fittedA.Steps{end}.Classes, ["a"; "b"; "c"]);
            da = fittedA.diagnostics(d);   % numeric responses are not passed as labels
            db = fittedB.diagnostics(d.X);
            testCase.verifyEqual(da.QResiduals, db.QResiduals, AbsTol=1e-12);
            plsda = patworks.classification.PLSDA(NumComponents=2);
            testCase.verifyEqual(plsda.fitTransform(d), plsda.fitTransform(d.X, labels), AbsTol=1e-12);
            % Explicit labels win over the class column.
            other = repmat(["x"; "y"], 12, 1);
            explicit = plsda.fit(d, other);
            testCase.verifyEqual(explicit.Classes, ["x"; "y"]);
            % A numeric column is used when it is named as ClassColumn.
            coded = d.join(table(d.SampleID, repelem((1:3).', 8), 'VariableNames', {'SampleID', 'Code'}));
            byCode = plsda.fit(coded.withClassColumn("Code"));
            testCase.verifyEqual(byCode.Classes, [1; 2; 3]);
            % Regressors still take the numeric responses.
            pls = patworks.regression.PLS(NumComponents=2);
            plsFromData = pls.fit(d);
            plsFromMatrix = pls.fit(d.X, d.Y);
            testCase.verifyEqual(plsFromData.predict(d.X), plsFromMatrix.predict(d.X), AbsTol=1e-12);
        end

        function matlabClassifierReadsTheClassColumn(testCase)
            testCase.assumeTrue(patworks.compose.MatlabEstimator.isAvailable(), ...
                'Statistics and Machine Learning Toolbox is not available.');
            previous = rng;
            testCase.addTeardown(@() rng(previous));
            d = classData();
            template = patworks.compose.MatlabEstimator(Task="classification", Method="svm", Seed=5);
            fromData = template.fit(d);
            fromMatrix = template.fit(d.X, d.Samples.Class);
            testCase.verifyEqual(fromData.predict(d), fromMatrix.predict(d.X));
            testCase.verifyEqual(fromData.score(d), fromMatrix.score(d.X, d.Samples.Class), AbsTol=1e-12);
        end
    end

    methods (Test, TestTags = {'Graphics'})
        function plotsReadTheClassColumn(testCase)
            before = findall(groot, 'Type', 'figure');
            testCase.addTeardown(@() delete(setdiff(findall(groot, 'Type', 'figure'), before)));
            base = classData();
            d = patworks.SpectralData(base.X, Axis=base.Axis, ...
                Samples=table(base.Samples.Class, 'VariableNames', {'Origin'}), ClassColumn="Origin");
            model = fit(patworks.classification.PLSDA(NumComponents=2), d);
            h = patworks.plot.confusion(model, d, Visible="off");
            testCase.verifyEqual(sum(h.Info.Counts, 'all'), 24);
            testCase.verifyEqual(h.Info.TrueClasses, ["a"; "b"; "c"]);
            scores = patworks.plot.classScores(model, d, LogScale="none", Visible="off");
            testCase.verifyEqual(scores.Data.Class, string(base.Samples.Class));
            unlabeled = patworks.SpectralData(base.X, Axis=base.Axis);
            testCase.verifyError(@() patworks.plot.confusion(model, unlabeled, Visible="off"), ...
                'patworks:plot:NoClass');
        end
    end
end

function d = example()
    X = [1 2 3 4 5; 2 3 5 4 6; 1 1 2 3 3; 4 2 5 1 3; 2 5 3 6 4; 3 3 4 4 5] + 0.1*(1:6).';
    samples = table(["S1";"S2";"S3";"S4";"S5";"S6"], ...
        ["calibration";"calibration";"test";"calibration";"test";"calibration"], ...
        [1;2;1;2;1;2], 'VariableNames', {'SampleID','Role','Batch'});
    d = patworks.SpectralData(X, Axis=1000:100:1400, AxisName="Wavelength", AxisUnits="nm", ...
        Y=[1.2;2.1;0.9;2.8;3.3;2.4], ResponseNames="API", ResponseUnits="mg", ...
        Samples=samples, Name="example");
end

function d = replicates()
    X = [1 2; 3 4; 10 20; 11 12; 30 40];
    samples = table(["A"; "A"; "B"; "A"; "B"], [1; 1; 2; 1; 2], repmat("x", 5, 1), ...
        'VariableNames', {'SampleID', 'Batch', 'Site'});
    d = patworks.SpectralData(X, Y=[1; NaN; 5; 3; 7], Samples=samples);
end

function d = classData()
    % Three separated classes of eight spectra, plus an unrelated numeric
    % response that must never be used as labels.
    n = 24; p = 10;
    t = (1:n).'; v = 1:p;
    code = repelem((1:3).', 8);
    shapes = [linspace(0, 1, p); linspace(1, 0, p); 0.5 + 0.5*sin(v)];
    X = 0.05*sin(0.7*t*v/p + v) + (code == 1:3) * shapes + 1;
    d = patworks.SpectralData(X, Axis=1100 + 25*(0:p-1), AxisUnits="nm", Y=t, ResponseNames="Age", ...
        Samples=table(repelem(["a"; "b"; "c"], 8), 'VariableNames', {'Class'}));
end

function bare = withoutClasses(d)
    bare = patworks.SpectralData(d.X, Axis=d.Axis, AxisUnits=d.AxisUnits, Y=d.Y);
end

function assignRow(d)
    d(1) = d(2); %#ok<NASGU>
end
