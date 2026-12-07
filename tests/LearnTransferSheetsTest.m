classdef LearnTransferSheetsTest < matlab.unittest.TestCase
    %LearnTransferSheetsTest - Verify the calibration-transfer lessons
    %   tabletsCalibrationTransfer compares mapping and projection transfer
    %   methods on the tablet study; cornTransferWithoutStandards compares
    %   DOP and di-PLS with standards-based GLSW and PDS on corn. The
    %   structure tests read the sheet text. The integration tests run the
    %   sheets and check what each method was allowed to learn from: the
    %   corn tests use the synthetic corn fixture (tests/+learnstructuredtest)
    %   and change data a method must not see.

    properties (TestParameter)
        sheet = {"tabletsCalibrationTransfer", "cornTransferWithoutStandards"}
    end

    methods (TestClassSetup)
        function addSource(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function sheetsAreStructuredLiveScripts(testCase, sheet)
            contents = fileread(sheetFile(sheet));
            sections = regexp(contents, '(?m)^%\[text\] ## (?!Recap\s*$)', 'match');  % lesson sections; the Recap is outline

            testCase.verifyTrue(startsWith(contents, '%[text] # '));
            testCase.verifyGreaterThanOrEqual(numel(sections), 5);
            testCase.verifyLessThanOrEqual(numel(sections), 10);
            testCase.verifyNotEmpty(regexp(contents, '(?m)^%\[text\] ## Try this', 'once'));
            testCase.verifyTrue(contains(contents, 'patworks.datasets.load("'));
            testCase.verifyTrue(contains(contents, "learnResult = struct('Name', """ + sheet + """"));
            testCase.verifyFalse(contains(contents, ["onCleanup", "restoreSession", "learnFigures", "loadStudy("]));
            testCase.verifyEmpty(regexp(contents, '(?m)^\s*(clear\s+all|close\s+all|addpath\s*\(|cd\s*\()', 'once'));
            testCase.verifyEmpty(regexp(contents, '[A-Za-z]:[\\/]', 'once'));
            testCase.verifyEmpty(regexp(contents, '(?m)^function\s', 'once'));
            testCase.verifyNotEmpty(regexp(contents, ['%\[appendix\]\{"version":"1.0"\}\s*%---\s*' ...
                '%\[metadata:view\]\s*%   data: \{"layout":"inline"\}\s*%---\s*$'], 'once'));
        end
    end

    methods (Test, TestTags = {'Integration', 'Learn'})
        function tabletStandardsStayOutOfThePrimaryCalibration(testCase)
            w = runSheet(testCase, "tabletsCalibrationTransfer");
            metrics = w.learnResult.Metrics;

            testCase.verifyEqual(w.primaryCal.NumSamples, 155);
            testCase.verifyEmpty(intersect(string(w.primaryCal.SampleID), string(w.std1.SampleID)));
            testCase.verifyEqual(string(w.std2.SampleID), string(w.std1.SampleID));
            testCase.verifyEqual(size(w.primaryModel.Steps{end}.XScores, 1), 155);
            testCase.verifyEqual(size(w.topModel.Steps{end}.XScores, 1), 155);
            testCase.verifyEqual(w.test2.NumSamples, 460);
            testCase.verifyEqual(w.test2.Y, w.test1.Y);

            % Every map and projection learned from the 40 paired standards.
            for k = 1:numel(w.maps)
                testCase.verifyTrue(w.maps{k}.SourceProvided);
            end
            testCase.verifyTrue(w.top.SourceProvided);
            testCase.verifySize(w.top.XLoadings, [w.std1.NumVariables 3]);
            testCase.verifySize(w.epo.VExternal, [w.std1.NumVariables 3]);
            testCase.verifyEqual(w.epo.MeanX, mean(w.primaryCal.X, 1), AbsTol=1e-12);

            rmsep = [metrics.Instrument1RMSEP, metrics.UncorrectedRMSEP, metrics.DSRMSEP, ...
                metrics.PDSRMSEP, metrics.DWPDSRMSEP, metrics.PDSNoBackgroundRMSEP, ...
                metrics.SSTRMSEP, metrics.CCARMSEP, metrics.TOPRMSEP, metrics.EPORMSEP];
            testCase.verifyTrue(all(isfinite(rmsep) & rmsep > 0));
            testCase.verifyTrue(all(isfinite(w.curve) & w.curve > 0, 'all'));
            testCase.verifyEqual(w.curve(end, 1), metrics.PDSRMSEP, RelTol=1e-10);
            testCase.verifyGreaterThan(metrics.UncorrectedRMSEP, metrics.Instrument1RMSEP);
            testCase.verifyLessThan(metrics.BestMapRMSEP, metrics.UncorrectedRMSEP);
            testCase.verifyTrue(ismember(metrics.BestMap, w.mapNames));
            testCase.verifyLessThan(metrics.SpectralRMSAfter, metrics.SpectralRMSBefore);
            verifyResult(testCase, w, "tabletsCalibrationTransfer", 3);
        end

        function cornSheetRunsOnTheStudy(testCase)
            w = runSheet(testCase, "cornTransferWithoutStandards");
            metrics = w.learnResult.Metrics;
            corrected = [metrics.BiasCorrectionRMSEP, metrics.DOPRMSEP, metrics.CentringRMSEP, ...
                metrics.DIPLSRMSEP, metrics.GLSWRMSEP, metrics.PDSRMSEP];

            testCase.verifyEqual([metrics.CalibrationRows, metrics.NewInstrumentRows, metrics.TestRows], ...
                [40 20 20]);
            testCase.verifyTrue(all(isfinite(corrected) & corrected > 0));
            testCase.verifyLessThan(corrected, metrics.UncorrectedRMSEP);
            testCase.verifyEqual(metrics.DOPKernelScale, 0.1);
            verifyResult(testCase, w, "cornTransferWithoutStandards", 3);
        end

        function cornMethodsSeeOnlyTheirOwnData(testCase)
            data = learnstructuredtest.cornData();
            useCornFixture(testCase, data);
            first = runSheet(testCase, "cornTransferWithoutStandards");
            verifyResult(testCase, first, "cornTransferWithoutStandards", 3);
            testCase.verifyEqual(first.dop.VirtualStandards, ...
                kernelAverages(first.mp5New.Y(:, 1), data.Blocks.m5(1:40, :), data.Responses(1:40, 1), 0.1), ...
                AbsTol=1e-10);

            % The m5 spectra of samples 41-60 are the standards' partners:
            % only GLSW and PDS may depend on them.
            changed = data;
            changed.Blocks.m5(41:60, :) = 1.3*changed.Blocks.m5(41:60, :) + 0.2;
            changed.X = changed.Blocks.m5;
            learnstructuredtest.demoData('corn', changed);
            partners = runSheet(testCase, "cornTransferWithoutStandards");
            verifySameFit(testCase, first, partners, ["bias", "dop", "dipls", "master"]);
            testCase.verifyGreaterThan(max(abs(partners.pds.T - first.pds.T), [], 'all'), 1e-6);

            % The moisture values of samples 41-60 are references for bias
            % correction and DOP only: di-PLS must not depend on them.
            changed = data;
            changed.Responses(41:60, 1) = changed.Responses(41:60, 1) + 0.5;
            changed.y(41:60) = changed.y(41:60) + 0.5;
            learnstructuredtest.demoData('corn', changed);
            references = runSheet(testCase, "cornTransferWithoutStandards");
            verifySameFit(testCase, first, references, ["dipls", "standards", "master"]);
            testCase.verifyGreaterThan(max(abs(references.dop.VirtualStandards - ...
                first.dop.VirtualStandards), [], 'all'), 1e-6);

            % Nothing may learn from the test samples 61-80.
            learnstructuredtest.demoData('corn', learnstructuredtest.perturbCornHoldout(data));
            holdout = runSheet(testCase, "cornTransferWithoutStandards");
            verifySameFit(testCase, first, holdout, ["bias", "dop", "dipls", "standards", "master"]);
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

function verifySameFit(testCase, first, second, parts)
    tolerance = 1e-10;
    if ismember("master", parts)
        testCase.verifyEqual(second.master.Steps{end}.Coef, first.master.Steps{end}.Coef, AbsTol=tolerance);
    end
    if ismember("bias", parts)
        testCase.verifyEqual(second.offset, first.offset, AbsTol=tolerance);
    end
    if ismember("dop", parts)
        testCase.verifyEqual(second.dop.VirtualStandards, first.dop.VirtualStandards, AbsTol=tolerance);
        testCase.verifyEqual(abs(second.dop.XLoadings), abs(first.dop.XLoadings), AbsTol=1e-8);
    end
    if ismember("dipls", parts)
        testCase.verifyEqual(second.centring.Coef, first.centring.Coef, AbsTol=tolerance);
        testCase.verifyEqual(second.dipls.Coef, first.dipls.Coef, AbsTol=1e-8);
    end
    if ismember("standards", parts)
        testCase.verifyEqual(second.pds.T, first.pds.T, AbsTol=tolerance);
        testCase.verifyEqual(second.pds.Bias, first.pds.Bias, AbsTol=tolerance);
        testCase.verifyEqual(second.glsw.Attenuations, first.glsw.Attenuations, AbsTol=tolerance);
    end
end

function averages = kernelAverages(y, X, yCalibration, width)
    % Nadaraya-Watson estimate of the calibration spectrum at each y.
    averages = zeros(numel(y), size(X, 2));
    for row = 1:numel(y)
        weights = exp(-(y(row) - yCalibration).^2 / (2*width^2));
        averages(row, :) = (weights.'*X) / sum(weights);
    end
end

function useCornFixture(testCase, data)
    % Route patworks.datasets.load("corn") to the synthetic fixture.
    root = fileparts(fileparts(mfilename('fullpath')));
    testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tests')));
    testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
        fullfile(root, 'tests', '+learnstructuredtest', 'shadow')));
    clear patworks.datasets.loadStudy
    testCase.addTeardown(@clearStudyLoader);
    testCase.addTeardown(@() learnstructuredtest.demoData());
    testCase.assertEqual(string(which('patworks.datasets.loadStudy')), ...
        string(fullfile(root, 'tests', '+learnstructuredtest', 'shadow', ...
        '+patworks', '+datasets', 'loadStudy.m')));
    learnstructuredtest.demoData('corn', data);
end

function clearStudyLoader()
    clear patworks.datasets.loadStudy
end

function w = runSheet(testCase, name)
    % Run the sheet and return its variables; the caller's path, random
    % stream and figures must be left alone.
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

function closeCreated(original)
    figures = findall(groot, 'Type', 'figure');
    for index = 1:numel(figures)
        if ~any(figures(index) == original)
            delete(figures(index));
        end
    end
end
