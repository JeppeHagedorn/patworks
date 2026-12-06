classdef ApiAliasTest < matlab.unittest.TestCase
    %ApiAliasTest - Deprecated names of 0.20 keep working; those of 0.19 are gone
    %   Every option renamed in 0.20 still accepts its old name: the old
    %   name gives the same result as the new one, warns
    %   patworks:deprecated:<Old> exactly once per session, and errors with
    %   patworks:arguments:AliasConflict when both names are given with
    %   different values. Old property names read the new values without a
    %   warning. Cases whose function needs real work after the options are
    %   resolved (reports, toolbox bridges) check the warning by turning it
    %   into an error, which is raised before any work starts.
    %
    %   The names that 0.19 deprecated were removed in 0.20. For a sample of
    %   them (options, option-and-property pairs, a plot target, hidden
    %   fitted-property aliases) the tests check that the old option name is
    %   rejected before any PATworks code runs while the same call with the
    %   new name runs, and that the old property no longer exists. Data are
    %   tiny so the class runs in seconds.

    properties (TestParameter)
        OptionCase = ApiAliasTest.optionCases()
        PropertyCase = ApiAliasTest.propertyCases()
        RemovedOptionCase = ApiAliasTest.removedOptionCases()
        RemovedPropertyCase = ApiAliasTest.removedPropertyCases()
    end

    methods (TestMethodSetup)
        function resetDeprecationWarnings(testCase)
            patworks.internal.deprecationWarning("reset");
            testCase.addTeardown(@() patworks.internal.deprecationWarning("reset"));
        end
    end

    methods (Test)
        function oldOptionNameIsAnAlias(testCase, OptionCase)
            c = OptionCase;
            id = char("patworks:deprecated:" + c.Old);
            if isempty(c.Result)
                state = warning('error', id);
                restore = onCleanup(@() warning(state));
                testCase.verifyError(@() c.Call({c.Old, c.Value}), id);
                clear restore
            else
                withNew = c.Call({c.New, c.Value});
                withOld = testCase.verifyWarning(@() c.Call({c.Old, c.Value}), id);
                testCase.verifyEqual(c.Result(withOld), c.Result(withNew));
                % Once per session: a second use is silent (as an error it would throw).
                state = warning('error', id);
                restore = onCleanup(@() warning(state));
                c.Call({c.Old, c.Value});
                clear restore
            end
            testCase.verifyError(@() c.Call({c.New, c.Other, c.Old, c.Value}), ...
                'patworks:arguments:AliasConflict');
        end

        function oldPropertyNameReadsTheNewValue(testCase, PropertyCase)
            c = PropertyCase;
            object = c.Make();
            testCase.verifyEqual(object.(c.Old), object.(c.New));
            testCase.verifyWarningFree(@() object.(c.Old));
            % findprop is for handle objects; most of these are value classes.
            classInfo = metaclass(object);
            info = findobj(classInfo.PropertyList, 'Name', c.Old);
            testCase.assertNumElements(info, 1);
            testCase.verifyTrue(info.Hidden && info.Dependent);
        end

        function warningTextNamesOwnerOldAndNew(testCase)
            state = warning('error', 'patworks:deprecated:OldName');
            restore = onCleanup(@() warning(state));
            problem = [];
            try
                patworks.internal.deprecationWarning("Owner", "OldName", "NewName");
            catch problem
            end
            clear restore
            testCase.assertNotEmpty(problem);
            testCase.verifyEqual(problem.identifier, 'patworks:deprecated:OldName');
            testCase.verifyEqual(problem.message, 'Owner: OldName is deprecated; use NewName.');
            testCase.verifyWarningFree(@() patworks.internal.deprecationWarning( ...
                "Owner", "OldName", "NewName"));
            testCase.verifyWarning(@() patworks.internal.deprecationWarning( ...
                "Other owner", "OldName", "NewName"), 'patworks:deprecated:OldName');
            patworks.internal.deprecationWarning("reset");
            testCase.verifyWarning(@() patworks.internal.deprecationWarning( ...
                "Owner", "OldName", "NewName"), 'patworks:deprecated:OldName');
        end

        function aliasHelperLeavesOptionsWithoutTheOldName(testCase)
            options = struct('Seed', 0);
            testCase.verifyEqual(patworks.internal.deprecatedOption(options, ...
                "RandomState", "Seed", "Owner", 0), options);
            options.RandomState = 4;
            resolved = testCase.verifyWarning(@() patworks.internal.deprecatedOption( ...
                options, "RandomState", "Seed", "Owner", 0), 'patworks:deprecated:RandomState');
            testCase.verifyEqual(resolved, struct('Seed', 4));
            options.Seed = 4;   % both, same value: accepted
            testCase.verifyEqual(patworks.internal.deprecatedOption(options, ...
                "RandomState", "Seed", "Owner", 0), struct('Seed', 4));
        end

        function axisAsADimensionWasRemoved(testCase)
            % 0.20 removed the 0.19 alias Axis (= Dimension) of the filters
            % and PoissonScaler; Axis now only means axis values.
            % (Passed as a cell so Code Analyzer does not flag the unknown name.)
            dimension = {'Axis', 1};
            samples = {'Axis', "samples"};
            testCase.verifyError(@() patworks.preprocessing.SavGol(dimension{:}), ?MException);
            testCase.verifyError(@() patworks.preprocessing.ModifiedSincFilter(dimension{:}), ?MException);
            testCase.verifyError(@() patworks.preprocessing.PoissonScaler(samples{:}), ?MException);
            testCase.verifyFalse(isprop(patworks.preprocessing.SavGol(), 'Axis'));
            testCase.verifyFalse(isprop(patworks.preprocessing.ModifiedSincFilter(), 'Axis'));
            testCase.verifyFalse(isprop(patworks.preprocessing.PoissonScaler(), 'Axis'));
            smoother = patworks.preprocessing.SavGol(Dimension=1);
            testCase.verifyEqual(smoother.Dimension, 1);
            scaler = patworks.preprocessing.PoissonScaler(Dimension="samples");
            testCase.verifyEqual(scaler.Dimension, "samples");
        end

        function removedOptionNameIsRejected(testCase, RemovedOptionCase)
            % The names 0.19 deprecated are no longer declared, so MATLAB's
            % own argument check rejects them before any PATworks code runs.
            % The control call differs only in the name (or leaves the option
            % out), so the error can only come from the removed name.
            c = RemovedOptionCase;
            if strlength(c.ControlError) == 0
                c.Call(c.NewArguments);
            else
                testCase.verifyError(@() c.Call(c.NewArguments), char(c.ControlError));
            end
            id = char("patworks:deprecated:" + c.Old);
            state = warning('error', id);   % an alias that still warned would throw this
            restore = onCleanup(@() warning(state));
            problem = [];
            try
                c.Call(c.OldArguments);
            catch problem
            end
            clear restore
            testCase.assertNotEmpty(problem, c.Old + " is still accepted.");
            testCase.verifyFalse(startsWith(string(problem.identifier), "patworks:"), ...
                c.Old + " reached PATworks code: " + string(problem.identifier));
        end

        function removedPropertyNameIsGone(testCase, RemovedPropertyCase)
            c = RemovedPropertyCase;
            object = c.Make();
            classInfo = metaclass(object);
            names = string({classInfo.PropertyList.Name});
            testCase.verifyFalse(any(names == c.Old), c.Old + " is still a property.");
            if strlength(c.New) > 0
                testCase.verifyTrue(any(names == c.New), c.New + " is missing.");
            end
        end

        function pqnKeepsItsStoredReferenceSpectrum(testCase)
            % Only the option name ReferenceSpectrum= was removed.
            step = patworks.preprocessing.PQN(Reference=[1 2 3 4]);
            testCase.verifyEqual(step.ReferenceSpectrum, [1 2 3 4]);
        end

        function resultsKeepTheirOldFieldNames(testCase)
            % Result fields are not options: the kernel test still reports
            % Bandwidth next to KernelScale, and predict still reports Alpha.
            [X, ~] = ApiAliasTest.data();
            result = patworks.monitoring.kernelTwoSampleTest(X(1:4, :), X(5:8, :), KernelScale=2);
            testCase.verifyEqual(result.Bandwidth, result.KernelScale);
            [~, details] = ApiAliasTest.surfaceInterval({'Confidence', 0.9});
            testCase.verifyEqual(details.Alpha, 0.1, AbsTol=1e-12);
            testCase.verifyEqual(details.Confidence, 0.9, AbsTol=1e-12);
        end

        function silentSynonymsNeedNoWarning(testCase)
            [X, ~] = ApiAliasTest.data();
            ids = "s" + string(1:8).';
            byNew = patworks.SpectralData(X, SampleIDs=ids);
            byOld = testCase.verifyWarningFree(@() patworks.SpectralData(X, SampleID=ids));
            testCase.verifyEqual(byOld.SampleID, byNew.SampleID);
            testCase.verifyError(@() patworks.SpectralData(X, SampleIDs=ids, ...
                SampleID=flip(ids)), 'patworks:arguments:AliasConflict');

            labels = [1; 1; 1; 1; 2; 2; 2; 2];
            byLabels = patworks.modelSelection.makeSplits(8, Method="stratified", ...
                NumFolds=2, Labels=labels);
            byClasses = testCase.verifyWarningFree(@() patworks.modelSelection.makeSplits(8, ...
                Method="stratified", NumFolds=2, Classes=labels));
            testCase.verifyEqual(byClasses, byLabels);
            testCase.verifyError(@() patworks.modelSelection.makeSplits(8, ...
                Method="stratified", NumFolds=2, Labels=labels, Classes=flip(labels)), ...
                'patworks:arguments:AliasConflict');

            outer = patworks.modelSelection.makeSplits(8, NumFolds=2);
            other = patworks.modelSelection.makeSplits(8, NumFolds=4);
            testCase.verifyError(@() patworks.modelSelection.nestedValidate( ...
                @(Xt, yt, inner, ~) [], X, ApiAliasTest.data2(X), Splits=outer, ...
                OuterSplits=other, NJobs=1), 'patworks:arguments:AliasConflict');
        end

        function newNonDeprecatingAliasesMatch(testCase)
            [X, y] = ApiAliasTest.data();
            pls = fit(patworks.regression.PLS(NumComponents=2, Scale=true), X, y);
            testCase.verifyEqual(pls.XScale, pls.XStd);
            q = fit(patworks.outliers.QResiduals(fit(patworks.decomposition.PCA( ...
                NumComponents=2), X)), X);
            testCase.verifyEqual(q.Limit, q.CriticalValue);
            osc = fit(patworks.preprocessing.OSC(NumComponents=1), X, y);
            testCase.verifyEqual(osc.XLoadings, osc.Loadings);
        end
    end

    methods (Static)
        function [X, y] = data()
            X = [1 2 3 4; 2 1 4 3; 3 5 2 1; 4 3 1 2; 5 4 3 5; 6 6 5 4; 7 5 6 6; 8 7 8 7];
            y = X * [1; 0.5; -0.2; 0.1];
        end

        function y = data2(X)
            y = X * [1; 0.5; -0.2; 0.1];
        end

        function cases = optionCases()
            [X, y] = ApiAliasTest.data();
            R = [y - mean(y), X(:, 1) - mean(X(:, 1))];
            cases = struct();

            % ---- XAxis -> Axis (0.20): the spectral-axis steps
            axisSteps = {
                'RangeSelector', @(a) patworks.preprocessing.RangeSelector(a{:})
                'IndexSelector', @(a) patworks.preprocessing.IndexSelector(a{:})
                'PeakNormalizer', @(a) patworks.preprocessing.PeakNormalizer(a{:})
                'BandNormalizer', @(a) patworks.preprocessing.BandNormalizer(a{:})
                'ConstantBaseline', @(a) patworks.preprocessing.ConstantBaseline(a{:})
                'ReferenceBaseline', @(a) patworks.preprocessing.ReferenceBaseline(a{:})};
            for k = 1:size(axisSteps, 1)
                cases.([axisSteps{k, 1} '_XAxis']) = ApiAliasTest.option(axisSteps{k, 2}, ...
                    "XAxis", "Axis", [10 20 30 40], [1 2 3 4], @(o) o.Axis);
            end
            cases.RangeSelector_XAxisResult = ApiAliasTest.option( ...
                @(a) fitTransform(patworks.preprocessing.RangeSelector(a{:}, Start=15, End=35), X), ...
                "XAxis", "Axis", [10 20 30 40], [40 30 20 10], @(Z) Z);
            T = X(:, 1:2);
            U = [y, X(:, 3)];

            % ---- 0.20: XAxis/XAxisUnits/XAxisLabel/Wavelengths -> Axis/AxisUnits/AxisLabel
            axis4 = [10 20 30 40];
            otherAxis = [1 2 3 4];
            cases.PLSInspector_XAxis = ApiAliasTest.option( ...
                @(a) patworks.inspector.PLSInspector(ApiAliasTest.fittedPLS(), X, y, a{:}), ...
                "XAxis", "Axis", axis4, otherAxis, @(o) o.Axis);
            cases.PCAInspector_XAxis = ApiAliasTest.option( ...
                @(a) patworks.inspector.PCAInspector(ApiAliasTest.fittedPCA(), X, [], a{:}), ...
                "XAxis", "Axis", axis4, otherAxis, @(o) o.Axis);
            cases.PreprocessingInspector_XAxis = ApiAliasTest.option( ...
                @(a) patworks.inspector.PreprocessingInspector(ApiAliasTest.fittedSNV(), X, [], a{:}), ...
                "XAxis", "Axis", axis4, otherAxis, @(o) o.Axis);
            cases.ScreeningInspector_XAxis = ApiAliasTest.option( ...
                @(a) patworks.inspector.ScreeningInspector(struct(), X, y, a{:}), ...
                "XAxis", "Axis", axis4, otherAxis, []);
            cases.createInfluenceExplorer_XAxisLabel = ApiAliasTest.option( ...
                @(a) createInfluenceExplorer(patworks.inspector.PLSInspector(ApiAliasTest.fittedPLS(), X, y), a{:}), ...
                "XAxisLabel", "AxisLabel", "Wavelength (nm)", "Channel", []);
            cases.summarizeWorkflow_XAxis = ApiAliasTest.option( ...
                @(a) patworks.inspector.summarizeWorkflow([], X, y, a{:}), ...
                "XAxis", "Axis", axis4, otherAxis, []);
            cases.summarizeWorkflow_XAxisUnits = ApiAliasTest.option( ...
                @(a) patworks.inspector.summarizeWorkflow([], X, y, a{:}), ...
                "XAxisUnits", "AxisUnits", "nm", "cm^-1", []);
            cases.modelContributions_XAxis = ApiAliasTest.option( ...
                @(a) patworks.inspector.modelContributions(ApiAliasTest.fittedPLS(), X, a{:}), ...
                "XAxis", "Axis", axis4, otherAxis, @(r) r.Axis);
            cases.plotBootstrapCI_XAxis = ApiAliasTest.option( ...
                @(a) patworks.plotting.plotBootstrapCI(struct(), a{:}), "XAxis", "Axis", axis4, ...
                otherAxis, []);
            cases.InfluenceExplorer_XAxis = ApiAliasTest.option( ...
                @(a) patworks.plotting.InfluenceExplorer(ApiAliasTest.fittedPLS(), X, a{:}), ...
                "XAxis", "Axis", axis4, otherAxis, []);
            cases.InfluenceExplorer_XAxisLabel = ApiAliasTest.option( ...
                @(a) patworks.plotting.InfluenceExplorer(ApiAliasTest.fittedPLS(), X, a{:}), ...
                "XAxisLabel", "AxisLabel", "Wavelength (nm)", "Channel", []);
            cases.DetectionPerformancePlot_Wavelengths = ApiAliasTest.option( ...
                @(a) patworks.plotting.DetectionPerformancePlot(struct(), X, a{:}), ...
                "Wavelengths", "Axis", axis4, otherAxis, []);
            cases.plotImportance_XAxis = ApiAliasTest.option( ...
                @(a) patworks.explain.plotImportance(struct(), a{:}), "XAxis", "Axis", axis4, ...
                otherAxis, []);
            cases.propagateSpectralUncertainty_XAxis = ApiAliasTest.option( ...
                @(a) patworks.validation.propagateSpectralUncertainty(ApiAliasTest.fittedPLS(), X, a{:}), ...
                "XAxis", "Axis", axis4, otherAxis, []);
            detection = {
                'iterativeTargetDetection', @(a) patworks.detection.iterativeTargetDetection(X, X(1, :), a{:})
                'applyTargetDetection', @(a) patworks.detection.applyTargetDetection(struct(), X, a{:})
                'scoreTargetTiles', @(a) patworks.detection.scoreTargetTiles(struct(), ones(2, 2, 4), a{:})};
            for k = 1:size(detection, 1)
                cases.([detection{k, 1} '_XAxis']) = ApiAliasTest.option(detection{k, 2}, ...
                    "XAxis", "Axis", axis4, otherAxis, []);
                cases.([detection{k, 1} '_XAxisUnits']) = ApiAliasTest.option(detection{k, 2}, ...
                    "XAxisUnits", "AxisUnits", "nm", "cm^-1", []);
            end

            % ---- 0.20: other names from the 0.19 audit
            cases.iterativeTargetDetection_QConfidence = ApiAliasTest.option( ...
                @(a) patworks.detection.iterativeTargetDetection(X, X(1, :), a{:}), ...
                "QConfidence", "Confidence", 0.99, 0.95, []);
            cases.UMAP_MaxEpochs = ApiAliasTest.option(@(a) patworks.decomposition.UMAP(a{:}), ...
                "MaxEpochs", "MaxIterations", 50, 60, @(o) o.MaxIterations);
            cases.plotMCCVOutliers_ShowMetricsBox = ApiAliasTest.option( ...
                @(a) patworks.plotting.plotMCCVOutliers(struct(), a{:}), "ShowMetricsBox", ...
                "ShowMetrics", true, false, []);
            cases.plotDesignSpace_ShowMetricsBox = ApiAliasTest.option( ...
                @(a) patworks.plotting.plotDesignSpace(struct(), a{:}), "ShowMetricsBox", ...
                "ShowMetrics", true, false, []);
            cases.ResidualDistributionPlot_AddStats = ApiAliasTest.option( ...
                @(a) patworks.plotting.ResidualDistributionPlot(R, a{:}), "AddStats", ...
                "ShowMetrics", true, false, @(o) o.ShowMetrics);
            cases.InnerRelationsPlot_show_ShowStatistics = ApiAliasTest.option( ...
                @(a) show(patworks.plotting.InnerRelationsPlot(T, U), a{:}, Visible="off"), ...
                "ShowStatistics", "ShowMetrics", true, false, []);
            cases.InnerRelationsPlot_render_ShowStatistics = ApiAliasTest.option( ...
                @(a) render(patworks.plotting.InnerRelationsPlot(T, U), [], a{:}), ...
                "ShowStatistics", "ShowMetrics", true, false, []);
        end

        function cases = propertyCases()
            [X, y] = ApiAliasTest.data();
            R = [y - mean(y), X(:, 1) - mean(X(:, 1))];
            pairs = {
                'RangeSelector', @() patworks.preprocessing.RangeSelector(Axis=[10 20 30 40]), 'XAxis', 'Axis'
                'IndexSelector', @() patworks.preprocessing.IndexSelector(Axis=[10 20 30 40]), 'XAxis', 'Axis'
                'PeakNormalizer', @() patworks.preprocessing.PeakNormalizer(Axis=[10 20 30 40]), 'XAxis', 'Axis'
                'BandNormalizer', @() patworks.preprocessing.BandNormalizer(Axis=[10 20 30 40]), 'XAxis', 'Axis'
                'ConstantBaseline', @() patworks.preprocessing.ConstantBaseline(Axis=[10 20 30 40]), 'XAxis', 'Axis'
                'ReferenceBaseline', @() patworks.preprocessing.ReferenceBaseline(Axis=[10 20 30 40]), 'XAxis', 'Axis'
                'PLSInspector', @() patworks.inspector.PLSInspector(ApiAliasTest.fittedPLS(), X, y, Axis=[10 20 30 40]), 'XAxis', 'Axis'
                'PCAInspector', @() patworks.inspector.PCAInspector(ApiAliasTest.fittedPCA(), X, []), 'XAxis', 'Axis'
                'PreprocessingInspector', @() patworks.inspector.PreprocessingInspector(ApiAliasTest.fittedSNV(), X, []), 'XAxis', 'Axis'
                'BatchMonitor', @() fit(patworks.monitoring.BatchMonitor(NumComponents=1), X), 'XAxis', 'Axis'
                'UMAP', @() patworks.decomposition.UMAP(MaxIterations=40), 'MaxEpochs', 'MaxIterations'
                'ResidualDistributionPlot', @() patworks.plotting.ResidualDistributionPlot(R, ShowMetrics=false), 'AddStats', 'ShowMetrics'};
            cases = struct();
            for k = 1:size(pairs, 1)
                cases.(pairs{k, 1} + "_" + pairs{k, 3}) = struct('Make', pairs{k, 2}, ...
                    'Old', pairs{k, 3}, 'New', pairs{k, 4});
            end
        end

        function cases = removedOptionCases()
            % Rows: name, call, old name, its value, new name, its value,
            % control error. A new name '' means there is no replacement:
            % the control call leaves the option out. A control error is the
            % identifier that a placeholder input raises after the arguments
            % block accepted the new name. The rows are options of
            % functions and methods first, then options that were also
            % properties, then a plot target.
            [X, y] = ApiAliasTest.data();
            rows = {
                'makeSplits_Repeats', @(a) patworks.modelSelection.makeSplits(8, a{:}, NumFolds=2), ...
                    'Repeats', 2, 'NumRepeats', 2, ""
                'mccvOutlierMap_NumIterations', @(a) patworks.outliers.mccvOutlierMap(1, X, y, a{:}, NJobs=1), ...
                    'NumIterations', 20, 'NumResamples', 20, ""
                'kernelTwoSampleTest_Bandwidth', @(a) patworks.monitoring.kernelTwoSampleTest(X(1:4, :), X(5:8, :), a{:}), ...
                    'Bandwidth', 2, 'KernelScale', 2, ""
                'ResponseSurfaceModel_predict_Alpha', @(a) ApiAliasTest.surfaceInterval(a), ...
                    'Alpha', 0.1, 'Confidence', 0.9, ""
                'PLSInspector_getRegressionStats_TargetIndex', ...
                    @(a) getRegressionStats(patworks.inspector.PLSInspector(ApiAliasTest.fittedPLS(), X, y), "train", a{:}), ...
                    'TargetIndex', 1, 'Response', 1, ""
                'PLS_Copy', @(a) patworks.regression.PLS(a{:}, NumComponents=2), ...
                    'Copy', true, '', [], ""
                'PLSDA_Copy', @(a) patworks.classification.PLSDA(a{:}), ...
                    'Copy', true, '', [], ""
                'PCA_RandomState', @(a) patworks.decomposition.PCA(a{:}), ...
                    'RandomState', 3, 'Seed', 3, ""
                'AddNoise_RandomState', @(a) patworks.augmentation.AddNoise(a{:}), ...
                    'RandomState', 3, 'Seed', 3, ""
                'SPORT_Components', @(a) patworks.regression.SPORT({[], patworks.preprocessing.SNV()}, a{:}), ...
                    'Components', [1 1], 'NumComponents', [1 1], ""
                'VSN_Tolerance', @(a) patworks.preprocessing.VSN(a{:}), ...
                    'Tolerance', 0.05, 'ResidualTolerance', 0.05, ""
                'ArPLS_Ratio', @(a) patworks.preprocessing.ArPLS(a{:}), ...
                    'Ratio', 0.02, 'Tolerance', 0.02, ""
                'PQN_ReferenceSpectrum', @(a) patworks.preprocessing.PQN(a{:}), ...
                    'ReferenceSpectrum', [1 2 3 4], 'Reference', [1 2 3 4], ""
                'RecursivePLSSelector_Iterations', @(a) patworks.featureSelection.RecursivePLSSelector(a{:}), ...
                    'Iterations', 3, 'MaxIterations', 3, ""
                'BlockScaler_Groups', @(a) patworks.preprocessing.BlockScaler(a{:}), ...
                    'Groups', [1 1 2 2], 'VariableGroups', [1 1 2 2], ""
                % No case for MetadataFunctionTransformer 'Metadata': it is the
                % leading part of the current name MetadataFields, and MATLAB
                % (R2026b) accepted it for that option, with the same effect.
                'plotMCCVOutliers_Axes', @(a) patworks.plotting.plotMCCVOutliers(struct(), a{:}), ...
                    'Axes', [], 'Parent', [], "patworks:plotting:InvalidMCCVResult"};
            cases = struct();
            for k = 1:size(rows, 1)
                newArguments = {};
                if ~isempty(rows{k, 5})
                    newArguments = {rows{k, 5}, rows{k, 6}};
                end
                cases.(rows{k, 1}) = struct('Call', rows{k, 2}, 'Old', string(rows{k, 3}), ...
                    'OldArguments', {{rows{k, 3}, rows{k, 4}}}, 'NewArguments', {newArguments}, ...
                    'ControlError', string(rows{k, 7}));
            end
        end

        function cases = removedPropertyCases()
            % Rows: name, constructor, removed name, name that replaced it
            % ('' for none). Hidden fitted-property aliases first, then
            % properties that echoed a renamed option, then PLS Copy.
            [X, y] = ApiAliasTest.data();
            pairs = {
                'PLS', @() patworks.regression.PLS(), 'NumTargets', 'NumResponses'
                'PLSFitted', @() fit(patworks.regression.PLS(NumComponents=1), X, [y, 2 * y]), 'NumTargets', 'NumResponses'
                'PLSDA', @() patworks.classification.PLSDA(), 'NumTargets', 'NumResponses'
                'PCR', @() patworks.regression.PCR(), 'NumTargets', 'NumResponses'
                'MLR', @() patworks.regression.MLR(), 'NumTargets', 'NumResponses'
                'HuberPLS', @() patworks.regression.HuberPLS(), 'NumTargets', 'NumResponses'
                'RobustPLS', @() patworks.regression.RobustPLS(), 'NumTargets', 'NumResponses'
                'NPLS', @() patworks.multiway.NPLS(), 'NumTargets', 'NumResponses'
                'MLPCA', @() patworks.multiway.MLPCA(), 'NumTargets', 'NumResponses'
                'SplitConformalRegressor', @() patworks.regression.SplitConformalRegressor(), 'NumTargets', 'NumResponses'
                'SparsePCA', @() patworks.decomposition.SparsePCA(), 'Iterations', 'NumIterations'
                'TSNE', @() patworks.decomposition.TSNE(), 'Iterations', 'NumIterations'
                'OSC', @() patworks.preprocessing.OSC(), 'Iterations', 'NumIterations'
                'HuberPLS', @() patworks.regression.HuberPLS(), 'Iterations', 'NumIterations'
                'HuberPLS', @() patworks.regression.HuberPLS(), 'StopReason', 'TerminationReason'
                'MCR', @() patworks.decomposition.MCR(), 'ConvergenceStatus', 'TerminationReason'
                'SparsePCA', @() patworks.decomposition.SparsePCA(), 'ConvergenceStatus', 'TerminationReason'
                'UMAP', @() patworks.decomposition.UMAP(), 'ConvergenceStatus', 'TerminationReason'
                'SIMCA', @() patworks.classification.SIMCA(), 'ComponentsFitted', 'NumComponentsFitted'
                'SPORT', @() patworks.regression.SPORT({[]}), 'ComponentsFitted', 'NumComponentsFitted'
                'BatchMonitor', @() patworks.monitoring.BatchMonitor(), 'QThreshold', 'QLimit'
                'BatchMonitor', @() patworks.monitoring.BatchMonitor(), 'T2Threshold', 'T2Limit'
                'PCA', @() patworks.decomposition.PCA(), 'RandomState', 'Seed'
                'AddNoise', @() patworks.augmentation.AddNoise(Seed=4), 'RandomState', 'Seed'
                'SVMDA', @() patworks.classification.SVMDA(), 'Standardize', 'Scale'
                'SBC', @() patworks.regression.SBC(), 'Ridge', 'Regularization'
                'SPORT', @() patworks.regression.SPORT({[]}, NumComponents=2), 'Components', 'NumComponents'
                'RobustPCA', @() patworks.decomposition.RobustPCA(), 'Cutoff', 'Confidence'
                'RecursivePLSSelector', @() patworks.featureSelection.RecursivePLSSelector(), 'Iterations', 'MaxIterations'
                'MetadataFunctionTransformer', @() patworks.adaptation.MetadataFunctionTransformer(MetadataFields="a"), 'Metadata', 'MetadataFields'
                'BlockScaler', @() patworks.preprocessing.BlockScaler(VariableGroups=[1 1 2 2]), 'Groups', 'VariableGroups'
                'AsLS', @() patworks.preprocessing.AsLS(), 'Penalty', 'Asymmetry'
                'ArPLS', @() patworks.preprocessing.ArPLS(), 'Ratio', 'Tolerance'
                'AirPLS', @() patworks.preprocessing.AirPLS(), 'SolverType', 'Solver'
                'AirPLS', @() patworks.preprocessing.AirPLS(), 'MaxIterAfterWarmstart', 'MaxIterationsAfterWarmStart'
                'WhittakerFilter', @() patworks.preprocessing.WhittakerFilter(), 'SolverType', 'Solver'
                'VSN', @() patworks.preprocessing.VSN(), 'Tolerance', 'ResidualTolerance'
                'PredictionGateway', @() patworks.explain.PredictionGateway(@(Z) Z(:, 1:2), Response=2), 'TargetIndex', 'Response'
                'QQPlot', @() patworks.plotting.QQPlot([y, y]), 'TargetIndex', 'Response'
                'PLS', @() patworks.regression.PLS(), 'Copy', ''};
            cases = struct();
            for k = 1:size(pairs, 1)
                cases.(pairs{k, 1} + "_" + pairs{k, 3}) = struct('Make', pairs{k, 2}, ...
                    'Old', string(pairs{k, 3}), 'New', string(pairs{k, 4}));
            end
        end
    end

    methods (Static, Access = private)
        function c = option(call, old, new, value, other, result)
            c = struct('Call', call, 'Old', string(old), 'New', string(new), ...
                'Value', {value}, 'Other', {other}, 'Result', {result});
        end

        function model = fittedPLS()
            [X, y] = ApiAliasTest.data();
            model = fit(patworks.regression.PLS(NumComponents=2), X, y);
        end

        function model = fittedPCA()
            [X, ~] = ApiAliasTest.data();
            model = fit(patworks.decomposition.PCA(NumComponents=2), X);
        end

        function pipeline = fittedSNV()
            [X, ~] = ApiAliasTest.data();
            pipeline = fit(patworks.Pipeline({patworks.preprocessing.SNV()}), X);
        end

        function [interval, details] = surfaceInterval(args)
            schema = patworks.doe.FactorSchema("Dose", Bounds=[-1 1]);
            runs = table([-1; -1; 0; 0; 1; 1], VariableNames={'Dose'});
            model = patworks.doe.fitResponseSurface(schema, runs, [-2; 0; 0; 2; 2; 4]);
            [~, lower, upper, details] = model.predict(table(0, VariableNames={'Dose'}), args{:});
            interval = [lower, upper];
        end
    end
end
