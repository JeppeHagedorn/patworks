classdef OutliersTest < matlab.unittest.TestCase
    %OutliersTest - Verify model residual thresholds and batch conventions

    methods (Test)
        function qResidualsUseOriginalUnitReconstruction(testCase)
            [X,model] = OutliersTest.pcaExample();
            template = patworks.outliers.QResiduals(model,Method="percentile");

            [values,fitted] = template.fitPredictResiduals(X);

            testCase.verifyEqual(values,ones(4,1),AbsTol=1e-12);
            testCase.verifyEqual(fitted.CriticalValue,1,AbsTol=1e-12);
            testCase.verifyEqual(fitted.predict(X),ones(4,1));
            testCase.verifyEqual(fitted.predict([0 5]),-1);
            testCase.verifyFalse(template.IsFitted);
            testCase.verifyTrue(fitted.IsFitted);
        end

        function qChiSquareUsesResidualCovarianceMoments(testCase)
            [X,model] = OutliersTest.pcaExample();
            probability = erf(1/sqrt(2));
            detector = patworks.outliers.QResiduals( ...
                model,Method="chi-square",Confidence=probability);

            detector = detector.fit(X);

            testCase.verifyEqual(detector.CriticalValue,4/3,AbsTol=1e-11);
        end

        function qJacksonMudholkarMatchesSingleResidualDirection(testCase)
            [X,model] = OutliersTest.pcaExample();
            detector = patworks.outliers.QResiduals(model,Confidence=0.5);

            detector = detector.fit(X);

            testCase.verifyEqual(detector.CriticalValue,(4/3)*(7/9)^3,AbsTol=1e-12);
        end

        function undefinedLimitsWarnInsteadOfAcceptingSilently(testCase)
            % The calibration rows lie exactly on the first component, so
            % no residual variance is left: the Q limit and DModX are NaN,
            % and [0 5], 5 units off the line, was labelled 1 in silence.
            X = [-2 0; -1 0; 1 0; 2 0];
            model = fit(patworks.decomposition.PCA(NumComponents=1), X);
            q = fit(patworks.outliers.QResiduals(model), X);
            testCase.verifyEqual(predictResiduals(q, [0 5]), 25, AbsTol=1e-12);
            testCase.verifyWarning(@() predict(q, [0 5]), 'patworks:outliers:UndefinedDecision');
            distance = fit(patworks.outliers.DModX(model), X);
            testCase.verifyWarning(@() predict(distance, [0 0]), 'patworks:outliers:UndefinedDecision');
            % Three samples and two components leave no degree of freedom
            % for the response error.
            X = [0 0; 1 0; 0 1];
            y = [0; 1; 3];
            pls = fit(patworks.regression.PLS(NumComponents=2), X, y);
            studentized = fit(patworks.outliers.StudentizedResiduals(pls), X, y);
            testCase.verifyWarning(@() predict(studentized, [1 1], 9), ...
                'patworks:outliers:UndefinedDecision');
            % A defined limit does not warn.
            [X, model] = OutliersTest.pcaExample();
            q = fit(patworks.outliers.QResiduals(model), X);
            testCase.verifyWarningFree(@() predict(q, [0 5]));
        end

        function dmodxUsesModelTrainingDegreesOfFreedom(testCase)
            [X,model] = OutliersTest.pcaExample();
            detector = patworks.outliers.DModX(model);

            detector = detector.fit(X);

            testCase.verifyEqual(detector.TrainSSE,4,AbsTol=1e-12);
            testCase.verifyEqual(detector.A0,1);
            testCase.verifyEqual(detector.predictResiduals(X), ...
                ones(4,1)/sqrt(2),AbsTol=1e-12);
        end

        function dmodxPoolsOverTheRowsOfXcal(testCase)
            % The pooled residual variance divides the SSE of the XCAL rows
            % by (rows - A - A0)*(K - A). Up to 0.20 it used the model's
            % sample count, so XCAL = [X; X] halved every DModX value.
            stream = RandStream("twister", Seed=4);
            X = randn(stream, 20, 8);
            model = fit(patworks.decomposition.PCA(NumComponents=2), X);
            once = fit(patworks.outliers.DModX(model), X);
            twice = fit(patworks.outliers.DModX(model), [X; X]);
            testCase.verifyEqual(twice.CalibrationRows, 40);
            testCase.verifyEqual(twice.TrainSSE, 2*once.TrainSSE, RelTol=1e-12);
            ratio = sqrt((40 - 2 - 1)/(2*(20 - 2 - 1)));
            testCase.verifyEqual(predictResiduals(twice, X), ...
                ratio*predictResiduals(once, X), RelTol=1e-12);
            expected = sqrt(patworks.outliers.internal.fQuantile(0.95, 8 - 2, (40 - 2 - 1)*(8 - 2)));
            testCase.verifyEqual(twice.CriticalValue, expected, RelTol=1e-12);
        end

        function dmodxWorksetRowsAverageOne(testCase)
            % SIMCA workset correction: for the rows the model was fitted
            % on, DModX^2 is RSS_i/(K-A) over SSE/((N-A-A0)(K-A)) times
            % N/(N-A-A0), so its mean is exactly 1 (Eriksson et al. 2006).
            stream = RandStream("twister", Seed=7);
            X = randn(stream, 20, 8);
            model = fit(patworks.decomposition.PCA(NumComponents=3), X);
            template = patworks.outliers.DModX(model);
            [values, detector] = template.fitPredictResiduals(X);
            testCase.verifyEqual(mean(values.^2), 1, AbsTol=1e-12);
            plain = detector.predictResiduals(X);
            testCase.verifyEqual(mean(plain.^2), (20 - 3 - 1)/20, AbsTol=1e-12);
            testCase.verifyEqual(detector.predictResiduals(X, Workset=true), values, AbsTol=1e-14);
            testCase.verifyEqual(values, plain*sqrt(20/16), RelTol=1e-12);
            labels = template.fitPredict(X);
            expected = ones(20, 1); expected(values > detector.CriticalValue) = -1;
            testCase.verifyEqual(labels, expected);
            testCase.verifyEqual(detector.predict(X, Workset=true), expected);
        end

        function dmodxCanDisableMeanCenteringAdjustment(testCase)
            [X,model] = OutliersTest.pcaExample();
            detector = patworks.outliers.DModX(model,MeanCentered=false);

            detector = detector.fit(X);

            testCase.verifyEqual(detector.A0,0);
            testCase.verifyEqual(detector.predictResiduals(X), ...
                sqrt(3/4)*ones(4,1),AbsTol=1e-12);
        end

        function hotellingUsesPCASampleEigenvaluesAndFQuantile(testCase)
            X = [-1 0;0 0;1 0];
            model = fit(patworks.decomposition.PCA(NumComponents=1),X);
            detector = patworks.outliers.HotellingT2(model,Confidence=0.5);

            detector = detector.fit(X);

            testCase.verifyEqual(detector.predictResiduals(X),[1;0;1],AbsTol=1e-12);
            % New-row limit A(N^2-1)/(N(N-A))*F(0.5;1,2) = 8/6 * 2/3.
            testCase.verifyEqual(detector.CriticalValue,8/9,AbsTol=1e-11);
            testCase.verifyEqual(detector.PredictionLimit,8/9,AbsTol=1e-11);
            testCase.verifyEqual(detector.predict(X),[-1;1;-1]);
        end

        function hotellingUsesPLSSampleScoreVariance(testCase)
            % Scores of x = 1:4 are proportional to x - 2.5; their variance
            % on an N-1 divisor is 5/3 (in score units), as for PCA.
            X = (1:4).';
            model = fit(patworks.regression.PLS(NumComponents=1), ...
                X,2*X+3);
            detector = fit(patworks.outliers.HotellingT2(model),X);
            pca = fit(patworks.outliers.HotellingT2( ...
                fit(patworks.decomposition.PCA(NumComponents=1),X)),X);

            values = detector.predictResiduals(X);

            testCase.verifyEqual(values,[1.35;0.15;0.15;1.35],AbsTol=1e-12);
            testCase.verifyEqual(values,pca.predictResiduals(X),AbsTol=1e-12);
            testCase.verifyEqual(detector.CriticalValue,pca.CriticalValue,AbsTol=1e-12);
        end

        function hotellingPredictUsesTheLimitOfTheCohort(testCase)
            % N = 6, A = 1, Confidence = 0.9: calibration limit
            % (N-1)^2/N * Beta^-1(0.9; 1/2, 2) = 2.2162 and new-row limit
            % (N^2-1)/(N(N-1)) * F^-1(0.9; 1, 5) = 4.7372 (scipy). The two
            % end rows have T² = 2.3884: above the first, below the second.
            X = [-2.5; -1.5; -0.5; 0.5; 1.5; 2.5].^3;
            model = fit(patworks.decomposition.PCA(NumComponents=1),X);
            detector = fit(patworks.outliers.HotellingT2(model,Confidence=0.9),X);
            n = 6;
            calibration = (n-1)^2/n*betaincinv(0.9,1/2,(n-2)/2);
            x = betaincinv(0.9,1/2,(n-1)/2);
            prediction = (n^2-1)/(n*(n-1))*(n-1)*x/(1-x);
            testCase.verifyEqual(detector.CalibrationLimit,calibration,RelTol=1e-10);
            testCase.verifyEqual(detector.PredictionLimit,prediction,RelTol=1e-10);
            testCase.verifyEqual(detector.CriticalValue,prediction,RelTol=1e-10);
            t2 = detector.predictResiduals(X);
            expectedCal = ones(n,1); expectedCal(t2 > calibration) = -1;
            expectedNew = ones(n,1); expectedNew(t2 > prediction) = -1;
            testCase.verifyEqual(calibration,2.2161559728065856,RelTol=1e-9);
            testCase.verifyEqual(prediction,4.737156604684081,RelTol=1e-9);
            testCase.verifyEqual(expectedCal,[-1;1;1;1;1;-1]);
            testCase.verifyEqual(expectedNew,ones(n,1));
            testCase.verifyEqual(detector.predict(X,Cohort="calibration"),expectedCal);
            testCase.verifyEqual(detector.predict(X),expectedNew);
            testCase.verifyEqual(detector.fitPredict(X),expectedNew);
            testCase.verifyError(@() detector.predict(X,Cohort="train"), ...
                'MATLAB:validators:mustBeMember');
        end

    end

    methods (Test, TestTags = {'Stochastic'})
        function hotellingLimitsHoldTheirFalseAlarmRate(testCase)
            % Multivariate normal data and as many components as variables:
            % T² is then the Mahalanobis distance and the exact limits hold.
            % About 5 % of calibration samples exceed CalibrationLimit
            % (Tracy, Young & Mason 1992) and about 5 % of new samples exceed
            % PredictionLimit (Jackson 1991), for PCA and PLS (both on n-1
            % score variances).
            stream = RandStream('mt19937ar','Seed',testSupport.seed(2027));
            p = 3; n = 40; reps = 60; numNew = 200;
            mixing = [1 0 0;0.6 0.8 0;0.3 -0.2 0.9];
            rates = zeros(reps,4);
            for k = 1:reps
                X = randn(stream,n,p)*mixing;
                Xnew = randn(stream,numNew,p)*mixing;
                y = X*[1;-1;0.5] + randn(stream,n,1);
                pca = fit(patworks.decomposition.PCA(NumComponents=p),X);
                pls = fit(patworks.regression.PLS(NumComponents=p),X,y);
                a = fit(patworks.outliers.HotellingT2(pca),X);
                b = fit(patworks.outliers.HotellingT2(pls),X);
                rates(k,:) = [mean(a.predictResiduals(X) > a.CalibrationLimit), ...
                    mean(a.predictResiduals(Xnew) > a.PredictionLimit), ...
                    mean(b.predictResiduals(X) > b.CalibrationLimit), ...
                    mean(b.predictResiduals(Xnew) > b.PredictionLimit)];
            end
            testCase.verifyEqual(mean(rates,1),repmat(0.05,1,4),AbsTol=0.012);

            % Closed forms for n = 40, A = 3; CriticalValue is PredictionLimit.
            x = betaincinv(0.95,p/2,(n-p)/2);
            F = (n-p)/p*x/(1-x);
            testCase.verifyEqual(a.PredictionLimit,p*(n^2-1)/(n*(n-p))*F,RelTol=1e-10);
            testCase.verifyEqual(a.CalibrationLimit,(n-1)^2/n*betaincinv(0.95,p/2,(n-p-1)/2), ...
                RelTol=1e-10);
            testCase.verifyEqual(b.PredictionLimit,a.PredictionLimit,RelTol=1e-10);
            testCase.verifyEqual(b.CalibrationLimit,a.CalibrationLimit,RelTol=1e-10);
            testCase.verifyEqual(a.CriticalValue,a.PredictionLimit,RelTol=1e-12);
        end
    end

    methods (Test)

        function leverageIsRecomputedForEachPredictionBatch(testCase)
            [X,model] = OutliersTest.pcaExample();
            detector = fit(patworks.outliers.Leverage(model),X);
            future = [1 0;2 0;3 0];

            complete = detector.predictResiduals(future);
            subset = detector.predictResiduals(future(1:2,:));

            testCase.verifyEqual(complete,[1;4;9]/14,AbsTol=1e-12);
            testCase.verifyEqual(subset,[1;4]/5,AbsTol=1e-12);
            testCase.verifyEqual(detector.CriticalValue,0.25,AbsTol=1e-12);
            testCase.verifyEqual(detector.predict(future),[1;-1;-1]);
        end

        function leverageRejectsSingularCurrentBatch(testCase)
            [X,model] = OutliersTest.pcaExample();
            detector = fit(patworks.outliers.Leverage(model),X);

            testCase.verifyError(@() detector.predictResiduals(zeros(3,2)), ...
                'patworks:outliers:SingularScores');
        end

        function studentizedMatchesOrdinaryLeastSquaresWithIntercept(testCase)
            % A one-variable, one-component PLS is simple linear regression.
            % Calibration (workset) rows: the internally studentized
            % residual e./(s*sqrt(1-diag(H))), H the hat matrix of [1 x],
            % s^2 = SSE/(n-2) (Cook & Weisberg 1982). The same rows scored
            % as new samples: e./(s*sqrt(1+diag(H))), the OLS prediction form.
            x = [0.3;1.1;1.9;3.2;4.0;5.5;6.1;8.4];
            y = 1.5 - 0.7*x + [0.12;-0.3;0.05;0.2;-0.1;0.25;-0.22;0.08];
            model = fit(patworks.regression.PLS(NumComponents=1),x,y);
            design = [ones(size(x)) x];
            hat = diag(design*((design.'*design)\design.'));
            residual = y - design*(design\y);
            spread = sqrt(sum(residual.^2)/(numel(x)-2));

            [values, detector] = fitPredictResiduals(patworks.outliers.StudentizedResiduals(model),x,y);

            testCase.verifyEqual(values,residual./(spread*sqrt(1-hat)),AbsTol=1e-10);
            testCase.verifyEqual(detector.predictResiduals(x,y,Workset=true),values,AbsTol=1e-14);
            testCase.verifyEqual(detector.predictResiduals(x,y), ...
                residual./(spread*sqrt(1+hat)),AbsTol=1e-10);
            testCase.verifyEqual(detector.CriticalValue, ...
                patworks.outliers.internal.linearPercentile(values,0.95),AbsTol=1e-12);
        end

        function studentizedNewSamplesUsePredictionForm(testCase)
            % New samples: e./(s*sqrt(1+h)) with the calibration s and
            % h = [1 x0]*inv(D'D)*[1 x0]', D = [1 x] (OLS prediction form).
            x = (1:6).';
            y = 2*x+[0.2;-0.1;0.15;-0.2;0.1;-0.15];
            model = fit(patworks.regression.PLS(NumComponents=1),x,y);
            detector = fit(patworks.outliers.StudentizedResiduals( ...
                model,Confidence=0.5),x,y);
            future = [1;2;4;5];
            residual = [-5;-0.1;0.1;5];
            ynew = model.predict(future)+residual;
            design = [ones(6,1) x];
            s = sqrt(sum((y-design*(design\y)).^2)/4);
            h = sum(([ones(4,1) future]/(design.'*design)).*[ones(4,1) future],2);
            expected = residual./(s*sqrt(1+h));

            values = detector.predictResiduals(future,ynew);
            flags = detector.predict(future,ynew);

            testCase.verifyEqual(values,expected,AbsTol=1e-10);
            testCase.verifyEqual(flags(1),1);
            testCase.verifyEqual(flags(end),-1);
        end

        function studentizedFarNewSampleIsFlaggedNotNaN(testCase)
            % A new sample far outside the calibration range with a large
            % error must give a finite value above the limit. With the batch's
            % own uncentred T'T plus 1/n (first fix) h exceeded 1 and the
            % value became NaN, labelled an inlier.
            x = (1:8).';
            y = 2*x+[0.2;-0.1;0.15;-0.2;0.1;-0.15;0.12;-0.08];
            model = fit(patworks.regression.PLS(NumComponents=1),x,y);
            detector = fit(patworks.outliers.StudentizedResiduals(model),x,y);
            future = [4;5;20;4.5];
            ynew = model.predict(future)+[0.1;-0.1;30;0.05];

            values = detector.predictResiduals(future,ynew);
            flags = detector.predict(future,ynew);

            testCase.verifyTrue(all(isfinite(values)));
            testCase.verifyEqual(flags(3),-1);
            design = [ones(8,1) x];
            s = sqrt(sum((y-design*(design\y)).^2)/6);
            h3 = [1 20]/(design.'*design)*[1;20];
            testCase.verifyEqual(values(3),30/(s*sqrt(1+h3)),RelTol=1e-10);
        end

        function studentizedMultipleResponsesFlattenSampleFirst(testCase)
            X = (1:8).';
            noise = [0.2;-0.1;0.15;-0.2;0.1;-0.15;0.12;-0.08];
            y = [2*X+noise -3*X+flipud(noise)];
            model = fit(patworks.regression.PLS(NumComponents=1),X,y);
            detector = fit(patworks.outliers.StudentizedResiduals(model),X,y);
            future = [1;3;5;8];
            residual = [1 2;-1 0.5;0.5 -2;2 -1];
            design = [ones(8,1) X];
            s = sqrt(sum((y-design*(design\y)).^2,1)/6);
            h = sum(([ones(4,1) future]/(design.'*design)).*[ones(4,1) future],2);
            expectedMatrix = residual./(s.*sqrt(1+h));

            values = detector.predictResiduals(future,model.predict(future)+residual);

            testCase.verifySize(values,[8 1]);
            testCase.verifyEqual(values,reshape(expectedMatrix.',[],1),AbsTol=1e-10);
        end

        function studentizedRequiresObservedResponses(testCase)
            X = (1:6).';
            y = 2*X+[0.2;-0.1;0.15;-0.2;0.1;-0.15];
            model = fit(patworks.regression.PLS(NumComponents=1),X,y);
            detector = fit(patworks.outliers.StudentizedResiduals(model),X,y);

            testCase.verifyError(@() detector.predictResiduals(X), ...
                'patworks:outliers:MissingResponses');
            testCase.verifyError(@() detector.scoreSamples(X), ...
                'patworks:outliers:MissingResponses');
        end

        function studentizedRejectsPCAAndStringClassificationLabels(testCase)
            [X,pca] = OutliersTest.pcaExample();
            classifier = fit(patworks.classification.PLSDA(NumComponents=1), ...
                X,["first";"first";"second";"second"]);
            pcaDetector = patworks.outliers.StudentizedResiduals(pca);
            classDetector = patworks.outliers.StudentizedResiduals(classifier);

            testCase.verifyError(@() pcaDetector.fit(X,ones(4,1)), ...
                'patworks:outliers:ContinuousPLSRequired');
            testCase.verifyError(@() classDetector.fit( ...
                X,["first";"first";"second";"second"]), ...
                'patworks:outliers:NumericResponsesRequired');
        end

        function modelPipelinesReuseAlreadyFittedPreprocessing(testCase)
            X = [-3 1 2;-2 2 4;-1 3 1;1 4 3;2 5 2;3 7 4];
            pipeline = fit(patworks.Pipeline({ ...
                patworks.preprocessing.StandardScaler(), ...
                patworks.decomposition.PCA(NumComponents=1)}),X);
            prefix = pipeline.Steps{1};
            estimator = pipeline.Steps{2};
            direct = fit(patworks.outliers.QResiduals( ...
                estimator,Method="percentile"),prefix.transform(X));

            detector = fit(patworks.outliers.QResiduals( ...
                pipeline,Method="percentile"),X);

            testCase.verifyEqual(detector.predictResiduals(X), ...
                direct.predictResiduals(prefix.transform(X)),AbsTol=1e-12);
            testCase.verifyEqual(detector.CriticalValue,direct.CriticalValue,AbsTol=1e-12);
            testCase.verifyEqual(detector.Preprocessing{1}.Mean,prefix.Mean,AbsTol=eps);
        end

        function scoreSamplesAndValidationFlagPreserveStatistics(testCase)
            [X,model] = OutliersTest.pcaExample();
            detector = fit(patworks.outliers.QResiduals( ...
                model,Method="percentile"),X);

            testCase.verifyEqual(detector.scoreSamples(X), ...
                detector.predictResiduals(X,Validate=false),AbsTol=eps);
            testCase.verifyError(@() detector.predict(ones(3,3)), ...
                'patworks:estimator:FeatureMismatch');
        end

        function requiresAnAlreadyFittedUnderlyingModel(testCase)
            detector = patworks.outliers.QResiduals( ...
                patworks.decomposition.PCA(NumComponents=1));

            testCase.verifyError(@() detector.fit(ones(4,2)), ...
                'patworks:estimator:NotFitted');
        end
    end

    methods (Static, Access = private)
        function [X,model] = pcaExample()
            X = [-2 -1;-2 1;2 -1;2 1];
            model = fit(patworks.decomposition.PCA(NumComponents=1),X);
        end
    end
end
