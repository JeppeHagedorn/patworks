classdef ExportLimitTest < matlab.unittest.TestCase
    %ExportLimitTest - T2 and Q limits of an exported assess, LimitMethod of exportModel and exportBundle
    %   "parametric" must flag new samples exactly as sampleDiagnostics (PLS,
    %   PCR) and HotellingT2 and QResiduals (PCA) do, also behind fitted
    %   preprocessing; "percentile" must give the limits of
    %   latentDiagnostics. An undefined parametric limit stops the export.
    %   PortableExportRuntimeTest runs the generated Python and Java of the
    %   same models.
    %
    %   See also testSupport.limitRuleExample, PortableExportRuntimeTest,
    %   patworks.io.exportModel, patworks.io.exportBundle

    properties (Constant)
        % The default of LimitMethod (patworks.io.internal.defaultLimitMethod).
        DefaultMethod = "percentile"
    end

    properties (TestParameter)
        Kind = {'pls', 'pcr', 'pca'}
        Regression = {'pls', 'pcr'}
    end

    properties (Access = private)
        Folder string
    end

    methods (TestClassSetup)
        function localCheckout(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tests')));
        end
    end

    methods (TestMethodSetup)
        function scratch(testCase)
            temp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.Folder = string(temp.Folder);
        end
    end

    methods (Test, TestTags = {'IO'})
        function theTwoRulesJudgeTheseSamplesDifferently(testCase, Kind)
            [model, X, y, probes] = testSupport.limitRuleExample(string(Kind));
            [domain, values] = testCase.bundle(model, probes, "parametric", CalibrationX=X);
            [t2, q] = matlabLimits(model, X, y, probes, 0.95);
            testCase.verifyEqual(domain.T2Limit, t2.Limit, RelTol=1e-13);
            testCase.verifyEqual(domain.QLimit, q.Limit, RelTol=1e-13);
            testCase.verifyEqual(values.T2, t2.Values, AbsTol=1e-11, RelTol=1e-10);
            testCase.verifyEqual(values.Q, q.Values, AbsTol=1e-11, RelTol=1e-10);
            testCase.verifyEqual([values.T2Flag, values.QFlag], [t2.Flags, q.Flags]);
            testCase.verifyEqual([t2.Flags, q.Flags], logical([0 0; 0 0; 0 0; 1 1]));
            [~, strict] = testCase.bundle(model, probes, "percentile", CalibrationX=X);
            testCase.verifyEqual([strict.T2Flag, strict.QFlag], logical([1 0; 0 1; 0 0; 1 1]));
            % The distances and the leverage check do not depend on the rule.
            testCase.verifyEqual([strict.T2, strict.Q, strict.Leverage, strict.LeverageLimit], ...
                [values.T2, values.Q, values.Leverage, values.LeverageLimit]);
        end

        function pipelineFlagsEqualSampleDiagnostics(testCase, Regression)
            % Beer spectra through an identity check and SNV: on the 20 test
            % beers the rules differ in both directions for PCR (guide
            % docs/HANDOFF_EXPANSION.md): T2 flags 0 against 1, Q 6 against 4.
            d = patworks.datasets.load("beer");
            cal = d.role("calibration");
            test = d.role("test");
            meta = struct('XAxis', cal.Axis, 'XAxisUnits', cal.AxisUnits);
            final = patworks.regression.PLS(NumComponents=3, Scale=true);
            if string(Regression) == "pcr"
                final = patworks.regression.PCR(NumComponents=3);
            end
            model = fit(patworks.Pipeline({patworks.io.FeatureSchema(), ...
                patworks.preprocessing.SNV(), final}), cal.X, cal.Y, Metadata=meta);
            common = {'Metadata', meta, 'CalibrationX', cal.X, 'CalibrationMetadata', meta};
            for confidence = [0.95 0.99]
                [domain, values] = testCase.bundle(model, test.X, "parametric", common{:}, Confidence=confidence);
                [t2, q] = matlabLimits(model, cal.X, cal.Y, test.X, confidence, meta);
                testCase.verifyEqual([domain.T2Limit, domain.QLimit], [t2.Limit, q.Limit], RelTol=1e-13);
                testCase.verifyEqual([values.T2, values.Q], [t2.Values, q.Values], RelTol=1e-9);
                testCase.verifyEqual([values.T2Flag, values.QFlag], [t2.Flags, q.Flags]);
                if string(Regression) == "pcr" && confidence == 0.95
                    [~, strict] = testCase.bundle(model, test.X, "percentile", common{:});
                    testCase.verifyEqual(sum([strict.T2Flag, values.T2Flag, strict.QFlag, values.QFlag], 1), [0 1 6 4]);
                end
            end
        end

        function parametricLimitsHaveTheirClosedForm(testCase)
            % Eight points on the axes, two components: N = 8, A = 2 and one
            % residual eigenvalue 0.125/7. With one eigenvalue L the
            % Jackson-Mudholkar limit is L*(1 + z*sqrt(2)/3 - 2/9)^3; the F
            % quantile F(0.95; 2, 6) = 3*(0.05^(-1/3) - 1).
            x = [3 0 0; -3 0 0; 0 2 0; 0 -2 0; 0 0 .25; 0 0 -.25; 1 0 0; -1 0 0];
            model = fit(patworks.decomposition.PCA(NumComponents=2, Whiten=true), x);
            info = testCase.exported(model, CalibrationX=x, LimitMethod="parametric");
            z = sqrt(2)*erfinv(0.9);
            testCase.verifyEqual(info.Domain.T2Limit, 2*63/(8*6)*3*(0.05^(-1/3) - 1), RelTol=1e-10);
            testCase.verifyEqual(info.Domain.QLimit, 0.125/7*(1 + z*sqrt(2)/3 - 2/9)^3, RelTol=1e-10);
        end

        function percentileLimitsAreThoseOfLatentDiagnostics(testCase, Kind)
            [model, X] = testSupport.limitRuleExample(string(Kind));
            info = testCase.exported(model, CalibrationX=X, LimitMethod="percentile", Confidence=0.9);
            d = patworks.diagnostics.latentDiagnostics(model, X, Confidence=0.9);
            testCase.verifyEqual(info.Domain.T2Limit, d.T2Limit(end));
            testCase.verifyEqual(info.Domain.QLimit, d.QLimit(end));
            testCase.verifyEqual([info.Domain.T2LimitRule, info.Domain.QLimitRule, ...
                info.Domain.LeverageLimitRule], repmat("calibration-percentile", 1, 3));
        end

        function defaultLimitMethodIsTheDocumentedOne(testCase)
            [model, X] = testSupport.limitRuleExample("pls");
            info = testCase.exported(model, CalibrationX=X);
            testCase.verifyEqual(info.Domain.LimitMethod, testCase.DefaultMethod);
            explicit = testCase.exported(model, CalibrationX=X, LimitMethod=testCase.DefaultMethod);
            testCase.verifyEqual(info.Domain, explicit.Domain);
            testCase.verifyEqual(fileread(info.File), fileread(explicit.File));
            bundle = patworks.io.exportBundle(model, fullfile(testCase.Folder, "default"), X(1, :), CalibrationX=X);
            testCase.verifyEqual(bundle.Domain, info.Domain);
        end

        function everyRecordNamesTheRuleAndTheLimits(testCase)
            [model, X, ~, probes] = testSupport.limitRuleExample("pls");
            folder = fullfile(testCase.Folder, "recorded");
            info = patworks.io.exportBundle(model, folder, probes, CalibrationX=X, LimitMethod='parametric');
            testCase.verifyEqual(info.Domain.LimitMethod, "parametric");
            testCase.verifyEqual([info.Domain.T2LimitRule, info.Domain.QLimitRule, info.Domain.LeverageLimitRule], ...
                ["F-prediction", "Jackson-Mudholkar", "calibration-percentile"]);
            manifest = jsondecode(fileread(fullfile(folder, "manifest.json")));
            testCase.verifyEqual(string(manifest.Domain.LimitMethod), "parametric");
            testCase.verifyEqual(string(manifest.Domain.T2LimitRule), "F-prediction");
            testCase.verifyEqual([manifest.Domain.T2Limit, manifest.Domain.QLimit], ...
                [info.Domain.T2Limit, info.Domain.QLimit], RelTol=1e-12);
            limits = compose("T2 %.17g (F-prediction), Q %.17g (Jackson-Mudholkar)", ...
                info.Domain.T2Limit, info.Domain.QLimit);
            python = fileread(fullfile(folder, "Calibration.py"));
            java = fileread(fullfile(folder, "Calibration.java"));
            testCase.verifySubstring(python, limits);
            testCase.verifySubstring(java, limits);
            testCase.verifySubstring(python, "LIMIT_METHOD = 'parametric'");
            testCase.verifySubstring(java, "LIMIT_METHOD = ""parametric"";");
            testCase.verifySubstring(fileread(fullfile(folder, "verify.py")), "model.LIMIT_METHOD != 'parametric'");
            testCase.verifySubstring(fileread(fullfile(folder, "Verify.java")), """parametric"".equals(Calibration.LIMIT_METHOD)");
            % The verifiers hold the rule themselves and never read the
            % manifest, so their messages must not name it.
            for program = ["verify.py" "Verify.java"]
                text = string(fileread(fullfile(folder, program)));
                testCase.verifySubstring(text, "Limit rule differs from the exported one");
                testCase.verifyFalse(contains(text, "manifest"), program);
            end
            testCase.verifySubstring(fileread(fullfile(folder, "README.md")), "Jackson-Mudholkar limit");
        end

        function gapsInCalibrationRowsReachTheParametricLimits(testCase)
            [~, X, y] = testSupport.limitRuleExample("pls");
            gapped = X;
            gapped([3 50 101 177]) = NaN;
            % A leading imputer fills the raw rows; the limits are those of
            % the filled rows, which sampleDiagnostics can take; it refuses
            % the raw ones (guide docs/HANDOFF_EXPANSION.md).
            model = fit(patworks.Pipeline({patworks.preprocessing.FittedImputer(Strategy="mean"), ...
                patworks.regression.PLS(NumComponents=2)}), gapped, y);
            info = testCase.exported(model, CalibrationX=gapped, LimitMethod="parametric");
            testCase.verifyError(@() matlabLimits(model, gapped, y, X(1:2, :), 0.95), ...
                'patworks:diagnostics:MissingValues');
            filled = transform(model.Steps{1}, gapped);
            [t2, q] = matlabLimits(model, filled, y, X(1:2, :), 0.95);
            testCase.verifyEqual([info.Domain.T2Limit, info.Domain.QLimit], [t2.Limit, q.Limit], RelTol=1e-12);
            % A bare EM model: completed with its imputed values.
            em = fit(patworks.regression.PLS(NumComponents=2, MissingX="em", MaxIterations=5000), gapped, y);
            testCase.assertTrue(em.Converged);
            completed = gapped;
            completed(em.MissingIndices) = em.ImputedValues;
            info = testCase.exported(em, CalibrationX=gapped, LimitMethod="parametric");
            testCase.verifyEqual(info.Domain.T2Limit, ...
                fit(patworks.outliers.HotellingT2(em), completed).PredictionLimit, RelTol=1e-13);
            testCase.verifyEqual(info.Domain.QLimit, ...
                fit(patworks.outliers.QResiduals(em), completed).CriticalValue, RelTol=1e-13);
        end

        function undefinedParametricLimitStopsTheExport(testCase)
            % Three components describe three channels exactly: Q is zero.
            i = (1:12)';
            x = [sin(i), cos(2*i), sin(3*i + 1)];
            file = fullfile(testCase.Folder, "undefined.py");
            for model = {fit(patworks.decomposition.PCA(NumComponents=3), x), ...
                    fit(patworks.regression.PLS(NumComponents=3), x, x*[1; 2; 3] + .1*cos(5*i)), ...
                    fit(patworks.regression.PCR(NumComponents=3), x, sin(i/2))}
                testCase.verifyError(@() patworks.io.exportModel(model{1}, file, CalibrationX=x, ...
                    LimitMethod="parametric"), 'patworks:io:ExportLimit');
            end
            % Scores about a zero origin have no Hotelling limit.
            [~, X, y] = testSupport.limitRuleExample("pcr");
            origin = fit(patworks.regression.PCR(NumComponents=2, FitIntercept=false), X, y);
            testCase.verifyError(@() patworks.io.exportModel(origin, file, CalibrationX=X, ...
                LimitMethod="parametric"), 'patworks:io:ExportLimit');
            folder = fullfile(testCase.Folder, "undefined");
            testCase.verifyError(@() patworks.io.exportBundle(origin, folder, X(1, :), CalibrationX=X, ...
                LimitMethod="parametric"), 'patworks:io:ExportLimit');
            testCase.verifyFalse(isfile(file) || isfolder(folder));
            info = patworks.io.exportModel(origin, file, CalibrationX=X, LimitMethod="percentile");
            testCase.verifyEqual(info.Domain.LimitMethod, "percentile");
        end

        function limitMethodNeedsCalibrationRowsAndAKnownName(testCase)
            [model, X] = testSupport.limitRuleExample("pls");
            other = setdiff(["percentile" "parametric"], testCase.DefaultMethod);
            file = fullfile(testCase.Folder, "refused.py");
            testCase.verifyError(@() patworks.io.exportModel(model, file, LimitMethod=other), ...
                'patworks:io:ExportCalibration');
            testCase.verifyError(@() patworks.io.exportModel(model, file, CalibrationX=X, LimitMethod="F"), ...
                'MATLAB:validators:mustBeMember');
            testCase.verifyFalse(isfile(file));
        end
    end

    methods (Access = private)
        function info = exported(testCase, model, varargin)
            file = string(tempname(testCase.Folder)) + ".py";
            info = patworks.io.exportModel(model, file, varargin{:});
        end

        function [domain, values] = bundle(testCase, model, probes, method, varargin)
            % The bundle's domain and its MATLAB reference columns.
            folder = string(tempname(testCase.Folder));
            info = patworks.io.exportBundle(model, folder, probes, varargin{:}, LimitMethod=method);
            domain = info.Domain;
            lines = readlines(fullfile(folder, "reference.tsv"), EmptyLineRule="skip");
            data = str2double(split(lines(5:end), char(9)));
            columns = info.VerificationColumns;
            values = array2table(data(:, end-numel(columns)+1:end), VariableNames=columns);
            for name = ["T2Flag" "QFlag" "LeverageFlag" "OutsideDomain"]
                values.(name) = logical(values.(name));
            end
        end
    end
end

function [t2, q] = matlabLimits(model, X, y, new, confidence, meta)
    % Values, limits and flags MATLAB gives the new rows.
    if nargin < 6
        meta = struct();
    end
    if isa(model, 'patworks.decomposition.PCA')
        detectors = {fit(patworks.outliers.HotellingT2(model, Confidence=confidence), X), ...
            fit(patworks.outliers.QResiduals(model, Confidence=confidence), X)};
        t2 = struct('Values', predictResiduals(detectors{1}, new), ...
            'Limit', detectors{1}.PredictionLimit, 'Flags', predict(detectors{1}, new) == -1);
        q = struct('Values', predictResiduals(detectors{2}, new), ...
            'Limit', detectors{2}.CriticalValue, 'Flags', predict(detectors{2}, new) == -1);
        return
    end
    n = size(X, 1);
    [T, limits] = patworks.diagnostics.sampleDiagnostics(model, [X; new], ...
        Y=[y; NaN(size(new, 1), 1)], TrainingRows=1:n, Confidence=confidence, Metadata=meta);
    T = T(n+1:end, :);
    t2 = struct('Values', T.T2, 'Limit', limits.T2PredictionLimit, 'Flags', T.ReducedT2 > 1);
    q = struct('Values', T.Q, 'Limit', limits.QCritical, 'Flags', T.ReducedQ > 1);
end
