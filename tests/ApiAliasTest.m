classdef ApiAliasTest < matlab.unittest.TestCase
    %ApiAliasTest - Deprecated option and property names keep working (0.19, 0.20)
    %   Every renamed option still accepts its old name: the old name gives
    %   the same result as the new one, warns patworks:deprecated:<Old>
    %   exactly once per session, and errors with
    %   patworks:arguments:AliasConflict when both names are given with
    %   different values. Old fitted-property names read the new values
    %   without a warning. Cases whose function needs real work after the
    %   options are resolved (reports, toolbox bridges) check the warning by
    %   turning it into an error, which is raised before any work starts.
    %   Data are tiny so the class runs in seconds.

    properties (TestParameter)
        OptionCase = ApiAliasTest.optionCases()
        PropertyCase = ApiAliasTest.propertyCases()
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

        function copyIsDeprecatedWithoutReplacement(testCase)
            plain = patworks.regression.PLS(NumComponents=2);
            copied = testCase.verifyWarning(@() patworks.regression.PLS(NumComponents=2, ...
                Copy=true), 'patworks:deprecated:Copy');
            testCase.verifyEqual(copied.NumComponents, plain.NumComponents);
            testCase.verifyWarningFree(@() patworks.regression.PLS(NumComponents=2));
            testCase.verifyWarning(@() patworks.classification.PLSDA(Copy=true), ...
                'patworks:deprecated:Copy');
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

            % ---- RandomState -> Seed (classes): the stored seed
            seeded = {
                'PCA', @(a) patworks.decomposition.PCA(a{:})
                'RobustPCA', @(a) patworks.decomposition.RobustPCA(a{:})
                'MCR', @(a) patworks.decomposition.MCR(a{:})
                'TSNE', @(a) patworks.decomposition.TSNE(a{:})
                'UMAP', @(a) patworks.decomposition.UMAP(a{:})
                'RobustPLS', @(a) patworks.regression.RobustPLS(a{:})
                'VSN', @(a) patworks.preprocessing.VSN(a{:})
                'AddNoise', @(a) patworks.augmentation.AddNoise(a{:})
                'BaselineShift', @(a) patworks.augmentation.BaselineShift(a{:})
                'FractionalShift', @(a) patworks.augmentation.FractionalShift(a{:})
                'GaussianBroadening', @(a) patworks.augmentation.GaussianBroadening(a{:})
                'IndexShift', @(a) patworks.augmentation.IndexShift(a{:})
                'ScatterShift', @(a) patworks.augmentation.ScatterShift(a{:})
                'SpectrumScale', @(a) patworks.augmentation.SpectrumScale(a{:})};
            for k = 1:size(seeded, 1)
                cases.([seeded{k, 1} '_RandomState']) = ApiAliasTest.option( ...
                    seeded{k, 2}, "RandomState", "Seed", 3, 5, @(o) o.Seed);
            end
            cases.AddNoise_RandomStateResult = ApiAliasTest.option( ...
                @(a) fitTransform(patworks.augmentation.AddNoise(a{:}, Scale=0.1), X), ...
                "RandomState", "Seed", 3, 5, @(Z) Z);
            cases.bootstrapPLS_RandomState = ApiAliasTest.option( ...
                @(a) patworks.modelSelection.bootstrapPLS(patworks.regression.PLS(NumComponents=1), ...
                X, y, a{:}, NumBootstraps=50, NJobs=1), "RandomState", "Seed", 3, 5, ...
                @(r) r.RegressionCoefficients.Lower);
            cases.bootstrapPCA_RandomState = ApiAliasTest.option( ...
                @(a) patworks.modelSelection.bootstrapPCA(patworks.decomposition.PCA(NumComponents=1), ...
                X, a{:}, NumBootstraps=50, NJobs=1), "RandomState", "Seed", 3, 5, ...
                @(r) r.Loadings.Lower);

            % ---- preprocessing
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
            cases.BlockScaler_Groups = ApiAliasTest.option(@(a) fitTransform(patworks.preprocessing.BlockScaler(a{:}), X), ...
                "Groups", "VariableGroups", [1 1 2 2], [1 2 1 2], @(Z) Z);
            cases.AsLS_Penalty = ApiAliasTest.option(@(a) patworks.preprocessing.AsLS(a{:}), ...
                "Penalty", "Asymmetry", 0.02, 0.05, @(o) o.Asymmetry);
            cases.ArPLS_Ratio = ApiAliasTest.option(@(a) patworks.preprocessing.ArPLS(a{:}), ...
                "Ratio", "Tolerance", 0.02, 0.05, @(o) o.Tolerance);
            whittaker = {
                'AsLS', @(a) patworks.preprocessing.AsLS(a{:})
                'ArPLS', @(a) patworks.preprocessing.ArPLS(a{:})
                'AirPLS', @(a) patworks.preprocessing.AirPLS(a{:})};
            for k = 1:size(whittaker, 1)
                cases.([whittaker{k, 1} '_SolverType']) = ApiAliasTest.option(whittaker{k, 2}, ...
                    "SolverType", "Solver", "banded", "sparse", @(o) o.Solver);
                cases.([whittaker{k, 1} '_MaxIterAfterWarmstart']) = ApiAliasTest.option(whittaker{k, 2}, ...
                    "MaxIterAfterWarmstart", "MaxIterationsAfterWarmStart", 5, 7, ...
                    @(o) o.MaxIterationsAfterWarmStart);
            end
            cases.WhittakerFilter_SolverType = ApiAliasTest.option(@(a) patworks.preprocessing.WhittakerFilter(a{:}), ...
                "SolverType", "Solver", "banded", "sparse", @(o) o.Solver);
            cases.PQN_ReferenceSpectrum = ApiAliasTest.option(@(a) patworks.preprocessing.PQN(a{:}), ...
                "ReferenceSpectrum", "Reference", [1 2 3 4], [4 3 2 1], @(o) o.ReferenceSpectrum);
            cases.VSN_Tolerance = ApiAliasTest.option(@(a) patworks.preprocessing.VSN(a{:}), ...
                "Tolerance", "ResidualTolerance", 0.05, 0.1, @(o) o.ResidualTolerance);

            % ---- models
            cases.SVMDA_Standardize = ApiAliasTest.option(@(a) patworks.classification.SVMDA(a{:}), ...
                "Standardize", "Scale", true, false, @(o) o.Scale);
            cases.SBC_Ridge = ApiAliasTest.option(@(a) patworks.regression.SBC(a{:}), ...
                "Ridge", "Regularization", 0.1, 0.2, @(o) o.Regularization);
            cases.ConsistencyRegressor_Ridge = ApiAliasTest.option(@(a) patworks.regression.ConsistencyRegressor(a{:}), ...
                "Ridge", "Regularization", 1e-3, 1e-2, @(o) o.Regularization);
            cases.StreamingRX_Ridge = ApiAliasTest.option(@(a) patworks.detection.StreamingRX(a{:}), ...
                "Ridge", "Regularization", 1e-5, 1e-4, @(o) o.Regularization);
            cases.SPORT_Components = ApiAliasTest.option( ...
                @(a) patworks.regression.SPORT({[], patworks.preprocessing.SNV()}, a{:}), ...
                "Components", "NumComponents", [1 1], [2 2], @(o) o.NumComponents);
            cases.RobustPCA_Cutoff = ApiAliasTest.option(@(a) patworks.decomposition.RobustPCA(a{:}), ...
                "Cutoff", "Confidence", 0.9, 0.95, @(o) o.Confidence);
            cases.RobustPLS_Cutoff = ApiAliasTest.option(@(a) patworks.regression.RobustPLS(a{:}), ...
                "Cutoff", "Confidence", 0.9, 0.95, @(o) o.Confidence);
            cases.RecursivePLSSelector_Iterations = ApiAliasTest.option( ...
                @(a) patworks.featureSelection.RecursivePLSSelector(a{:}), ...
                "Iterations", "MaxIterations", 3, 4, @(o) o.MaxIterations);
            cases.MetadataFunctionTransformer_Metadata = ApiAliasTest.option( ...
                @(a) patworks.adaptation.MetadataFunctionTransformer(a{:}, Func="addOffset"), ...
                "Metadata", "MetadataFields", "offset", "other", @(o) o.MetadataFields);

            % ---- responses
            twoOutputs = @(Z) [Z(:, 1), 2 * Z(:, 2)];
            cases.PredictionGateway_TargetIndex = ApiAliasTest.option( ...
                @(a) patworks.explain.PredictionGateway(twoOutputs, a{:}), ...
                "TargetIndex", "Response", 2, 1, @(g) predict(g, X));
            legacy = {
                'QQPlot', @(a) patworks.plotting.QQPlot(R, a{:})
                'ResidualDistributionPlot', @(a) patworks.plotting.ResidualDistributionPlot(R, a{:})
                'YResidualsPlot', @(a) patworks.plotting.YResidualsPlot(R, a{:})
                'PredictedVsActualPlot', @(a) patworks.plotting.PredictedVsActualPlot(R, R + 0.1, a{:})};
            for k = 1:size(legacy, 1)
                cases.([legacy{k, 1} '_TargetIndex']) = ApiAliasTest.option(legacy{k, 2}, ...
                    "TargetIndex", "Response", 1, 2, @(o) o.Response);
            end
            cases.OutlierTriagePlot_TargetIndex = ApiAliasTest.option( ...
                @(a) patworks.plotting.OutlierTriagePlot([], X, y, a{:}), "TargetIndex", "Response", 1, 2, []);
            cases.plotResidualControlChart_ResponseIndex = ApiAliasTest.option( ...
                @(a) patworks.plotting.plotResidualControlChart(struct(), a{:}, Visible="off"), ...
                "ResponseIndex", "Response", 1, 2, []);
            cases.limitOfDetection_YColumns = ApiAliasTest.option( ...
                @(a) patworks.metrics.limitOfDetection(ApiAliasTest.fittedPLS(), X, y, a{:}), ...
                "YColumns", "Response", 1, 2, @(r) r.LODMin);
            cases.limitOfDetection_TestSpectra = ApiAliasTest.option( ...
                @(a) patworks.metrics.limitOfDetection(ApiAliasTest.fittedPLS(), X, y, a{:}, YTest=y(1:4)), ...
                "TestSpectra", "XTest", X(1:4, :), X(5:8, :), @(r) r.TestPseudounivariateLOD);
            cases.limitOfDetection_TestResponses = ApiAliasTest.option( ...
                @(a) patworks.metrics.limitOfDetection(ApiAliasTest.fittedPLS(), X, y, a{:}, XTest=X(1:4, :)), ...
                "TestResponses", "YTest", y(1:4), y(5:8), @(r) r.TestPseudounivariateLOD);

            % ---- explanation
            sumModel = @(Z) Z(:, 1) + Z(:, 2);
            bands = {[1 2], [3 4]};
            otherBands = {[1 3], [2 4]};
            cases.permutationImportance_Metric = ApiAliasTest.option( ...
                @(a) patworks.explain.permutationImportance(sumModel, X, y, a{:}, NumRepeats=2), ...
                "Metric", "Scoring", "mse", "mae", @(r) r.Importance);
            cases.permutationImportance_TargetIndex = ApiAliasTest.option( ...
                @(a) patworks.explain.permutationImportance(twoOutputs, X, y, a{:}, NumRepeats=2), ...
                "TargetIndex", "Response", 2, 1, @(r) r.Importance);
            cases.permutationImportance_Groups = ApiAliasTest.option( ...
                @(a) patworks.explain.permutationImportance(sumModel, X, y, a{:}, NumRepeats=2), ...
                "Groups", "VariableGroups", bands, otherBands, @(r) r.Importance);
            cases.permutationImportance_GroupNames = ApiAliasTest.option( ...
                @(a) patworks.explain.permutationImportance(sumModel, X, y, a{:}, NumRepeats=2, ...
                VariableGroups=bands), "GroupNames", "VariableGroupNames", ["a" "b"], ["c" "d"], ...
                @(r) r.VariableGroupNames);
            cases.permutationShapley_Groups = ApiAliasTest.option( ...
                @(a) patworks.explain.permutationShapley(sumModel, X(1:2, :), X(3:6, :), ...
                a{:}, NumPermutations=2), "Groups", "VariableGroups", bands, otherBands, @(r) r.Values);
            cases.permutationShapley_GroupNames = ApiAliasTest.option( ...
                @(a) patworks.explain.permutationShapley(sumModel, X(1:2, :), X(3:6, :), ...
                a{:}, NumPermutations=2, VariableGroups=bands), "GroupNames", "VariableGroupNames", ...
                ["a" "b"], ["c" "d"], @(r) r.VariableGroupNames);
            cases.permutationShapley_TargetIndex = ApiAliasTest.option( ...
                @(a) patworks.explain.permutationShapley(twoOutputs, X(1:2, :), X(3:6, :), ...
                a{:}, NumPermutations=2, VariableGroups=bands), "TargetIndex", "Response", 2, 1, @(r) r.Values);
            cases.partialDependence_Groups = ApiAliasTest.option( ...
                @(a) patworks.explain.partialDependence(sumModel, X, a{:}, Feature=1, NumGridPoints=3), ...
                "Groups", "VariableGroups", {[2 3]}, {[3 4]}, @(r) r.ICE);
            cases.partialDependence_TargetIndex = ApiAliasTest.option( ...
                @(a) patworks.explain.partialDependence(twoOutputs, X, a{:}, Feature=1, NumGridPoints=3), ...
                "TargetIndex", "Response", 2, 1, @(r) r.ICE);
            cases.accumulatedLocalEffects_Groups = ApiAliasTest.option( ...
                @(a) patworks.explain.accumulatedLocalEffects(sumModel, X, a{:}, Feature=1, NumBins=2), ...
                "Groups", "VariableGroups", {[2 3]}, {[3 4]}, @(r) r.Effects);
            cases.accumulatedLocalEffects_TargetIndex = ApiAliasTest.option( ...
                @(a) patworks.explain.accumulatedLocalEffects(twoOutputs, X, a{:}, Feature=1, NumBins=2), ...
                "TargetIndex", "Response", 2, 1, @(r) r.Effects);
            cases.mathworksExplain_Groups = ApiAliasTest.option( ...
                @(a) patworks.explain.mathworksExplain(sumModel, X, X, a{:}), ...
                "Groups", "VariableGroups", {1}, {2}, []);
            cases.mathworksExplain_TargetIndex = ApiAliasTest.option( ...
                @(a) patworks.explain.mathworksExplain(twoOutputs, X, X, a{:}), ...
                "TargetIndex", "Response", 2, 1, []);

            % ---- validation/test sets and inspectors
            inspectors = {
                'PLSInspector', @(a) patworks.inspector.PLSInspector(ApiAliasTest.fittedPLS(), X, y, a{:})
                'PCAInspector', @(a) patworks.inspector.PCAInspector(ApiAliasTest.fittedPCA(), X, [], a{:})
                'PreprocessingInspector', @(a) patworks.inspector.PreprocessingInspector(ApiAliasTest.fittedSNV(), X, [], a{:})};
            for k = 1:size(inspectors, 1)
                make = inspectors{k, 2};
                withY = make;
                if inspectors{k, 1} == "PLSInspector"
                    % A PLS validation set needs its responses.
                    withY = @(a) make([a, {'YValidation', y(1:3)}]);
                end
                cases.([inspectors{k, 1} '_XVal']) = ApiAliasTest.option(withY, ...
                    "XVal", "XValidation", X(1:3, :), X(4:6, :), @(o) o.Datasets.val.X);
                cases.([inspectors{k, 1} '_YVal']) = ApiAliasTest.option( ...
                    @(a) make([{'XValidation', X(1:3, :)}, a]), ...
                    "YVal", "YValidation", y(1:3), y(4:6), @(o) o.Datasets.val.Y);
            end
            cases.PLSInspector_TargetIndex = ApiAliasTest.option( ...
                @(a) getRegressionStats(patworks.inspector.PLSInspector(ApiAliasTest.fittedPLS(), X, y), "train", a{:}), ...
                "TargetIndex", "Response", 1, 2, @(s) s.YPred);
            T = X(:, 1:2);
            U = [y, X(:, 3)];
            innerBase = {'XValidationScores', T(1:3, :), 'YValidationScores', U(1:3, :)};
            inner = @(a) patworks.plotting.InnerRelationsPlot(T, U, a{:});
            cases.InnerRelationsPlot_XValScores = ApiAliasTest.option( ...
                @(a) inner([{'YValidationScores', U(1:3, :)}, a]), "XValScores", "XValidationScores", ...
                T(1:3, :), T(4:6, :), @(o) getData(o));
            cases.InnerRelationsPlot_YValScores = ApiAliasTest.option( ...
                @(a) inner([{'XValidationScores', T(1:3, :)}, a]), "YValScores", "YValidationScores", ...
                U(1:3, :), U(4:6, :), @(o) getData(o));
            cases.InnerRelationsPlot_ValColorBy = ApiAliasTest.option(@(a) inner([innerBase, a]), ...
                "ValColorBy", "ValidationColorBy", (1:3).', (4:6).', @(o) getData(o));
            cases.InnerRelationsPlot_ValAnnotations = ApiAliasTest.option(@(a) inner([innerBase, a]), ...
                "ValAnnotations", "ValidationAnnotations", ["a"; "b"; "c"], ["d"; "e"; "f"], @(o) getData(o));
            cases.InnerRelationsPlot_ValSampleIDs = ApiAliasTest.option(@(a) inner([innerBase, a]), ...
                "ValSampleIDs", "ValidationSampleIDs", ["v1"; "v2"; "v3"], ["w1"; "w2"; "w3"], @(o) getData(o));
            cases.InnerRelationsPlot_ValOriginalRows = ApiAliasTest.option(@(a) inner([innerBase, a]), ...
                "ValOriginalRows", "ValidationOriginalRows", [11; 12; 13], [21; 22; 23], @(o) getData(o));
            cases.writeModelReport_ValidationResult = ApiAliasTest.option( ...
                @(a) patworks.validation.writeModelReport([], X, y, a{:}), ...
                "ValidationResult", "CrossValidation", struct('A', 1), struct('A', 2), []);
            cases.summarizeWorkflow_CVResult = ApiAliasTest.option( ...
                @(a) patworks.inspector.summarizeWorkflow([], X, y, a{:}), ...
                "CVResult", "CrossValidation", struct('A', 1), struct('A', 2), []);

            % ---- resampling, design and plotting targets
            cases.mccvOutlierMap_NumIterations = ApiAliasTest.option( ...
                @(a) patworks.outliers.mccvOutlierMap(1, X, y, a{:}, NJobs=1), ...
                "NumIterations", "NumResamples", 20, 21, @(r) r.MeanAbsError);
            cases.mccvOutlierMap_TrainFraction = ApiAliasTest.option( ...
                @(a) patworks.outliers.mccvOutlierMap(1, X, y, a{:}, NumResamples=20, NJobs=1), ...
                "TrainFraction", "SampleFraction", 0.75, 0.7, @(r) r.MeanAbsError);
            cases.kernelTwoSampleTest_Bandwidth = ApiAliasTest.option( ...
                @(a) patworks.monitoring.kernelTwoSampleTest(X(1:4, :), X(5:8, :), a{:}), ...
                "Bandwidth", "KernelScale", 2, 3, @(r) r.MMD2);
            cases.makeSplits_Repeats = ApiAliasTest.option( ...
                @(a) patworks.modelSelection.makeSplits(8, a{:}, NumFolds=2), ...
                "Repeats", "NumRepeats", 2, 3, @(s) s);
            cases.doe_design_NumTries = ApiAliasTest.option( ...
                @(a) patworks.doe.design(doetest.processSchema(), a{:}, Family="d-optimal", NumRuns=5), ...
                "NumTries", "NumStarts", 2, 3, []);
            cases.ResponseSurfaceModel_predict_Alpha = ApiAliasTest.option( ...
                @(a) ApiAliasTest.surfaceInterval(a), "Alpha", "Confidence", 0.1, 0.8, []);
            cases.plotMCCVOutliers_Axes = ApiAliasTest.option( ...
                @(a) patworks.plotting.plotMCCVOutliers(struct(), a{:}), "Axes", "Parent", [], ...
                1, []);
            cases.plotDesignSpace_Axes = ApiAliasTest.option( ...
                @(a) patworks.plotting.plotDesignSpace(struct(), a{:}), "Axes", "Parent", [], ...
                1, []);
            cases.plotImportance_Axes = ApiAliasTest.option( ...
                @(a) patworks.explain.plotImportance(struct(), a{:}), "Axes", "Parent", [], ...
                1, []);
            cases.plotBootstrapCI_Figure = ApiAliasTest.option( ...
                @(a) patworks.plotting.plotBootstrapCI(struct(), a{:}), "Figure", "Parent", [], ...
                1, []);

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
                'PCA', @() patworks.decomposition.PCA(), 'RandomState', 'Seed'
                'RobustPCA', @() patworks.decomposition.RobustPCA(), 'RandomState', 'Seed'
                'MCR', @() patworks.decomposition.MCR(), 'RandomState', 'Seed'
                'RobustPLS', @() patworks.regression.RobustPLS(), 'RandomState', 'Seed'
                'VSN', @() patworks.preprocessing.VSN(), 'RandomState', 'Seed'
                'AddNoise', @() patworks.augmentation.AddNoise(Seed=4), 'RandomState', 'Seed'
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
                'ResidualDistributionPlot', @() patworks.plotting.ResidualDistributionPlot(R, ShowMetrics=false), 'AddStats', 'ShowMetrics'
                'BlockScaler', @() patworks.preprocessing.BlockScaler(VariableGroups=[1 1 2 2]), 'Groups', 'VariableGroups'
                'AsLS', @() patworks.preprocessing.AsLS(), 'Penalty', 'Asymmetry'
                'ArPLS', @() patworks.preprocessing.ArPLS(), 'Ratio', 'Tolerance'
                'AirPLSSolver', @() patworks.preprocessing.AirPLS(), 'SolverType', 'Solver'
                'AirPLSWarm', @() patworks.preprocessing.AirPLS(), 'MaxIterAfterWarmstart', 'MaxIterationsAfterWarmStart'
                'WhittakerFilter', @() patworks.preprocessing.WhittakerFilter(), 'SolverType', 'Solver'
                'VSNTolerance', @() patworks.preprocessing.VSN(), 'Tolerance', 'ResidualTolerance'
                'SVMDA', @() patworks.classification.SVMDA(), 'Standardize', 'Scale'
                'SBC', @() patworks.regression.SBC(), 'Ridge', 'Regularization'
                'ConsistencyRegressor', @() patworks.regression.ConsistencyRegressor(), 'Ridge', 'Regularization'
                'StreamingRX', @() patworks.detection.StreamingRX(), 'Ridge', 'Regularization'
                'SPORTComponents', @() patworks.regression.SPORT({[]}, NumComponents=2), 'Components', 'NumComponents'
                'SPORTFitted', @() patworks.regression.SPORT({[]}), 'ComponentsFitted', 'NumComponentsFitted'
                'SIMCA', @() patworks.classification.SIMCA(), 'ComponentsFitted', 'NumComponentsFitted'
                'RobustPCACutoff', @() patworks.decomposition.RobustPCA(), 'Cutoff', 'Confidence'
                'RobustPLSCutoff', @() patworks.regression.RobustPLS(), 'Cutoff', 'Confidence'
                'RecursivePLSSelector', @() patworks.featureSelection.RecursivePLSSelector(), 'Iterations', 'MaxIterations'
                'MetadataFunctionTransformer', @() patworks.adaptation.MetadataFunctionTransformer(MetadataFields="a"), 'Metadata', 'MetadataFields'
                'PredictionGateway', @() patworks.explain.PredictionGateway(@(Z) Z(:, 1:2), Response=2), 'TargetIndex', 'Response'
                'QQPlot', @() patworks.plotting.QQPlot([y, y]), 'TargetIndex', 'Response'
                'PLSNumTargets', @() patworks.regression.PLS(), 'NumTargets', 'NumResponses'
                'PLSFittedNumTargets', @() fit(patworks.regression.PLS(NumComponents=1), X, [y, 2 * y]), 'NumTargets', 'NumResponses'
                'PCRNumTargets', @() patworks.regression.PCR(), 'NumTargets', 'NumResponses'
                'MLRNumTargets', @() patworks.regression.MLR(), 'NumTargets', 'NumResponses'
                'HuberPLSNumTargets', @() patworks.regression.HuberPLS(), 'NumTargets', 'NumResponses'
                'RobustPLSNumTargets', @() patworks.regression.RobustPLS(), 'NumTargets', 'NumResponses'
                'NPLSNumTargets', @() patworks.multiway.NPLS(), 'NumTargets', 'NumResponses'
                'MLPCANumTargets', @() patworks.multiway.MLPCA(), 'NumTargets', 'NumResponses'
                'SplitConformalNumTargets', @() patworks.regression.SplitConformalRegressor(), 'NumTargets', 'NumResponses'
                'SparsePCAIterations', @() patworks.decomposition.SparsePCA(), 'Iterations', 'NumIterations'
                'TSNEIterations', @() patworks.decomposition.TSNE(), 'Iterations', 'NumIterations'
                'OSCIterations', @() patworks.preprocessing.OSC(), 'Iterations', 'NumIterations'
                'HuberPLSIterations', @() patworks.regression.HuberPLS(), 'Iterations', 'NumIterations'
                'HuberPLSStopReason', @() patworks.regression.HuberPLS(), 'StopReason', 'TerminationReason'
                'MCRConvergence', @() patworks.decomposition.MCR(), 'ConvergenceStatus', 'TerminationReason'
                'SparsePCAConvergence', @() patworks.decomposition.SparsePCA(), 'ConvergenceStatus', 'TerminationReason'
                'TSNEConvergence', @() patworks.decomposition.TSNE(), 'ConvergenceStatus', 'TerminationReason'
                'UMAPConvergence', @() patworks.decomposition.UMAP(), 'ConvergenceStatus', 'TerminationReason'
                'BatchMonitorQ', @() patworks.monitoring.BatchMonitor(), 'QThreshold', 'QLimit'
                'BatchMonitorT2', @() patworks.monitoring.BatchMonitor(), 'T2Threshold', 'T2Limit'};
            cases = struct();
            for k = 1:size(pairs, 1)
                cases.(pairs{k, 1} + "_" + pairs{k, 3}) = struct('Make', pairs{k, 2}, ...
                    'Old', pairs{k, 3}, 'New', pairs{k, 4});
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

        function interval = surfaceInterval(args)
            schema = patworks.doe.FactorSchema("Dose", Bounds=[-1 1]);
            runs = table([-1; -1; 0; 0; 1; 1], VariableNames={'Dose'});
            model = patworks.doe.fitResponseSurface(schema, runs, [-2; 0; 0; 2; 2; 4]);
            [~, lower, upper] = model.predict(table(0, VariableNames={'Dose'}), args{:});
            interval = [lower, upper];
        end
    end
end
