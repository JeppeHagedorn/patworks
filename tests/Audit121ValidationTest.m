classdef Audit121ValidationTest < matlab.unittest.TestCase
    %Audit121ValidationTest - Validation fixes from the audit of version 1.2.0
    %   Precision by level for material without reference values
    %   (assessMethodPerformance) and the time stamp of writeModelReport.
    %   Expected values are closed forms of balanced layouts, or the
    %   assessment of one level's rows alone.

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        function precisionByLevelWorksWithoutAssays(testCase)
            % Two materials known by their Level label only, 30 scans each of
            % one preparation, in alternating rows ("low" first: the blocks
            % follow the rows, not the alphabet). Before, the table was empty.
            k = (1:60).';
            level = repmat(["low"; "high"], 30, 1);
            result = 10 + sin(1.7*k);
            result(level == "high") = 50 + 3*cos(0.9*k(level == "high"));
            study = table(result, level, ones(60, 1), VariableNames=["Result", "Level", "Preparation"]);

            a = assess(study, PrecisionByLevel=true, NumSimulations=0);

            blocks = a.PrecisionByLevel;
            testCase.assertEqual(height(blocks), 8);
            testCase.verifyEqual(blocks.Level, repelem(["low"; "high"], 4));
            testCase.verifyTrue(all(isnan(blocks.Reference)));
            testCase.verifyEmpty(a.Levels);
            % Scans of one preparation: the scan SD is the standard deviation.
            testCase.verifyEqual(blocks.SD(blocks.Scope == "scan"), ...
                [std(result(level == "low")); std(result(level == "high"))], AbsTol=1e-10);
            names = a.Precision.Properties.VariableNames;
            for label = ["low", "high"]
                alone = assess(study(level == label, :), NumSimulations=0);
                testCase.verifyTrue(isequaln(blocks(blocks.Level == label, names), alone.Precision), label);
            end
        end

        function precisionByLevelAddsLabelOnlyLevelsAfterAssays(testCase)
            % Two assay levels and a control sample without reference values,
            % whose rows come first in the table.
            assays = assayStudy();
            assays.Level = repelem(["L1"; "L2"], 8);
            control = assays(1:8, :);
            control.Reference(:) = NaN;
            control.Level(:) = "control";
            control.Preparation = control.Preparation + 100;
            control.ReportID = control.ReportID + 100;
            control.Result = 7 + 3*(control.Result - 1);
            options = {'PrecisionByLevel', true, 'NumSimulations', 20};

            mixed = assess([control; assays], options{:});

            blocks = mixed.PrecisionByLevel;
            testCase.assertEqual(height(blocks), 12);
            testCase.verifyEqual(blocks.Level, repelem(["L1"; "L2"; "control"], 4));
            testCase.verifyEqual(blocks.Reference(1:8), repelem([1; 2], 4));
            testCase.verifyTrue(all(isnan(blocks.Reference(9:12))));
            reference = assess(assays, options{:});
            testCase.verifyTrue(isequaln(blocks(1:8, :), reference.PrecisionByLevel), ...
                'The control sample does not change the blocks of the assay levels.');
            testCase.verifyTrue(isequaln(mixed.Levels, reference.Levels), ...
                'A level without reference values adds no row to Levels.');
            alone = assess(control, NumSimulations=20);
            names = alone.Precision.Properties.VariableNames;
            testCase.verifyTrue(isequaln(blocks(9:12, names), alone.Precision));
            % Three times the deviations of level L1.
            testCase.verifyEqual(blocks.SD(9:10), 3*blocks.SD(1:2), RelTol=1e-9);
        end

        function precisionByLevelKeepsAssayRows(testCase)
            % Assays only and no Level column: the rows and values as before,
            % plus Level. Four preparations with means -0.3, -0.1, 0.1 and 0.3
            % about the level mean and scans 0.05 on either side of each:
            % s2(scan) = 2*0.05^2 and s2(scan) + s2(preparation) =
            % var(means) + s2(scan)/2. Level 2 has twice these deviations.
            a = assess(assayStudy(), PrecisionByLevel=true, NumSimulations=0);

            blocks = a.PrecisionByLevel;
            scopes = ["scan"; "repeatability"; "intermediate"; "reproducibility"];
            scan = 2*0.05^2;
            repeatability = var([-0.3 -0.1 0.1 0.3]) + scan/2;
            sd = sqrt([scan; repeatability; NaN; NaN]);
            testCase.verifyEqual(blocks.Reference, repelem([1; 2], 4));
            testCase.verifyEqual(blocks.Scope, [scopes; scopes]);
            testCase.verifyEqual(blocks.SD, [sd; 2*sd], AbsTol=1e-9);
            testCase.verifyEqual(blocks.Level, repelem(["1"; "2"], 4));
            % Without the option the table is empty and has the same columns.
            none = assess(assayStudy(), NumSimulations=0);
            testCase.verifyEqual(height(none.PrecisionByLevel), 0);
            testCase.verifyEqual(none.PrecisionByLevel.Properties.VariableNames, ...
                blocks.Properties.VariableNames);
        end

        function precisionByLevelNamesEveryBlock(testCase)
            % Reference 1 carries two labels, so its block has no single
            % label; the last four rows of level C have no reference value
            % and form their own block.
            study = assayStudy();
            study.Level = repelem(["A"; "B"; "C"; "C"], 4);
            study.Reference(13:16) = NaN;

            a = assess(study, PrecisionByLevel=true, NumSimulations=0);

            blocks = a.PrecisionByLevel;
            testCase.assertEqual(height(blocks), 12);
            testCase.verifyTrue(all(ismissing(blocks.Level(1:4))));
            testCase.verifyEqual(blocks.Level(5:12), repmat("C", 8, 1));
            testCase.verifyEqual(blocks.Reference(1:8), repelem([1; 2], 4));
            testCase.verifyTrue(all(isnan(blocks.Reference(9:12))));
            % Rows 13:16 are two preparations with two scans each, 0.1 on
            % either side of the preparation mean.
            testCase.verifyEqual(blocks.SD(9), sqrt(2*0.1^2), AbsTol=1e-9);
        end

        function createdUTCIsISO8601(testCase)
            % The stamp used the display format of the session.
            t = linspace(-1, 1, 30).';
            X = [t, t.^2, sin(2*t), cos(3*t), exp(0.4*t)];
            y = 2*t - 0.1*t.^2 + 0.6*sin(2*t);
            model = fit(patworks.regression.PLS(NumComponents=2), X, y);
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;

            report = patworks.validation.writeModelReport(model, X, y, ...
                OutputFolder=fullfile(folder, 'report'));

            summary = jsondecode(fileread(report.SummaryFile));
            stamp = string(summary.CreatedUTC);
            testCase.assertMatches(stamp, "^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$");
            written = datetime(stamp, InputFormat="yyyy-MM-dd'T'HH:mm:ss'Z'", TimeZone="UTC");
            testCase.verifyTrue(abs(datetime('now', TimeZone="UTC") - written) < minutes(5));
        end
    end
end

function a = assess(study, varargin)
    a = patworks.validation.assessMethodPerformance(study, varargin{:});
end

function study = assayStudy()
    % Two reference levels, four preparations each, two scans per preparation.
    reference = repelem([1; 2], 8);
    preparation = repelem((1:8).', 2);
    means = repmat(repelem([-0.3; -0.1; 0.1; 0.3], 2), 2, 1);
    scans = repmat([-0.05; 0.05], 8, 1);
    study = table(reference, reference + reference.*(means + scans), preparation, preparation, ...
        VariableNames=["Reference", "Result", "Preparation", "ReportID"]);
end
