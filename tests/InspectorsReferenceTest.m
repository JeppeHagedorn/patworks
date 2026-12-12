classdef InspectorsReferenceTest < matlab.unittest.TestCase
    %InspectorsReferenceTest - Check complete pinned PCA and PLS inspectors

    properties (TestParameter)
        inspectorCase
    end

    methods (TestParameterDefinition, Static)
        function inspectorCase = inspectorCases()
            fixtureFile = fullfile(fileparts(mfilename('fullpath')), ...
                'fixtures','inspectors_reference.json');
            if ~isfile(fixtureFile)
                inspectorCase = struct('fixtureMissing',struct('available',false));
                return
            end
            fixture = jsondecode(fileread(fixtureFile));
            inspectorCase = struct();
            for index = 1:numel(fixture.cases)
                entry = fixture.cases(index);
                entry.available = true;
                entry.metadata = fixture.metadata;
                inspectorCase.(entry.name) = entry;
            end
        end
    end

    methods (Test, TestTags = {'Reference','Inspectors'})
        function matchesFullSourceInspectorOutputs(testCase, inspectorCase)
            testCase.assumeTrue(inspectorCase.available, ...
                'Run tools/reference_inspectors.py to generate fixtures.');
            testCase.verifyInspectorCase(inspectorCase);
        end
    end

    methods (Access = private)
        function verifyInspectorCase(testCase, entry)
            testCase.verifyEqual(entry.metadata.sourceCommit, ...
                'd6e26c5bd5e652722e74d242021f8b327de34599');
            testCase.verifyEqual(entry.metadata.ikplsVersion,'6.1.2');
            testCase.verifyEqual(entry.metadata.pcaSolver,'full');
            [model,prefixNames] = InspectorsReferenceTest.makeModel(entry);
            Xfit = InspectorsReferenceTest.unpack(entry.Xfit);
            Yfit = InspectorsReferenceTest.unpack(entry.Yfit);
            model = model.fit(Xfit,Yfit);
            options = struct('Axis',InspectorsReferenceTest.unpack(entry.XAxis), ...
                'Confidence',entry.confidence,'StepNames',prefixNames);
            for index = 2:numel(entry.datasets)
                dataset = entry.datasets(index);
                if strcmp(dataset.name,'test')
                    options.XTest = InspectorsReferenceTest.unpack(dataset.X);
                    options.YTest = InspectorsReferenceTest.unpack(dataset.Y);
                else
                    options.XValidation = InspectorsReferenceTest.unpack(dataset.X);
                    options.YValidation = InspectorsReferenceTest.unpack(dataset.Y);
                end
            end
            optionArguments = namedargs2cell(options);
            Xtrain = InspectorsReferenceTest.unpack(entry.datasets(1).X);
            Ytrain = InspectorsReferenceTest.unpack(entry.datasets(1).Y);
            if strcmp(entry.kind,'pca')
                inspector = patworks.inspector.PCAInspector( ...
                    model,Xtrain,Ytrain,optionArguments{:});
            else
                inspector = patworks.inspector.PLSInspector( ...
                    model,Xtrain,Ytrain,optionArguments{:});
            end
            testCase.verifyTrue(inspector.Model.IsFitted);
            testCase.verifyTrue(inspector.Estimator.IsFitted);
            testCase.verifyEqual(inspector.NumFeatures,entry.numFeatures);
            testCase.verifyEqual(inspector.NumFeaturesIn,entry.numFeatures);
            testCase.verifyEqual(inspector.NumComponents,entry.numComponents);
            testCase.verifyEqual(inspector.NumSamples,jsondecode(entry.numSamplesJson));
            testCase.verifyEqual(inspector.Confidence,entry.confidence);
            implicitAxis = isempty(options.Axis);
            if implicitAxis
                expectedDisp = InspectorsReferenceTest.unpack(entry.displayXAxis) + 1;
                expectedPrep = InspectorsReferenceTest.unpack(entry.preprocessedXAxis) + 1;
                testCase.verifyEqual(double(inspector.Axis(:)),expectedDisp,AbsTol=2e-9,RelTol=5e-9);
                axis = inspector.getPreprocessedXAxis();
                testCase.verifyEqual(double(axis(:)),expectedPrep,AbsTol=2e-9,RelTol=5e-9);
            else
                testCase.compare(inspector.Axis(:),entry.displayXAxis);
                axis = inspector.getPreprocessedXAxis();
                testCase.compare(axis(:),entry.preprocessedXAxis);
            end
            % Upstream reports the limit A(N-1)/(N-A)*F; PATworks (since
            % 1.0) reports the exact new-row limit A(N^2-1)/(N(N-A))*F, the
            % upstream value times (N+1)/N, with N the model's rows.
            n = size(Xfit,1);
            t2Scale = (n+1)/n;
            testCase.verifyEqual(inspector.HotellingT2Limit, ...
                t2Scale*InspectorsReferenceTest.unpack(entry.hotellingT2Limit),AbsTol=2e-9,RelTol=5e-9);
            testCase.compare(inspector.QResidualsLimit,entry.qResidualsLimit);
            testCase.verifySummaryLeaves(inspector.latentSummary(),entry.latentSummary,t2Scale);
            testCase.verifySummaryLeaves(inspector.summary(),entry.summary,t2Scale);

            expectedLoadings = InspectorsReferenceTest.unpack(entry.loadings);
            actualLoadings = inspector.getLatentLoadings();
            signs = sign(sum(double(actualLoadings).*expectedLoadings,1));
            signs(signs == 0) = 1;
            selected = reshape(double(entry.selectedComponents),1,[]);
            testCase.compare(actualLoadings.*signs,entry.loadings);
            testCase.compare(inspector.getLatentExplainedVariance(),entry.xVariance);
            if strcmp(entry.kind,'pca')
                testCase.compare(inspector.getLoadings().*signs,entry.loadings);
                testCase.compare(inspector.getLoadings(selected).*signs(selected), ...
                    entry.selectedLoadings);
                testCase.compare(inspector.getExplainedVarianceRatio(),entry.xVariance);
                testCase.verifyEqual(inspector.Estimator.NumSamples,size(Xfit,1));
            else
                testCase.verifyPLSFactors(inspector,entry,selected,signs);
                testCase.verifyEqual(size(inspector.Estimator.XScores,1),size(Xfit,1));
            end

            for index = 1:numel(entry.datasets)
                dataset = entry.datasets(index);
                raw = inspector.getDataset(dataset.name);
                testCase.compare(raw.X,dataset.X);
                testCase.compare(raw.Y,dataset.Y);
                testCase.compare(inspector.getPreprocessedData(dataset.name), ...
                    dataset.preprocessed);
                testCase.compare(inspector.getLatentScores(dataset.name).*signs, ...
                    dataset.latentScores);
                if strcmp(entry.kind,'pca')
                    testCase.compare(inspector.getScores(dataset.name).*signs, ...
                        dataset.scores);
                else
                    testCase.verifyPLSDataset(inspector,dataset,signs);
                end
            end
            if isempty(prefixNames)
                testCase.verifyEmpty(inspector.Transformer);
            else
                testCase.verifyTrue(inspector.Transformer.IsFitted);
                testCase.verifyEqual(inspector.Transformer.transform(Xtrain), ...
                    inspector.getPreprocessedData(),AbsTol=2e-10,RelTol=2e-9);
            end
            if strcmp(entry.kind,'pls')
                testCase.verifyPLSProperties(inspector,entry);
            end
        end

        function verifyPLSFactors(testCase, inspector, entry, selected, signs)
            testCase.compare(inspector.getXLoadings().*signs,entry.loadings);
            testCase.compare(inspector.getXLoadings(selected).*signs(selected), ...
                entry.selectedLoadings);
            testCase.compare(inspector.getXWeights().*signs,entry.weights);
            testCase.compare(inspector.getXWeights(selected).*signs(selected), ...
                entry.selectedWeights);
            testCase.compare(inspector.getXRotations().*signs,entry.rotations);
            testCase.compare(inspector.getXRotations(selected).*signs(selected), ...
                entry.selectedRotations);
            testCase.compare(inspector.getRegressionCoefficients(),entry.coefficients);
            testCase.compare(inspector.getExplainedXVarianceRatio(),entry.xVariance);
            testCase.compare(inspector.getExplainedYVarianceRatio(),entry.yVariance);
        end

        function verifyPLSDataset(testCase, inspector, dataset, signs)
            testCase.compare(inspector.getXScores(dataset.name).*signs,dataset.scores);
            testCase.compare(inspector.getYScores(dataset.name).*signs,dataset.yScores);
            testCase.compare(inspector.getPredictions(dataset.name),dataset.predictions);
            actualMetrics = [inspector.regressionRMSE(dataset.name); ...
                inspector.regressionR2(dataset.name);inspector.regressionBias(dataset.name)];
            testCase.compare(actualMetrics,dataset.metrics);
            for index = 1:numel(dataset.regressionStats)
                expected = dataset.regressionStats(index);
                actual = inspector.getRegressionStats(dataset.name, ...
                    Response=expected.targetIndex);
                testCase.compare(actual.X,expected.X);
                testCase.compare(actual.YTrue,expected.YTrue);
                testCase.compare(actual.YPred,expected.YPred);
                % Since 1.0 the studentized residual counts the intercept
                % and uses the calibration fit for every split (upstream
                % used n-A and each split's own SSE and T'T). Closed form
                % from the reference residuals and the calibration scores:
                % s^2 = SSE_cal/(n-A-1), h = 1/n + (t-tbar)*inv(Tc'Tc)*(t-tbar)'
                % with Tc the calibration scores centred on their mean tbar
                % (not zero when the inspector's rows are a subset of the
                % model's calibration), e/sqrt(s^2(1-h)) for calibration
                % rows, e/sqrt(s^2(1+h)) for the others.
                residual = InspectorsReferenceTest.unpack(expected.YTrue) - ...
                    InspectorsReferenceTest.unpack(expected.YPred);
                calibration = inspector.getDataset("train");
                calPredictions = inspector.getPredictions("train");
                calResidual = calibration.Y(:,expected.targetIndex)-calPredictions(:,expected.targetIndex);
                Tcal = inspector.getXScores("train");
                t = inspector.getXScores(dataset.name);
                n = size(Tcal,1);
                s2 = sum(calResidual.^2)/(n-inspector.NumComponents-1);
                tbar = mean(Tcal,1);
                Tc = Tcal-tbar;
                h = 1/n + sum(((t-tbar)/(Tc.'*Tc)).*(t-tbar),2);
                % The calibration form applies only when the train split is
                % the model's own calibration set; a subset is treated as new.
                fittedScores = double(inspector.Estimator.XScores);
                isCalibration = isequal(size(fittedScores),size(Tcal)) && ...
                    max(abs(fittedScores-Tcal),[],'all') <= 1e-9*max(abs(fittedScores),[],'all');
                if string(dataset.name) == "train" && isCalibration
                    studentized = residual./sqrt(s2*(1-h));
                else
                    studentized = residual./sqrt(s2*(1+h));
                end
                testCase.verifyEqual(size(actual.Studentized),size(studentized));
                testCase.verifyEqual(double(actual.Studentized),studentized, ...
                    AbsTol=2e-9,RelTol=5e-9);
                testCase.compare(actual.Leverages,expected.Leverages);
            end
        end

        function verifyPLSProperties(testCase, inspector, entry)
            expectedMetrics = InspectorsReferenceTest.unpack(entry.datasets(1).metrics);
            testCase.verifyEqual(inspector.RMSETrain,expectedMetrics(1),AbsTol=2e-10,RelTol=2e-9);
            testCase.verifyEqual(inspector.R2Train,expectedMetrics(2),AbsTol=2e-10,RelTol=2e-9);
            testCase.compare(InspectorsReferenceTest.optionalPair( ...
                inspector.RMSETest,inspector.RMSEVal),entry.optionalRMSE);
            testCase.compare(InspectorsReferenceTest.optionalPair( ...
                inspector.R2Test,inspector.R2Val),entry.optionalR2);
            testCase.verifySummaryLeaves(inspector.regressionSummary(),entry.regressionSummary,1);
            testCase.compare(inspector.LeverageDetector.CriticalValue,entry.leverageCritical);
            % Since 1.0 StudentizedResiduals uses the calibration statistics:
            % on its own (training) rows with Workset=true the values are
            % e/(s*sqrt(1-h)), s^2 = SSE/(n-A-1), h = 1/n + centred score
            % leverage. Recomputed here; the upstream values still pin the
            % residuals (upstream.*sqrt(1-hs) is proportional to e).
            training = inspector.getDataset();
            detector = inspector.StudentizedDetector;
            Z = patworks.outliers.internal.applyPrefix(training.X,detector.Preprocessing,inspector.Metadata);
            T = double(detector.Estimator.transform(Z));
            e = double(training.Y) - double(detector.Estimator.predict(Z));
            n = size(T,1); A = size(T,2);
            C = T-mean(T,1); h = 1/n + sum((C/(C.'*C)).*C,2);
            s = sqrt(sum(e.^2,1)/(n-A-1));
            expected = reshape((e./(s.*sqrt(1-h))).',[],1);
            actual = detector.predictResiduals(training.X,training.Y, ...
                Metadata=inspector.Metadata,Workset=true);
            testCase.verifyEqual(actual,expected,AbsTol=2e-9,RelTol=5e-9);
            testCase.verifyEqual(detector.CriticalValue, ...
                patworks.outliers.internal.linearPercentile(expected,inspector.Confidence), ...
                AbsTol=2e-9,RelTol=5e-9);
            upstream = InspectorsReferenceTest.unpack(entry.studentizedCalibrationStats);
            hs = patworks.outliers.internal.leverage(Z,detector.Estimator);
            ratio = reshape(upstream,size(e,2),[]).'.*sqrt(1-hs)./e;
            for column = 1:size(e,2)
                r = ratio(abs(e(:,column)) > 1e-8*max(abs(e(:))) & isfinite(ratio(:,column)),column);
                testCase.verifyEqual(r,repmat(r(1),size(r)),RelTol=1e-6);
            end
        end

        function verifySummaryLeaves(testCase, actual, leaves, t2Scale)
            for index = 1:numel(leaves)
                parts = split(string(leaves(index).path),'.');
                value = actual;
                for part = 1:numel(parts)
                    subscript = str2double(parts(part));
                    if isnan(subscript)
                        value = value.(parts(part));
                    else
                        value = value(subscript);
                    end
                end
                if parts(end) == "HotellingT2Limit"
                    testCase.verifyEqual(double(value), ...
                        t2Scale*InspectorsReferenceTest.unpack(leaves(index).value), ...
                        AbsTol=2e-9,RelTol=5e-9);
                else
                    testCase.compare(value,leaves(index).value);
                end
            end
        end

        function compare(testCase, actual, packed)
            expected = InspectorsReferenceTest.unpack(packed);
            if isempty(expected)
                testCase.verifyEmpty(actual);
            elseif packed.text
                testCase.verifyEqual(string(actual),expected);
            else
                testCase.verifyEqual(size(actual),size(expected));
                testCase.verifyEqual(double(actual),expected,AbsTol=2e-9,RelTol=5e-9);
            end
        end
    end

    methods (Static, Access = private)
        function [model,names] = makeModel(entry)
            settings = jsondecode(entry.modelOptionsJson);
            if ~strcmp(entry.kind,'pca') && ~isfield(settings,'Scale')
                settings.Scale = true; % fixtures were generated with autoscaling
            end
            options = namedargs2cell(settings);
            if strcmp(entry.kind,'pca')
                model = patworks.decomposition.PCA(options{:});
            else
                model = patworks.regression.PLS(options{:});
            end
            configs = jsondecode(entry.prefixJson);
            names = strings(1,numel(configs));
            steps = cell(1,numel(configs)+1);
            for index = 1:numel(configs)
                if iscell(configs)
                    config = configs{index};
                else
                    config = configs(index);
                end
                names(index) = string(config.Name);
                switch config.Kind
                    case 'StandardScaler'
                        scalerOptions = struct();
                        if isfield(config,'WithMean')
                            scalerOptions.WithMean = config.WithMean;
                        end
                        if isfield(config,'WithStd')
                            scalerOptions.WithStd = config.WithStd;
                        end
                        args = namedargs2cell(scalerOptions);
                        steps{index} = patworks.preprocessing.StandardScaler(args{:});
                    case 'SNV'
                        steps{index} = patworks.preprocessing.SNV();
                    case 'IndexSelector'
                        steps{index} = patworks.preprocessing.IndexSelector( ...
                            Features=config.Features);
                end
            end
            if ~isempty(configs)
                steps{end} = model;
                model = patworks.Pipeline(steps);
            end
        end

        function value = unpack(packed)
            dimensions = double(packed.shape(:).');
            if isempty(dimensions)
                dimensions = [1 1];
            elseif isscalar(dimensions)
                dimensions = [dimensions 1];
            end
            if packed.text
                values = string(packed.data);
            else
                values = double(packed.data);
                values(packed.nanIndices) = NaN;
                values(packed.positiveInfIndices) = Inf;
                values(packed.negativeInfIndices) = -Inf;
            end
            value = reshape(values,dimensions);
        end

        function pair = optionalPair(first, second)
            pair = [NaN;NaN];
            if ~isempty(first)
                pair(1) = first;
            end
            if ~isempty(second)
                pair(2) = second;
            end
        end
    end
end
