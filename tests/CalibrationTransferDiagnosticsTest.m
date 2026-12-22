classdef CalibrationTransferDiagnosticsTest < matlab.unittest.TestCase
    %CalibrationTransferDiagnosticsTest - Check detection limits and fitted correction
    methods (Test)
        function lodMatchesIndependentMultivariateEquations(testCase)
            [X,Y]=calibrationData();
            model=patworks.regression.MLR().fit(X,Y);
            actual=patworks.metrics.limitOfDetection(model,X,Y, ...
                SpectralVariance=.04,ResponseVariance=.09);
            h=X(:,1).^2/28+X(:,2).^2/12;
            low=25/115;high=low+max(h-(Y-5).^2/115);
            expected=3.3*sqrt(4.25*.04*(1+[low high]+1/7)+([low high]+1/7)*.09);
            testCase.verifyEqual([actual.LODMin actual.LODMax],expected,AbsTol=2e-13);
            testCase.verifyEqual(actual.Sensitivity,1/sqrt(4.25),AbsTol=1e-14);
            testCase.verifyEqual(actual.Leverage,h,AbsTol=2e-14);
            testCase.verifyEqual(actual.LOQMax,actual.LODMax*10/3.3,AbsTol=1e-14);
        end
        function lodUsesGaussianQuantilesWithoutStatistics(testCase)
            [X,Y]=calibrationData();model=patworks.regression.MLR().fit(X,Y);
            actual=patworks.metrics.limitOfDetection(model,X,Y, ...
                SpectralVariance=.04,ResponseVariance=.09,Multiplier=[],Alpha=.05,Beta=.05);
            testCase.verifyEqual(actual.Multiplier,3.289707253902945,AbsTol=1e-13);
        end
        function lodKeepsSmallErrorProbabilities(testCase)
            % 1 - 1e-20 rounds to 1, which made the multiplier infinite and
            % raised an error. With equal tails k/2 is the normal quantile:
            % its upper tail, integrated forward by erfc, is Alpha again.
            [X,Y]=calibrationData();model=patworks.regression.MLR().fit(X,Y);
            for tail=[.05 1e-12 1e-20]
                actual=patworks.metrics.limitOfDetection(model,X,Y, ...
                    SpectralVariance=.04,ResponseVariance=.09,Multiplier=[],Alpha=tail,Beta=tail);
                testCase.verifyEqual(.5*erfc(actual.Multiplier/2/sqrt(2)),tail,RelTol=1e-12);
            end
        end
        function lodResponseUnitsScaleSensibly(testCase)
            [X,Y]=calibrationData();a=patworks.regression.MLR().fit(X,Y);
            b=patworks.regression.MLR().fit(X,1000*Y);
            r1=patworks.metrics.limitOfDetection(a,X,Y,SpectralVariance=.04,ResponseVariance=.09);
            r2=patworks.metrics.limitOfDetection(b,X,1000*Y,SpectralVariance=.04,ResponseVariance=90000);
            testCase.verifyEqual(r2.LODMin,1000*r1.LODMin,RelTol=2e-13);
            testCase.verifyEqual(r2.Sensitivity,r1.Sensitivity/1000,RelTol=2e-13);
        end
        function lodUsesTheFittedZeroPlaneForAnImperfectOneDimensionalFit(testCase)
            X=(-3:3)';error=[1;-2;1;0;1;-2;1];Y=5+2*X+2*error;
            model=patworks.regression.MLR().fit(X,Y);
            actual=patworks.metrics.limitOfDetection(model,X,Y,SpectralVariance=.04,ResponseVariance=.09);
            testCase.verifyEqual(actual.H0Min,25/112,AbsTol=2e-14);
            testCase.verifyEqual(actual.H0Max,25/112,AbsTol=2e-14);
            testCase.verifyEqual(actual.PseudoH0,25/160,AbsTol=2e-14);
            testCase.verifyEqual(actual.LeverageConvention,"exact-fitted-zero-response-plane");
        end
        function lodZeroPlaneAgreesWithDirectWhitenedScoreProjections(testCase)
            X=[(-3:3)',[1;-2;1;0;1;-2;1]];Y=5+X*[2;.5]+[.3;-.2;.1;.2;-.3;.1;-.2];
            model=patworks.regression.PCR(NumComponents=2).fit(X,Y);
            actual=patworks.metrics.limitOfDetection(model,X,Y,SpectralVariance=.04,ResponseVariance=.09);
            [Z,~]=qr(X,0);prediction=model.predict(X);mu=mean(prediction);
            normal=Z'*(prediction-mu);foot=-mu*normal'/sum(normal.^2);
            projected=Z-(Z*normal+mu)*normal'/sum(normal.^2);
            testCase.verifyEqual(actual.H0Min,sum(foot.^2),AbsTol=3e-14);
            testCase.verifyEqual(actual.H0Max,max(sum(projected.^2,2)),AbsTol=3e-14);
        end
        function lodPipelineUsesCalibrationEstimatorCoordinates(testCase)
            [X,Y]=calibrationData();
            prefix=patworks.preprocessing.StandardScaler();
            pipeline=patworks.Pipeline({prefix,patworks.regression.PCR(NumComponents=2)}).fit(X,Y);
            processed=pipeline.Steps{1}.transform(X);
            expected=patworks.metrics.limitOfDetection(pipeline.Steps{end},processed,Y, ...
                SpectralVariance=.04,ResponseVariance=.09);
            actual=patworks.metrics.limitOfDetection(pipeline,X,Y,SpectralVariance=.04,ResponseVariance=.09);
            testCase.verifyEqual(actual.LODMax,expected.LODMax,RelTol=1e-13);
            testCase.verifyEqual(actual.SensitivityDomain,"estimator-input-after-prefix");
        end
        function lodUsesExplicitCvPredictions(testCase)
            [X,Y]=calibrationData();model=patworks.regression.PCR(NumComponents=1).fit(X,Y);
            cv=Y+[1;-1;2;-2;1;-1;0];
            actual=patworks.metrics.limitOfDetection(model,X,Y, ...
                SpectralVariance=.04,CVPredictions=cv);
            testCase.verifyEqual(actual.ResponseVariance,12/7,AbsTol=1e-14);
            testCase.verifyEqual(actual.ResponseVarianceSource,"cv");
        end
        function lodDefaultNoiseVarianceIsUnbiased(testCase)
            % Simulation (fixed seed): rank-5 spectra plus white noise of
            % variance 0.01, n = 20, p = 200, a 5-component PLS. The default
            % noise variance divides the calibration residual sum of squares
            % by (n-1-A)*(p-A) and recovers 0.01; up to 0.20 it divided by
            % n*p and returned about 0.68 times that.
            stream=RandStream("mrg32k3a",Seed=5);
            n=20; p=200; A=5; sigma2=0.01;
            T=randn(stream,n,A).*[5 4 3 2 1.5];
            P=randn(stream,p,A);
            estimates=zeros(10,1);
            for rep=1:10
                X=T*P.'+sqrt(sigma2)*randn(stream,n,p);
                y=T*[1;-.5;.3;.2;.1]+.05*randn(stream,n,1);
                model=fit(patworks.regression.PLS(NumComponents=A,Scale=false),X,y);
                r=patworks.metrics.limitOfDetection(model,X,y,ResponseVariance=.0025);
                testCase.verifyEqual(r.SpectralVarianceSource,"calibration-residual");
                E=X-model.inverseTransform(model.transform(X));
                testCase.verifyEqual(r.SpectralVariance,sum(E(:).^2)/((n-1-A)*(p-A)),RelTol=1e-12);
                estimates(rep)=r.SpectralVariance;
            end
            testCase.verifyEqual(mean(estimates),sigma2,RelTol=0.06);
        end

        function lodMlrRequiresAnInstrumentVariance(testCase)
            [X,Y]=calibrationData();model=patworks.regression.MLR().fit(X,Y);
            testCase.verifyError(@()patworks.metrics.limitOfDetection(model,X,Y), ...
                'patworks:metrics:LODInstrumentVariance');
        end
        function pseudoDetectionUsesForwardRegressionAndSignalScaleInvariance(testCase)
            X=(-5:5)';model=patworks.regression.MLR().fit(X,X);
            signal=[-3;-3;0;1;5];truth=(-2:2)';
            first=patworks.metrics.limitOfDetection(model,X,X,SpectralVariance=.04,ResponseVariance=.09, ...
                XTest=signal,YTest=truth);
            scaled=patworks.metrics.limitOfDetection(model,X,X,SpectralVariance=.04,ResponseVariance=.09, ...
                XTest=10*signal,YTest=truth);
            expected=3.3/2*sqrt((1+1/5)*4/3);
            testCase.verifyEqual(first.TestPseudounivariateLOD,expected,AbsTol=2e-13);
            testCase.verifyEqual(scaled.TestPseudounivariateLOD,expected,AbsTol=2e-13);
        end
        function negativeProbabilityMultiplierRejects(testCase)
            [X,Y]=calibrationData();model=patworks.regression.MLR().fit(X,Y);
            testCase.verifyError(@()patworks.metrics.limitOfDetection(model,X,Y, ...
                SpectralVariance=.04,ResponseVariance=.09,Multiplier=[],Alpha=.9,Beta=.9), ...
                'patworks:metrics:LODMultiplier');
        end
        function lodSaturatedFitNeedsExplicitResponseVariance(testCase)
            X=[0 0;1 0;0 1];Y=1+X*[2;3];model=patworks.regression.MLR().fit(X,Y);
            testCase.verifyError(@()patworks.metrics.limitOfDetection(model,X,Y,SpectralVariance=.01), ...
                'patworks:metrics:LODResponseVariance');
        end
        function biasCorrectionUsesIndependentModelPredictions(testCase)
            X=(-5:5)';model=patworks.regression.MLR().fit(X,X);
            C=(-3:3)';Y=(C-2)/3;
            [corrected,stats]=patworks.regression.correctBias(model,C,Y);
            testCase.verifyEqual(corrected.predict([4;7]),[2/3;5/3],AbsTol=1e-14);
            testCase.verifyEqual(stats.Slope,3,AbsTol=1e-14);
            testCase.verifyEqual(stats.Intercept,2,AbsTol=1e-14);
            testCase.verifyEqual(model.predict([4;7]),[4;7],AbsTol=1e-14);
        end
        function biasPredictionInputIsExplicitForEqualWidths(testCase)
            X=(-5:5)';model=patworks.regression.MLR().fit(X,2*X);
            predictions=(-3:3)';truth=(predictions-1)/2;
            corrected=patworks.regression.correctBias(model,predictions,truth,Input="predictions");
            testCase.verifyEqual(corrected.predict([4;7]),[3.5;6.5],AbsTol=2e-14);
        end
        function biasOffsetOnlyRetainsScale(testCase)
            X=(-5:5)';model=patworks.regression.MLR().fit(X,X);
            corrected=patworks.regression.correctBias(model,X,X-4,UseSlope=false);
            testCase.verifyEqual(corrected.predict([2;3]),[-2;-1],AbsTol=1e-14);
        end
        function biasCorrectionTreatsConstantResponseSeparately(testCase)
            [X,~]=calibrationData();model=patworks.regression.MLR().fit(X,X);
            Y=[(X(:,1)-2)/3,5*ones(7,1)];
            [corrected,stats]=patworks.regression.correctBias(model,X,Y);
            testCase.verifyEqual(stats.Slope,[3 1],AbsTol=1e-14);
            testCase.verifyEqual(mean(corrected.predict(X),1),mean(Y,1),AbsTol=1e-14);
        end
        function robustBiasDownweightsAnIsolatedCalibrationOutlier(testCase)
            X=(-20:20)';model=patworks.regression.MLR().fit(X,X);
            predictions=2+1.5*X;predictions(21)=100;
            [~,robust]=patworks.regression.correctBias(model,predictions,X,Input="predictions",Method="robust");
            [~,ordinary]=patworks.regression.correctBias(model,predictions,X,Input="predictions");
            testCase.verifyLessThan(abs(robust.Intercept-2),abs(ordinary.Intercept-2));
            testCase.verifyLessThan(robust.Weights(21),.01);
        end
        function robustOffsetOnlyDoesNotSilentlyUseOrdinaryMean(testCase)
            X=(-5:5)';model=patworks.regression.MLR().fit(X,X);
            prediction=X;prediction(6)=100;
            [~,statistics]=patworks.regression.correctBias(model,prediction,X,Input="predictions", ...
                UseSlope=false,Method="robust");
            testCase.verifyEqual(statistics.Intercept,0,AbsTol=1e-13);
            testCase.verifyEqual(statistics.Weights(6),0);
            testCase.verifyTrue(statistics.Converged);
        end
        function correctedModelsPersistWithoutRefitting(testCase)
            X=(-5:5)';base=patworks.regression.MLR().fit(X,X);
            model=patworks.regression.correctBias(base,X,X-3);
            file=[tempname '.mat'];testCase.addTeardown(@()delete(file));save(file,'model');loaded=load(file,'model');
            testCase.verifyEqual(loaded.model.predict([2;3]),model.predict([2;3]));
        end
        function correctionRejectsZeroPredictionSlope(testCase)
            X=(-3:3)';model=patworks.regression.MLR().fit(X,X);
            testCase.verifyError(@()patworks.regression.correctBias(model,ones(7,1),X,Input="predictions"), ...
                'patworks:regression:BiasDegenerateSlope');
        end
    end
end
function [X,Y]=calibrationData()
    X=[(-3:3)',[1;-2;1;0;1;-2;1]];Y=5+X*[2;.5];
end
