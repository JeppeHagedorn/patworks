classdef HuberPLSTest < matlab.unittest.TestCase
    %HuberPLSTest - Verify PLS1 weights, numerical fits and fold isolation
    methods (TestClassSetup)
        function source(t)
            t.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    properties (TestParameter)
        autoscale = {true,false}
    end
    methods (Test,TestTags={'Unit','Native','Regression'})
        function unitWeightsMatchIndependentNativePLSPath(t,autoscale)
            [x,y] = calibration;
            h = patworks.regression.HuberPLS(NumComponents=2,Scale=autoscale,TuningConstant=Inf).fit(x,y);
            reference = patworks.regression.PLS(NumComponents=2,Scale=autoscale).fit(x,y);
            t.verifyEqual(h.TrainingWeights,ones(size(y)));
            t.verifyTrue(h.Converged);
            t.verifyEqual(h.NumIterations,1);
            t.verifyEqual(h.predict(x),reference.predict(x),AbsTol=1e-9);
            t.verifyEqual(h.Coef,reference.Coef,AbsTol=1e-10);
        end

        function fullComponentsMatchWeightedRegressionAtReturnedWeights(t)
            [x,y] = calibration;
            y(22)=y(22)+11;
            h=patworks.regression.HuberPLS(NumComponents=3,Scale=true).fit(x,y);
            w = sqrt(h.TrainingWeights);
            design=[ones(size(x,1),1),x];
            solution=(w.*design)\(w.*y);
            t.verifyEqual([h.Intercept;h.Coef(:)],solution,AbsTol=2e-8);
            t.verifyTrue(h.Converged);
            t.verifyLessThan(h.TrainingWeights(22),.05);
            t.verifyEqual(h.getFeatureNamesOut(),["HuberPLS1","HuberPLS2","HuberPLS3"]);
            t.verifySize(h.transform(x),[size(x,1),3]);
        end

        function responseOutlierIsDownweightedWithoutUsingHoldout(t)
            x=(-15:15)'; truth=4+.75*x;
            corrupted=truth+.015*cos(x); corrupted(13)=corrupted(13)+50;
            template=patworks.regression.HuberPLS(NumComponents=1);
            robust=template.fit(x,corrupted);
            ordinary=patworks.regression.PLS(NumComponents=1,Scale=false).fit(x,corrupted);
            xNew=[-22;0;18]; clean=4+.75*xNew;
            t.verifyTrue(robust.Converged);
            t.verifyLessThan(robust.TrainingWeights(13),.005);
            t.verifyLessThan(norm(robust.predict(xNew)-clean),.02*norm(ordinary.predict(xNew)-clean));
            batchPrediction=robust.predict(xNew);
            t.verifyEqual(robust.predict(xNew(2)),batchPrediction(2),AbsTol=1e-12);
        end

        function constantResponseStopsWithInterceptAndNoComponents(t)
            x=[(1:12)' ones(12,1)]; y=3*ones(12,1);
            h=patworks.regression.HuberPLS(NumComponents=2,Scale=true).fit(x,y);
            t.verifyTrue(h.Converged); t.verifyEqual(h.NumComponentsFitted,0);
            t.verifyEqual(h.Coef,[0 0]);t.verifyEqual(h.predict([19 4]),3);
            t.verifyEqual(h.TrainingWeights,ones(12,1));
        end

        function iterationLimitRetainsActualFitWeights(t)
            [x,y]=calibration; y(11)=y(11)+30;
            h=patworks.regression.HuberPLS(MaxIterations=1).fit(x,y);
            t.verifyFalse(h.Converged); t.verifyEqual(h.TerminationReason,"iteration-limit");
            t.verifyGreaterThan(h.WeightChange,.5); t.verifyEqual(h.TrainingWeights,ones(size(y)));
        end

        function crossValidationKeepsWeightsAndScalersInTrainingRows(t)
            [x,y]=calibration; y(18)=y(18)+20;
            factory = @() patworks.Pipeline({patworks.preprocessing.StandardScaler(), ...
                patworks.regression.HuberPLS(NumComponents=2)});
            splits=patworks.modelSelection.makeSplits(numel(y),Method="contiguous",NumFolds=3);
            cv=patworks.modelSelection.crossValidate(factory,x,y,Splits=splits,Scoring="rmse",ReturnModels=true,NJobs=1);
            held=splits(1).TestIndices; train=splits(1).TrainIndices;
            manual=factory().fit(x(train,:),y(train));
            t.verifyEqual(cv.FittedModels{1}.Steps{2}.TrainingWeights,manual.Steps{2}.TrainingWeights,AbsTol=1e-12);
            t.verifyEqual(cv.SplitPredictions{1},manual.predict(x(held,:)),AbsTol=1e-12);
            t.verifyEqual(numel(cv.FittedModels{1}.Steps{2}.TrainingWeights),numel(train));
        end

        function rejectsUnsupportedResponseShapeAndWidths(t)
            [x,y]=calibration;
            m=patworks.regression.HuberPLS(); f=m.fit(x,y);
            t.verifyError(@()m.fit(x,[y,y]),'patworks:regression:ResponseSize');
            t.verifyError(@()f.predict(x(:,1)),'patworks:estimator:FeatureMismatch');
            t.verifyError(@()m.predict(x),'patworks:estimator:NotFitted');
            t.verifyError(@()m.fit(x(:,1),y),'patworks:regression:TooManyComponents');
        end
    end
end

function [x,y] = calibration
    q=(1:48)'/10;
    x=[q,sin(2*q),cos(3*q)];
    y=3+2*q+sin(2*q)-.5*cos(3*q)+.03*sin(7*q);
end
