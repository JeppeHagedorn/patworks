classdef ExportMissingDataTest < matlab.unittest.TestCase
    %ExportMissingDataTest - Export of models fitted to calibration data with gaps
    %   A MissingX="em" PLS or PCA whose imputation stopped at MaxIterations
    %   (also one loaded from a PATworks 1.1.0 file) is refused unless
    %   AllowNonconvergedEM=true, and every export records its EM stages.
    %   CalibrationX may keep the NaN of the raw training rows for a
    %   pipeline that starts with a FittedImputer (after an optional
    %   FeatureSchema) and for a bare EM model, and the probes of an
    %   imputer pipeline may hold NaN.
    %
    %   See also PortableExportTest, PortableExportRuntimeTest,
    %   patworks.io.exportModel, patworks.io.exportBundle

    properties
        Folder string
    end

    methods (TestClassSetup)
        function localCheckout(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (TestMethodSetup)
        function scratch(testCase)
            temp = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            testCase.Folder = string(temp.Folder);
            quiet = warning('off', 'patworks:missing:NotConverged');
            testCase.addTeardown(@() warning(quiet));
        end
    end

    methods (Test, TestTags = {'IO'})
        function nonconvergedEMIsRefused(testCase)
            [~, gapped, y] = gappedData();
            stopped = fit(patworks.regression.PLS(NumComponents=2, MissingX="em", ...
                MaxIterations=2), gapped, y);
            testCase.assumeFalse(stopped.Converged);
            pca = fit(patworks.decomposition.PCA(NumComponents=2, MissingX="em", ...
                MaxIterations=2), gapped);
            testCase.assumeFalse(pca.Converged);
            piped = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=2, ...
                MissingX="em", MaxIterations=2)}), gapped, y);
            models = {stopped, withoutEMDiagnostics(stopped), pca, withoutEMDiagnostics(pca), piped};
            for k = 1:numel(models)
                out = fullfile(testCase.Folder, "m" + k + ".py");
                testCase.verifyError(@() patworks.io.exportModel(models{k}, out), ...
                    'patworks:io:NonconvergedEM');
                testCase.verifyFalse(isfile(out));
            end
            folder = fullfile(testCase.Folder, "bundle");
            testCase.verifyError(@() patworks.io.exportBundle(stopped, folder, ones(1, 12)), ...
                'patworks:io:NonconvergedEM');
            testCase.verifyFalse(isfolder(folder));
        end

        function optInRecordsTheStoppedImputation(testCase)
            [X, gapped, y] = gappedData();
            stopped = fit(patworks.regression.PLS(NumComponents=2, MissingX="em", ...
                MaxIterations=2), gapped, y);
            testCase.assumeFalse(stopped.Converged);
            report = patworks.io.exportModel(stopped, fullfile(testCase.Folder, "stopped.py"), ...
                AllowNonconvergedEM=true);
            testCase.verifyEqual(numel(report.EM), 1);
            testCase.verifyFalse(report.EM.Converged);
            testCase.verifyEqual(report.EM.MissingX, "em");
            testCase.verifyEqual(report.EM.TerminationReason, "maximum-iterations");
            testCase.verifyEqual(report.EM.NumIterations, 2);
            testCase.verifyEqual(report.EM.LastRelativeChange, stopped.LastRelativeChange);
            testCase.verifyEqual(report.EM.NumMissing, nnz(isnan(gapped)));
            % A model loaded from 1.1.0 reads NaN for the last update.
            legacy = patworks.io.exportModel(withoutEMDiagnostics(stopped), ...
                fullfile(testCase.Folder, "legacy.py"), AllowNonconvergedEM=true);
            testCase.verifyFalse(legacy.EM.Converged);
            testCase.verifyTrue(isnan(legacy.EM.LastRelativeChange));

            folder = fullfile(testCase.Folder, "stopped");
            info = patworks.io.exportBundle(stopped, folder, X(1:3, :), AllowNonconvergedEM=true);
            testCase.verifyFalse(info.EM.Converged);
            manifest = jsondecode(fileread(fullfile(folder, "manifest.json")));
            testCase.verifyFalse(manifest.EM.Converged);
            testCase.verifyEqual(string(manifest.EM.TerminationReason), "maximum-iterations");
            testCase.verifyFalse(manifest.MissingInputs);
            testCase.verifyTrue(contains(string(fileread(fullfile(folder, "README.md"))), ...
                "did not converge"));
        end

        function everyExportRecordsItsEMStages(testCase)
            [X, gapped, y] = gappedData();
            converged = fit(patworks.regression.PLS(NumComponents=2, MissingX="em", ...
                MaxIterations=5000), gapped, y);
            testCase.assumeTrue(converged.Converged);
            report = patworks.io.exportModel(converged, fullfile(testCase.Folder, "em.py"));
            testCase.verifyTrue(report.EM.Converged);
            testCase.verifyEqual(report.EM.TerminationReason, "relative-change");
            plain = patworks.io.exportModel(fit(patworks.regression.PLS(NumComponents=2), X, y), ...
                fullfile(testCase.Folder, "plain.py"));
            testCase.verifyEmpty(plain.EM);
            folder = fullfile(testCase.Folder, "em");
            patworks.io.exportBundle(converged, folder, X(1:2, :));
            manifest = jsondecode(fileread(fullfile(folder, "manifest.json")));
            testCase.verifyTrue(manifest.EM.Converged);
        end

        function emCalibrationRowsAreCompletedFromTheImputedValues(testCase)
            [~, gapped, y] = gappedData();
            model = fit(patworks.regression.PLS(NumComponents=2, MissingX="em", ...
                MaxIterations=5000), gapped, y);
            testCase.assumeTrue(model.Converged);
            completed = gapped;
            completed(model.MissingIndices) = model.ImputedValues;
            raw = patworks.io.exportModel(model, fullfile(testCase.Folder, "raw.py"), ...
                CalibrationX=gapped);
            full = patworks.io.exportModel(model, fullfile(testCase.Folder, "full.py"), ...
                CalibrationX=completed);
            testCase.verifyNotEmpty(raw.Domain);
            testCase.verifyEqual(raw.Domain, full.Domain);
            testCase.verifyEqual(string(fileread(raw.File)), string(fileread(full.File)));
            % NaN anywhere else cannot be completed.
            moved = completed;
            moved(find(~isnan(gapped), 1)) = NaN;
            testCase.verifyError(@() patworks.io.exportModel(model, ...
                fullfile(testCase.Folder, "moved.py"), CalibrationX=moved), ...
                'patworks:io:ExportCalibrationMissing');
            % An EM step inside a pipeline imputes in its own input space.
            piped = fit(patworks.Pipeline({patworks.regression.PLS(NumComponents=2, ...
                MissingX="em", MaxIterations=5000)}), gapped, y);
            testCase.verifyError(@() patworks.io.exportModel(piped, ...
                fullfile(testCase.Folder, "piped.py"), CalibrationX=gapped), ...
                'patworks:io:ExportCalibrationMissing');
            testCase.verifyError(@() patworks.io.exportModel(model, ...
                fullfile(testCase.Folder, "inf.py"), CalibrationX=[completed(1:end-1, :); ...
                Inf(1, size(completed, 2))]), 'patworks:io:ExportCalibration');
        end

        function leadingImputerAcceptsRawRowsWithGaps(testCase)
            [X, gapped, y] = gappedData();
            meta = struct('XAxis', 1:size(X, 2), 'XAxisUnits', "nm");
            imputer = patworks.preprocessing.FittedImputer(Strategy="median");
            pls = patworks.regression.PLS(NumComponents=2);
            model = fit(patworks.Pipeline({patworks.io.FeatureSchema(Alignment="reorder"), ...
                imputer, patworks.preprocessing.SNV(), pls}), gapped, y, Metadata=meta);
            probes = X(1:4, :) + .01;
            probes(1, 3) = NaN;
            probes(4, [1 12]) = NaN;
            folder = fullfile(testCase.Folder, "gapped");
            info = patworks.io.exportBundle(model, folder, probes, Metadata=meta, ...
                CalibrationX=gapped, CalibrationMetadata=meta);
            testCase.verifyTrue(info.MissingInputs);
            testCase.verifyNotEmpty(info.Domain);
            testCase.verifyEmpty(info.EM);
            reference = string(fileread(fullfile(folder, "reference.tsv")));
            testCase.verifyTrue(contains(reference, "NaN"));
            python = string(fileread(fullfile(folder, "Calibration.py")));
            testCase.verifyFalse(contains(python, "x = _checked([float(v) for v in values])"));
            % NaN passes the input guard, Inf does not (executed on CI by
            % PortableExportRuntimeTest).
            testCase.verifySubstring(python, "if any(math.isinf(v) for v in x):");
            java = string(fileread(fullfile(folder, "Calibration.java")));
            testCase.verifySubstring(java, "for (double v : x) if (Double.isInfinite(v))");
            testCase.verifyEqual(string({info.Checks.File}), ...
                ["reference.tsv", "invalid-header.tsv", "reversed.tsv", "nonfinite.tsv"]);
            infinite = probes;
            infinite(2, 4) = Inf;
            testCase.verifyError(@() predict(model, infinite, Metadata=meta), ...
                'patworks:preprocessing:InvalidMissingData');
            testCase.verifyTrue(contains(string(fileread(fullfile(folder, "verify.py"))), "GAPS = True"));
            testCase.verifyTrue(contains(string(fileread(fullfile(folder, "Verify.java"))), ...
                "GAPS = true"));
            testCase.verifyTrue(contains(string(fileread(fullfile(folder, "README.md"))), ...
                "NaN for a missing channel"));
            % Expected outputs are MATLAB's predictions of the gapped rows.
            lines = splitlines(strtrim(reference));
            values = str2double(split(lines(5:end), char(9)));
            testCase.verifyEqual(values(:, size(X, 2) + 1), predict(model, probes, Metadata=meta), ...
                AbsTol=1e-12, RelTol=1e-12);

            % The bare imputer pipeline (no schema) exports as well.
            bare = fit(patworks.Pipeline({imputer, pls}), gapped, y);
            report = patworks.io.exportModel(bare, fullfile(testCase.Folder, "bare.py"), ...
                CalibrationX=gapped);
            testCase.verifyNotEmpty(report.Domain);
        end

        function schemaThenImputerPipelineAcceptsGaps(testCase)
            % FeatureSchema checks identities only: NaN reaches the imputer
            % after it, and a schema before any other step still refuses NaN.
            [X, gapped, y] = gappedData();
            meta = struct('XAxis', 1:size(X, 2));
            schema = patworks.io.FeatureSchema();
            imputed = fit(patworks.Pipeline({schema, patworks.preprocessing.FittedImputer(), ...
                patworks.regression.PLS(NumComponents=2)}), gapped, y, Metadata=meta);
            bare = fit(patworks.Pipeline({patworks.preprocessing.FittedImputer(), ...
                patworks.regression.PLS(NumComponents=2)}), gapped, y);
            testCase.verifyEqual(predict(imputed, gapped, Metadata=meta), predict(bare, gapped), ...
                AbsTol=1e-12, RelTol=1e-12);
            testCase.verifyError(@() fit(patworks.Pipeline({schema, patworks.preprocessing.SNV(), ...
                patworks.regression.PLS(NumComponents=2)}), gapped, y, Metadata=meta), ?MException);
            plain = fit(patworks.Pipeline({schema, patworks.regression.PLS(NumComponents=2)}), ...
                X, y, Metadata=meta);
            testCase.verifyError(@() predict(plain, gapped, Metadata=meta), ?MException);
            % latentDiagnostics lets NaN reach the leading imputer only.
            withSchema = patworks.diagnostics.latentDiagnostics(imputed, gapped, Metadata=meta, ...
                XTest=gapped(1:3, :), TestMetadata=meta);
            alone = patworks.diagnostics.latentDiagnostics(bare, gapped, XTest=gapped(1:3, :));
            testCase.verifyEqual(withSchema.Calibration.Q, alone.Calibration.Q, AbsTol=1e-12, RelTol=1e-12);
            testCase.verifyEqual(withSchema.Test.T2, alone.Test.T2, AbsTol=1e-12, RelTol=1e-12);
            testCase.verifyError(@() patworks.diagnostics.latentDiagnostics(plain, gapped, ...
                Metadata=meta), 'MATLAB:validators:mustBeFinite');
        end

        function gapsAreRefusedWithoutALeadingImputer(testCase)
            [X, gapped, y] = gappedData();
            model = fit(patworks.regression.PLS(NumComponents=2), X, y);
            probes = X(1:2, :);
            probes(1, 2) = NaN;
            folder = fullfile(testCase.Folder, "refused");
            testCase.verifyError(@() patworks.io.exportBundle(model, folder, probes), ...
                'patworks:io:ExportProbes');
            imputed = fit(patworks.Pipeline({patworks.preprocessing.FittedImputer(), ...
                patworks.regression.PLS(NumComponents=2)}), gapped, y);
            infinite = X(1:2, :);
            infinite(2, 4) = Inf;
            testCase.verifyError(@() patworks.io.exportBundle(imputed, folder, infinite), ...
                'patworks:io:ExportProbes');
            testCase.verifyFalse(isfolder(folder));
            testCase.verifyError(@() patworks.io.exportModel(model, ...
                fullfile(testCase.Folder, "plain.py"), CalibrationX=gapped), ...
                'patworks:io:ExportCalibrationMissing');
            % The imputer must still come first (after an optional schema).
            late = fit(patworks.Pipeline({patworks.preprocessing.MeanCenter(), ...
                patworks.preprocessing.FittedImputer(), patworks.regression.PLS(NumComponents=2)}), X, y);
            testCase.verifyError(@() patworks.io.exportModel(late, ...
                fullfile(testCase.Folder, "late.py")), 'patworks:io:UnsupportedExport');
        end
    end
end

function [X, gapped, y] = gappedData()
    % Low-rank spectra with 8 % of the entries removed at fixed positions.
    i = (1:40)';
    j = 1:12;
    X = 1 + sin(i/5)*cos(j/3) + .5*cos(i/7)*sin(j/4) + .01*sin(i*j);
    y = sin(i/5) + .3*cos(i/7);
    gapped = X;
    gapped(mod((1:numel(X))*7919, 97) < 8) = NaN;
    gapped(:, 1) = X(:, 1);   % one complete channel
end
