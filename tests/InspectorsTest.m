classdef InspectorsTest < matlab.unittest.TestCase
    %InspectorsTest - Verify fitted model inspection and native orchestration

    methods (Test)
        function pcaGettersPreserveFittedCalibration(testCase)
            X = [-2 -1;-2 1;2 -1;2 1];
            model = fit(patworks.decomposition.PCA(NumComponents=1),X);
            inspector = patworks.inspector.PCAInspector(model,X+10, ...
                XTest=X+20,Axis=[100 200]);

            testCase.verifyEqual(inspector.getScores(),model.transform(X+10),AbsTol=1e-12);
            testCase.verifyEqual(inspector.getScores('test'),model.transform(X+20),AbsTol=1e-12);
            testCase.verifyEqual(inspector.Estimator.Mean,[0 0],AbsTol=eps);
            testCase.verifyEqual(inspector.Model.Mean,model.Mean,AbsTol=eps);
            testCase.verifyEqual(inspector.NumSamples,struct('train',4,'test',4));
            testCase.verifyEqual(inspector.NumFeatures,2);
            testCase.verifyEqual(inspector.NumFeaturesIn,2);
            testCase.verifyEqual(inspector.Axis,[100 200]);
            testCase.verifyEmpty(inspector.Transformer);
        end

        function pcaSummaryRetainsPercentagesAndThresholdFallback(testCase)
            X = [-3 -1;-3 1;3 -1;3 1];
            model = fit(patworks.decomposition.PCA(NumComponents=1),X);
            inspector = patworks.inspector.PCAInspector(model,X);

            information = inspector.summary();

            testCase.verifyEqual(information.ModelType,'PCA');
            testCase.verifyFalse(information.HasPreprocessing);
            testCase.verifyEqual(information.ExplainedVarianceRatio,0.9,AbsTol=1e-12);
            testCase.verifyEqual(information.CumulativeVariance,0.9,AbsTol=1e-12);
            testCase.verifyEqual(information.PCVariances.PC1,90,AbsTol=1e-12);
            testCase.verifyEqual(information.TotalVariance,90,AbsTol=1e-12);
            testCase.verifyEqual(information.VarianceThresholds.Percent99, ...
                struct('NumComponents',1,'ActualVariance',90),AbsTol=1e-12);
            testCase.verifyEqual(information.HotellingT2Limit,inspector.HotellingT2Limit);
        end

        function latentGettersMatchConcretePCAGetters(testCase)
            [X,~] = InspectorsTest.regressionExample();
            model = fit(patworks.decomposition.PCA(NumComponents=2),X);
            inspector = patworks.inspector.PCAInspector(model,X);

            testCase.verifyEqual(inspector.getLatentScores(),inspector.getScores(),AbsTol=eps);
            testCase.verifyEqual(inspector.getLatentLoadings(),inspector.getLoadings(),AbsTol=eps);
            testCase.verifyEqual(inspector.getLatentExplainedVariance(), ...
                inspector.getExplainedVarianceRatio(),AbsTol=eps);
            testCase.verifyEqual(inspector.getLoadings([2 1]),model.XLoadings(:,[2 1]),AbsTol=eps);
        end

        function selectorsPreserveRawAndTransformedFeatureCoordinates(testCase)
            [X,y] = InspectorsTest.regressionExample();
            pipeline = fit(patworks.Pipeline({ ...
                patworks.preprocessing.IndexSelector(Features=[1 3 4]), ...
                patworks.preprocessing.StandardScaler(), ...
                patworks.decomposition.PCA(NumComponents=2)}),X);
            inspector = patworks.inspector.PCAInspector(pipeline,X,y, ...
                Axis=[100 200 300 400],StepNames=["select" "scale"]);

            testCase.verifyEqual(inspector.getPreprocessedXAxis(),[100 300 400]);
            metadata = inspector.getPreprocessedMetadata();
            testCase.verifyEqual(metadata.XAxis,[100 300 400]);
            testCase.verifyEqual(inspector.Transformer.transform(X), ...
                inspector.getPreprocessedData(),AbsTol=1e-12);
            information = inspector.summary();
            testCase.verifyEqual(string({information.PreprocessingSteps.Name}),["select" "scale"]);
            testCase.verifyEqual(inspector.getDataset().Y,y);
        end

        function missingCoordinatesRestartIndicesAfterSelection(testCase)
            [X,~] = InspectorsTest.regressionExample();
            pipeline = fit(patworks.Pipeline({ ...
                patworks.preprocessing.IndexSelector(Features=[2 4]), ...
                patworks.decomposition.PCA(NumComponents=1)}),X);
            inspector = patworks.inspector.PCAInspector(pipeline,X);

            testCase.verifyEqual(inspector.Axis,1:4);
            testCase.verifyEqual(inspector.getPreprocessedXAxis(),[1 2]);
        end

        function routesMetadataThroughFittedPrefixWithoutRefitting(testCase)
            [X,y] = InspectorsTest.regressionExample();
            metadata = struct('Offset',3);
            pipeline = fit(patworks.Pipeline({support.ContextStep(), ...
                patworks.decomposition.PCA(NumComponents=1)}),X,y,Metadata=metadata);
            inspector = patworks.inspector.PCAInspector( ...
                pipeline,X,y,Metadata=metadata);

            actual = inspector.getPreprocessedData();
            finalMetadata = inspector.getPreprocessedMetadata();

            testCase.verifyEqual(actual,X+mean(y)+3,AbsTol=1e-12);
            testCase.verifyEqual(finalMetadata.Offset,13);
            testCase.verifyEqual(inspector.Preprocessing{1}.Offset,mean(y)+3,AbsTol=1e-12);
        end

        function plsGettersUseObservedResponsesAndAllFactorOrientations(testCase)
            [X,y] = InspectorsTest.regressionExample();
            responses = [y 2*y+cos((1:size(y,1)).')];
            model = fit(patworks.regression.PLS(NumComponents=2),X,responses);
            inspector = patworks.inspector.PLSInspector(model,X,responses, ...
                XTest=X+0.1,YTest=responses+0.2);
            [expectedT,expectedU] = model.transform(X+0.1,responses+0.2);

            testCase.verifyEqual(inspector.getXScores('test'),expectedT,AbsTol=1e-12);
            testCase.verifyEqual(inspector.getYScores('test'),expectedU,AbsTol=1e-12);
            testCase.verifyEqual(inspector.getXLoadings(2),model.XLoadings(:,2),AbsTol=eps);
            testCase.verifyEqual(inspector.getXWeights([2 1]),model.XWeights(:,[2 1]),AbsTol=eps);
            testCase.verifyEqual(inspector.getXRotations(),model.XRotations,AbsTol=eps);
            testCase.verifyEqual(inspector.getRegressionCoefficients(),model.Coef.',AbsTol=eps);
            testCase.verifyEqual(inspector.getExplainedXVarianceRatio(),model.ExplainedXVarianceRatio(:));
            testCase.verifyEqual(inspector.getExplainedYVarianceRatio(),model.ExplainedYVarianceRatio(:));
        end

        function regressionMetricsAverageResponsesUsingSourceDefinitions(testCase)
            [X,y] = InspectorsTest.regressionExample();
            responses = [y 3*y];
            model = fit(patworks.regression.PLS(NumComponents=2),X,responses);
            predicted = model.predict(X);
            observed = predicted+[ones(size(y)) 3*ones(size(y))];
            inspector = patworks.inspector.PLSInspector( ...
                model,X,observed,XTest=X,YTest=observed);

            % Per-response RMSEs are 1 and 3. Since 0.20 the scalar is their
            % mean (2), as patworks.metrics.rmse; the pooled value was sqrt(5).
            testCase.verifyEqual(inspector.RMSETrain,2,AbsTol=1e-12);
            testCase.verifyEqual(inspector.RMSETest,2,AbsTol=1e-12);
            testCase.verifyEqual(inspector.RMSETrain, ...
                patworks.metrics.rmse(observed,predicted),AbsTol=1e-12);
            testCase.verifyEqual(inspector.regressionBias(),-2,AbsTol=1e-12);
            testCase.verifyEqual(inspector.R2Train, ...
                mean(1-[size(X,1) 9*size(X,1)]./sum((observed-mean(observed)).^2)),AbsTol=1e-12);
            testCase.verifyEmpty(inspector.RMSEVal);
            testCase.verifyEmpty(inspector.R2Val);
        end

        function regressionSummaryContainsAllAvailableSplitsAndVarianceTotals(testCase)
            [X,y] = InspectorsTest.regressionExample();
            model = fit(patworks.regression.PLS(NumComponents=2),X,y);
            inspector = patworks.inspector.PLSInspector( ...
                model,X,y,XTest=X+0.1,YTest=y,XValidation=X-0.1,YValidation=y);

            information = inspector.summary();

            testCase.verifyEqual(information.Train.RMSE,inspector.RMSETrain);
            testCase.verifyEqual(information.Test.R2,inspector.R2Test);
            testCase.verifyEqual(information.Val.Bias,inspector.regressionBias('val'));
            testCase.verifyEqual(information.Metrics.RMSE.train,inspector.RMSETrain);
            testCase.verifyEqual(information.TotalXVariance, ...
                100*sum(model.ExplainedXVarianceRatio),AbsTol=eps);
            testCase.verifyEqual(information.TotalYVariance, ...
                100*sum(model.ExplainedYVarianceRatio),AbsTol=eps);
        end

        function regressionStatisticsSelectOnlyRequestedResponse(testCase)
            [X,y] = InspectorsTest.regressionExample();
            responses = [y 2*y+sin((1:size(X,1)).')];
            model = fit(patworks.regression.PLS(NumComponents=2),X,responses);
            inspector = patworks.inspector.PLSInspector(model,X,responses);

            statistics = inspector.getRegressionStats('train',Response=2);
            % Closed form: internally studentized residual of the centred
            % regression on the scores, h = 1/n + t*inv(T'T)*t' and
            % s^2 = SSE/(n-A-1) (the intercept counts as a parameter).
            T = transform(model,X);
            n = size(X,1); A = 2;
            h = 1/n + sum((T/(T.'*T)).*T,2);
            e = responses(:,2)-predict(model,X)*[0;1];
            expected = e./sqrt(sum(e.^2)/(n-A-1)*(1-h));

            testCase.verifyEqual(statistics.Studentized,expected,AbsTol=1e-12);
            testCase.verifyEqual(statistics.Leverages,h-1/n,AbsTol=1e-12);
            % One definition: the inspector gives the detector's values.
            student = inspector.StudentizedDetector.predictResiduals(X,responses,Workset=true);
            allTargets = reshape(student,2,[]).';
            testCase.verifyEqual(statistics.Studentized,allTargets(:,2),AbsTol=1e-12);
            testCase.verifyEqual(statistics.YTrue,responses(:,2));
            testCase.verifySize(statistics.Leverages,[size(X,1) 1]);
        end

        function studentizedResidualOfOneVariablePLSIsOLS(testCase)
            % Closed form: with one predictor, one-LV PLS is the OLS line, so
            % its studentized residuals are the OLS internally studentized
            % residuals e/(s*sqrt(1-H_ii)), H the hat matrix of [1 x] and
            % s^2 = SSE/(n-2).
            x = [0.3; 1.1; 1.9; 2.2; 3.4; 4.1; 4.8; 5.5; 6.9; 7.3; 8.8; 9.6];
            y = 1.5 + 0.8*x + 0.2*sin(3*x);
            model = fit(patworks.regression.PLS(NumComponents=1),x,y);
            inspector = patworks.inspector.PLSInspector(model,x,y);
            statistics = inspector.getRegressionStats('train');
            design = [ones(size(x)) x];
            hat = design/(design.'*design)*design.';
            e = y-hat*y;
            n = numel(x);
            s = sqrt(sum(e.^2)/(n-2));
            testCase.verifyEqual(statistics.Studentized,e./(s*sqrt(1-diag(hat))),AbsTol=1e-11);
        end

        function trainSubsetIsTreatedAsNewRows(testCase)
            % When the "train" split is only part of the model's calibration
            % set, its h and s are not those of the fit, so the calibration
            % form e/(s*sqrt(1-h)) does not apply: every row takes the
            % prediction form e/(s*sqrt(1+h)).
            [X,y] = InspectorsTest.regressionExample();
            model = fit(patworks.regression.PLS(NumComponents=2),X,y);
            subset = 1:12;
            inspector = patworks.inspector.PLSInspector(model,X(subset,:),y(subset));
            statistics = inspector.getRegressionStats('train');
            detector = inspector.StudentizedDetector;
            testCase.verifyEqual(statistics.Studentized, ...
                detector.predictResiduals(X(subset,:),y(subset)),AbsTol=1e-12);
            T = transform(model,X(subset,:));
            n = numel(subset); centre = mean(T,1); C = T-centre;
            h = 1/n + sum(((T-centre)/(C.'*C)).*(T-centre),2);
            e = y(subset)-predict(model,X(subset,:));
            expected = e./sqrt(sum(e.^2)/(n-3)*(1+h));
            testCase.verifyEqual(statistics.Studentized,expected,RelTol=1e-10);
            % The full calibration set keeps the calibration form.
            full = patworks.inspector.PLSInspector(model,X,y).getRegressionStats('train');
            Tf = transform(model,X); hf = 1/18 + sum((Tf/(Tf.'*Tf)).*Tf,2);
            ef = y-predict(model,X);
            testCase.verifyEqual(full.Studentized,ef./sqrt(sum(ef.^2)/(18-3)*(1-hf)),RelTol=1e-10);
        end

        function farNewSampleIsFlaggedNotNaN(testCase)
            % A new sample far outside the calibration space: its leverage
            % uses the calibration T'T (h = 1/n + t*inv(Tcal'Tcal)*t') and
            % its residual e/sqrt(s^2*(1+h)), so it stays finite (the
            % batch-local form gave h > 1 and NaN) and a gross reference
            % error is still flagged.
            [X,y] = InspectorsTest.regressionExample();
            model = fit(patworks.regression.PLS(NumComponents=2),X,y);
            far = X(1,:)+4*(X(1,:)-mean(X,1));
            XTest = [X(2:3,:); far];
            yTest = [y(2:3); predict(model,far)+10*std(y)];
            inspector = patworks.inspector.PLSInspector(model,X,y,XTest=XTest,YTest=yTest);
            statistics = inspector.getRegressionStats('test');
            testCase.verifyTrue(all(isfinite(statistics.Studentized)));
            testCase.verifyGreaterThan(abs(statistics.Studentized(end)),2);
            T = transform(model,X);
            t = transform(model,XTest);
            n = size(X,1);
            calResidual = y-predict(model,X);
            s2 = sum(calResidual.^2)/(n-3);
            h = 1/n + sum((t/(T.'*T)).*t,2);
            e = yTest-predict(model,XTest);
            testCase.verifyEqual(statistics.Studentized,e./sqrt(s2*(1+h)),RelTol=1e-10);
            testCase.verifyEqual(statistics.Studentized, ...
                inspector.StudentizedDetector.predictResiduals(XTest,yTest),RelTol=1e-12);
        end

        function preservesFiniteConstantResponseR2Conventions(testCase)
            X = (1:8).';
            model = fit(patworks.regression.PLS(NumComponents=1),X,ones(8,1));
            perfect = patworks.inspector.PLSInspector(model,X,ones(8,1));
            imperfect = patworks.inspector.PLSInspector(model,X,2*ones(8,1), ...
                XTest=1,YTest=2);

            testCase.verifyEqual(perfect.regressionR2(),1);
            testCase.verifyEqual(imperfect.regressionR2(),0);
            testCase.verifyTrue(isnan(imperfect.regressionR2('test')));
        end

        function validatesFittedModelTypeDatasetAndComponentRequests(testCase)
            [X,y] = InspectorsTest.regressionExample();
            model = fit(patworks.decomposition.PCA(NumComponents=1),X);
            inspector = patworks.inspector.PCAInspector(model,X);

            testCase.verifyError(@() inspector.getScores('test'), ...
                'patworks:inspector:DatasetUnavailable');
            testCase.verifyError(@() inspector.getScores('unknown'), ...
                'patworks:inspector:DatasetUnavailable');
            testCase.verifyError(@() inspector.getLoadings(0), ...
                'patworks:inspector:InvalidComponent');
            testCase.verifyError(@() patworks.inspector.PLSInspector(model,X,y), ...
                'patworks:inspector:InvalidModel');
            testCase.verifyError(@() patworks.inspector.PCAInspector( ...
                patworks.decomposition.PCA(),X),'patworks:estimator:NotFitted');
        end

        function validatesOptionalSplitWidthsTargetsAndAxisLengths(testCase)
            [X,y] = InspectorsTest.regressionExample();
            model = fit(patworks.regression.PLS(NumComponents=1),X,y);

            testCase.verifyError(@() patworks.inspector.PLSInspector( ...
                model,X,y,XTest=X),'patworks:inspector:MissingResponses');
            testCase.verifyError(@() patworks.inspector.PLSInspector( ...
                model,X,y,XTest=X(:,1:2),YTest=y),'patworks:inspector:FeatureMismatch');
            testCase.verifyError(@() patworks.inspector.PLSInspector( ...
                model,X,y(1:3)),'patworks:inspector:SampleMismatch');
            testCase.verifyError(@() patworks.inspector.PLSInspector( ...
                model,X,y,Axis=[1 2]),'patworks:inspector:InvalidAxis');
        end

        function rejectsInvalidTargetAndStepNames(testCase)
            [X,y] = InspectorsTest.regressionExample();
            model = fit(patworks.regression.PLS(NumComponents=1),X,y);
            inspector = patworks.inspector.PLSInspector(model,X,y);

            testCase.verifyError(@() inspector.getRegressionStats(Response=2), ...
                'patworks:inspector:InvalidTarget');
            testCase.verifyError(@() patworks.inspector.PLSInspector( ...
                model,X,y,StepNames="extra"),'patworks:inspector:InvalidStepNames');
        end
    end

    methods (Test, TestTags = {'Graphics','Inspectors'})
        function pcaInspectCreatesAllViewsAndReplacesPreviousFigures(testCase)
            [X,y] = InspectorsTest.regressionExample();
            model = fit(patworks.decomposition.PCA(NumComponents=2),X);
            inspector = patworks.inspector.PCAInspector(model,X,y,XTest=X+0.1);
            testCase.addTeardown(@() inspector.closeFigures());

            previous = inspector.inspect(Visible='off');
            figures = inspector.inspect(["train" "test"],Visible='off');

            testCase.verifyEqual(sort(string(fieldnames(figures))), ...
                sort(["scores_1";"loadings";"variance";"distances";"raw_spectra";"diagnostics"]));
            testCase.verifyFalse(isgraphics(previous.scores_1));
            inspector.closeFigures();
            testCase.verifyFalse(isgraphics(figures.scores_1));
        end

        function plsInspectCreatesLatentAndSelectedTargetRegressionPlots(testCase)
            [X,y] = InspectorsTest.regressionExample();
            responses = [y 2*y+sin((1:size(X,1)).')];
            pipeline = fit(patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=2)}),X,responses);
            inspector = patworks.inspector.PLSInspector(pipeline,X,responses, ...
                XTest=X+0.1,YTest=responses);
            testCase.addTeardown(@() inspector.closeFigures());

            figures = inspector.inspect(["train" "test"],Response=2,Visible='off');

            testCase.verifyTrue(isgraphics(figures.predicted_vs_actual,'figure'));
            testCase.verifyTrue(isgraphics(figures.qq_plot,'figure'));
            testCase.verifyTrue(isgraphics(figures.distances_leverage_studentized,'figure'));
            testCase.verifyTrue(isgraphics(figures.preprocessed_spectra,'figure'));
            testCase.verifyTrue(isgraphics(figures.x_vs_y_scores,'figure'));
        end

        function oneComponentScoresSupportExplicitSampleIndexAndAnnotations(testCase)
            [X,y] = InspectorsTest.regressionExample();
            model = fit(patworks.decomposition.PCA(NumComponents=1),X);
            inspector = patworks.inspector.PCAInspector(model,X,y);
            testCase.addTeardown(@() inspector.closeFigures());

            figures = inspector.createLatentScoresFigures('train',1, ...
                ColorBy='sample_index',AnnotateBy='sample_index',Visible='off');
            scatterHandle = findobj(figures.scores_1,'Type','Scatter');

            testCase.verifyEqual(scatterHandle(1).XData(:),(1:size(X,1)).');
            textHandles = findall(figures.scores_1,'Type','Text');
            annotations = string({textHandles.String});
            testCase.verifyTrue(all(ismember(string(1:size(X,1)),annotations)));
        end

        function standaloneScoreViewsDefaultToIndicesAndAutomaticLabelColors(testCase)
            [X,~] = InspectorsTest.regressionExample();
            model = fit(patworks.decomposition.PCA(NumComponents=1),X);
            labels = repmat(["A";"B"],size(X,1)/2,1);
            inspector = patworks.inspector.PCAInspector(model,X,labels);
            testCase.addTeardown(@() inspector.closeFigures());

            indices = inspector.createLatentScoresFigures('train',1,Visible='off');
            point = findobj(indices.scores_1,'Type','Scatter');
            colored = inspector.inspectSpectra(ColorBy='y',Visible='off');

            testCase.verifyEqual(point(1).XData(:),(1:size(X,1)).');
            testCase.verifyTrue(isgraphics(colored.raw_spectra,'figure'));
        end
    end

    methods (Static, Access = private)
        function [X,y] = regressionExample()
            coordinate = (1:18).';
            X = [sin(coordinate/3) cos(coordinate/4) coordinate/9 sin(coordinate)];
            y = 2*X(:,1)-X(:,2)+0.5*X(:,3)+0.1*cos(2*coordinate);
        end
    end
end
