classdef PLSModelTest < matlab.unittest.TestCase
    %PLSModelTest - Verify native IKPLS regression and score-space PLSDA

    properties (TestParameter)
        algorithm = struct('direct',1,'gram',2);
    end

    methods (Test)
        function fitsOriginalUnitRegressionAndCenteredIntercept(testCase, algorithm)
            X = (1:4).';
            y = 2*X+3;
            template = patworks.regression.PLS( ...
                NumComponents=1,Algorithm=algorithm,Scale=true);

            fitted = template.fit(X,y);

            testCase.verifyEqual(fitted.Coef,2,AbsTol=1e-12);
            testCase.verifyEqual(fitted.Intercept,3,AbsTol=1e-12);   % y = 2x + 3
            testCase.verifyEqual(fitted.YMean,8,AbsTol=1e-12);
            testCase.verifyEqual(fitted.predict(5),13,AbsTol=1e-12);
            testCase.verifyEqual(fitted.predict(X), ...
                X*fitted.Coef.'+fitted.Intercept,AbsTol=1e-12);
            testCase.verifyEqual(fitted.XStd,sqrt(5/3),AbsTol=1e-12);
            testCase.verifyEqual(fitted.YStd,2*sqrt(5/3),AbsTol=1e-12);
            testCase.verifyFalse(template.IsFitted);
        end

        function defaultsToMeanCentringOnly(testCase)
            X = [1 10; 2 30; 3 20; 4 60];
            y = [1;3;2;5];
            model = fit(patworks.regression.PLS(NumComponents=1),X,y);
            classifier = patworks.classification.PLSDA();
            testCase.verifyFalse(model.Scale);
            testCase.verifyFalse(classifier.Scale);
            testCase.verifyEqual(model.XStd,ones(1,2));
            testCase.verifyEqual(model.YStd,1);
            testCase.verifyEqual(model.XMean,mean(X,1),AbsTol=1e-12);
        end

        function fitsMultipleResponses(testCase, algorithm)
            X = [-1 -1; -1 1; 1 -1; 1 1];
            y = [2*X(:,1)+3 -4*X(:,2)+7];
            model = patworks.regression.PLS(Algorithm=algorithm);

            model = model.fit(X,y);

            testCase.verifyEqual(model.predict(X),y,AbsTol=1e-11);
            testCase.verifyEqual(model.Coef,[2 0;0 -4],AbsTol=1e-11);
            testCase.verifyEqual(model.NumResponses,2);
            testCase.verifySize(model.XWeights,[2 2]);
            testCase.verifySize(model.YLoadings,[2 2]);
        end

        function returnsAllComponentCounts(testCase)
            [X,y] = PLSModelTest.regressionData();
            model = fit(patworks.regression.PLS(),X,y);
            one = fit(patworks.regression.PLS(NumComponents=1),X,y);

            all = model.predictAllComponents(X);

            testCase.verifySize(all,[2 size(X,1) 2]);
            testCase.verifyEqual(reshape(all(1,:,:),size(X,1),2), ...
                one.predict(X),AbsTol=1e-11);
            testCase.verifyEqual(reshape(all(2,:,:),size(X,1),2), ...
                model.predict(X),AbsTol=1e-11);
        end

        function scoreTransformsAndInverseUseBothBlocks(testCase)
            X = [-1 -1; -1 1; 1 -1; 1 1];
            y = [2*X(:,1)+3 -4*X(:,2)+7];
            template = patworks.regression.PLS(Scale=false);

            [T,fitted,U] = template.fitTransform(X,y);
            [Xrestored,yRestored] = fitted.inverseTransform(T,U);

            testCase.verifyEqual(T,fitted.XScores,AbsTol=1e-12);
            testCase.verifyEqual(U,(y-fitted.YMean)*fitted.YRotations,AbsTol=1e-12);
            testCase.verifyEqual(Xrestored,X,AbsTol=1e-12);
            testCase.verifyEqual(yRestored,y,AbsTol=1e-12);
            testCase.verifyEqual(sum(fitted.ExplainedXVarianceRatio),1,AbsTol=1e-12);
            testCase.verifyEqual(sum(fitted.ExplainedYVarianceRatio),1,AbsTol=1e-12);
        end

        function handlesRequestedComponentsPastNumericalRank(testCase)
            t = (1:10).';
            X = [t 2*t 3*t];
            y = 5*t+2;
            warningState = warning('off','patworks:regression:UnstableComponents');
            testCase.addTeardown(@() warning(warningState));
            model = patworks.regression.PLS(NumComponents=3);

            model = model.fit(X,y);
            all = model.predictAllComponents(X);

            testCase.verifyEqual(model.MaxStableComponents,1);
            testCase.verifyEqual(model.XScores(:,2:3),zeros(10,2),AbsTol=eps);
            testCase.verifyEqual(model.XLoadings(:,2:3),zeros(3,2),AbsTol=eps);
            testCase.verifyEqual(all(3,:,:),all(1,:,:),AbsTol=eps);
            testCase.verifyEqual(model.ExplainedXVarianceRatio(2:3),[0 0],AbsTol=eps);
        end

        function constantResponsesProduceInterceptOnlyPredictions(testCase)
            X = [(1:6).' (1:6)'.^2];
            y = 7*ones(6,1);
            warningState = warning('off','patworks:regression:UnstableComponents');
            testCase.addTeardown(@() warning(warningState));

            model = fit(patworks.regression.PLS(),X,y);

            testCase.verifyEqual(model.MaxStableComponents,0);
            testCase.verifyEqual(model.predict(X),y,AbsTol=eps);
            testCase.verifyTrue(all(isnan(model.ExplainedYVarianceRatio)));
            testCase.verifyEqual(model.score(X,y),1,AbsTol=eps);
        end

        function supportsSinglePrecision(testCase)
            [X,y] = PLSModelTest.regressionData();
            model = patworks.regression.PLS(DType="single");

            model = model.fit(X,y);

            testCase.verifyClass(model.Coef,'single');
            testCase.verifyClass(model.predict(X),'single');
            testCase.verifyClass(model.transform(X),'single');
        end

        function simplsDeflatesPredictorsInSmallUnits(testCase)
            % As many components as variables is least squares. In single
            % precision SIMPLS skipped its deflation for spectra of about
            % 1e-8 and extracted the first direction again and again.
            t = (1:20).';
            Z = [sin(t), cos(1.7*t), sin(2.9*t), cos(0.6*t)];
            y = Z*[2; -1; 0.5; 1] + 0.1*sin(5*t);
            design = [ones(20, 1), Z];
            expected = design*(design\y);
            for unit = [1, 1e-8]
                model = fit(patworks.regression.PLS(NumComponents=4, ...
                    Algorithm="simpls", DType="single"), unit*Z, y);
                testCase.verifyEqual(double(model.predict(unit*Z)), expected, AbsTol=1e-4);
            end
        end

        function requiresResponsesAndCompatibleWidths(testCase)
            [X,y] = PLSModelTest.regressionData();
            template = patworks.regression.PLS();
            fitted = template.fit(X,y);

            testCase.verifyError(@() template.fit(X), ...
                'patworks:regression:MissingResponses');
            testCase.verifyError(@() fitted.predict(ones(2,3)), ...
                'patworks:estimator:FeatureMismatch');
            testCase.verifyError(@() template.fit(X,y(1:3,:)), ...
                'patworks:regression:ResponseSize');
        end

        function scoresRegressionWithOptionalWeights(testCase)
            X = (1:6).';
            y = 2*X+3;
            model = fit(patworks.regression.PLS(NumComponents=1),X,y);

            testCase.verifyEqual(model.score(X,y),1,AbsTol=1e-12);
            testCase.verifyEqual(model.score(X,y,SampleWeights=(1:6).'), ...
                1,AbsTol=1e-12);
        end

        function weightedScoreIgnoresExcludedRowsAndRecognizesConstantTargets(testCase)
            X = (1:4).';
            model = fit(patworks.regression.PLS(NumComponents=1),X,X);
            truth = [.1;.1;.1;realmax];
            weights = [1;2;4;0];
            testCase.verifyEqual(model.score(X,truth,SampleWeights=weights),0);
            testCase.verifyError(@() model.score(X,truth, ...
                SampleWeights=repmat(realmax,4,1)),'patworks:regression:InvalidSampleWeight');
        end

        function classifiesStringsUsingScoreCentroids(testCase, algorithm)
            [X,labels] = PLSModelTest.classificationData();
            template = patworks.classification.PLSDA(Algorithm=algorithm);

            [scores,model] = template.fitTransform(X,labels);
            probabilities = model.predictProba(X);

            testCase.verifyEqual(model.Classes,["amber";"blue";"crimson"]);
            testCase.verifyEqual(model.predict(X),labels);
            testCase.verifyEqual(sum(probabilities,2),ones(size(X,1),1),AbsTol=1e-12);
            testCase.verifyTrue(all(probabilities >= 0,'all'));
            testCase.verifyEqual(model.score(X,labels),1,AbsTol=eps);
            testCase.verifyEqual(scores,model.transform(X,labels),AbsTol=1e-12);
        end

        function classesCloseTogetherFarFromTheMeanStayApart(testCase)
            % One variable: the score is X itself up to sign (its mean is
            % exactly 0), so the distances to the class means a, a+4 and
            % -2a-4 are 4, 0 and 3a+8. Squares of 1e18 used to hide the 4.
            a = 1e9;
            X = [a-1; a+1; a+3; a+5; -2*a; -2*a-8];
            model = fit(patworks.classification.PLSDA(NumComponents=1), X, [1; 1; 2; 2; 3; 3]);
            [labels, probabilities, decisions] = model.predictClassPath(a + 4);
            testCase.verifyEqual(labels, 2);
            testCase.verifyEqual(model.predict(a + 4), 2);
            testCase.verifyEqual(decisions, [-4, 0, -3*a-8], AbsTol=1e-12);
            testCase.verifyEqual(probabilities, [exp(-4), 1, 0]/(1 + exp(-4)), AbsTol=1e-13);
        end

        function binaryDecisionSignsMatchPredictedLabels(testCase)
            X = [-3 0; -2 1; -1 0; 1 0; 2 1; 3 0];
            labels = [10;10;10;20;20;20];
            model = fit(patworks.classification.PLSDA(NumComponents=1),X,labels);

            decision = model.decisionFunction(X);
            predicted = model.predict(X);

            testCase.verifyTrue(all(decision(predicted == 10) < 0));
            testCase.verifyTrue(all(decision(predicted == 20) > 0));
            testCase.verifySize(model.predictAllComponents(X),[1 6 2]);
        end

        function classificationRejectsContinuousAndMultilabelTargets(testCase)
            [X,~] = PLSModelTest.classificationData();
            template = patworks.classification.PLSDA();

            testCase.verifyError(@() template.fit(X,(1:size(X,1))'/10), ...
                'patworks:classification:InvalidLabels');
            testCase.verifyError(@() template.fit(X,ones(size(X,1),2)), ...
                'patworks:classification:InvalidLabels');
        end

        function worksAtTheEndOfAPreprocessingPipeline(testCase)
            [X,y] = PLSModelTest.regressionData();
            pipeline = patworks.Pipeline({ ...
                patworks.preprocessing.StandardScaler(WithStd=false), ...
                patworks.regression.PLS()});

            pipeline = pipeline.fit(X,y);
            prediction = pipeline.predict(X);

            testCase.verifyEqual(prediction,y,AbsTol=1e-10);
            testCase.verifyEqual(pipeline.NumFeaturesOut,2);
        end
    end

    methods (Static, Access = private)
        function [X,y] = regressionData()
            X = [-2 -1; -1 1; 0 -2; 1 2; 2 -1; 3 1];
            y = [2*X(:,1)-X(:,2)+3 -X(:,1)+3*X(:,2)+7];
        end

        function [X,labels] = classificationData()
            X = [-3 -1; -2.5 -0.5; -2.8 -1.2; ...
                0 3; 0.5 2.8; -0.5 3.2; ...
                3 -1; 2.5 -1.3; 3.2 -0.5];
            labels = [repmat("amber",3,1);repmat("blue",3,1); ...
                repmat("crimson",3,1)];
        end
    end
end
