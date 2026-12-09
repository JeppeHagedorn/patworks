classdef InnerRelationsDataTest < matlab.unittest.TestCase
    %InnerRelationsDataTest - Verify observed-response PLS inner scores

    properties (TestParameter)
        algorithm = {1,2}
        scale = {true,false}
    end

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function firstComponentMatchesHandCalculatedScores(testCase)
            X = [-1 -2;-1 2;1 -2;1 2]+[9 -3];
            y = 2*(X(:,1)-9)+(X(:,2)+3)+7;
            model = fit(patworks.regression.PLS( ...
                NumComponents=2,Scale=false),X,y);

            actual = patworks.inspector.plsInnerRelations(model,X,y);

            expectedT = ((X(:,1)-9)+2*(X(:,2)+3))/sqrt(5);
            expectedQ = 10*sqrt(5)/17;
            testCase.verifyEqual(actual.XScores(:,1),expectedT,AbsTol=2e-13);
            testCase.verifyEqual(actual.YScores(:,1),(y-7)/expectedQ,AbsTol=2e-13);
            testCase.verifyEqual(actual.ResponseLoadings(1,1),expectedQ,AbsTol=2e-13);
            testCase.verifyEqual(actual.YScoreMode,"deflated");
            testCase.verifyTrue(all(actual.ValidComponents));
        end

        function defaultScoresUseEarlierResponseResiduals(testCase,algorithm,scale)
            [X,Y] = data();
            model = fit(patworks.regression.PLS( ...
                NumComponents=3,Scale=scale,Algorithm=algorithm),X,Y);
            expected = independentDeflatedScores(model,X,Y);

            actual = patworks.inspector.plsInnerRelations(model,X,Y);

            testCase.verifyEqual(actual.XScores,double(model.transform(X)),AbsTol=2e-11);
            testCase.verifyEqual(actual.YScores,expected,AbsTol=2e-8,RelTol=2e-9);
            testCase.verifyEqual(actual.Components,1:3);
            testCase.verifyTrue(all(actual.ValidComponents));
        end

        function firstResponseDoesNotProduceCollinearLaterDeflatedScores(testCase)
            [X,Y] = data();
            model = fit(patworks.regression.PLS( ...
                NumComponents=3,Scale=false),X,Y(:,1));

            actual = patworks.inspector.plsInnerRelations(model,X,Y(:,1));

            testCase.verifyGreaterThan(rank(actual.YScores,1e-8),1);
            testCase.verifyLessThan(abs(correlation(actual.YScores(:,1), ...
                actual.YScores(:,2))),.999);
        end

        function projectionModePreservesExistingPublicResponseProjection(testCase)
            [X,Y] = data();
            model = fit(patworks.regression.PLS(NumComponents=3),X,Y);
            [expectedT,expectedU] = model.transform(X,Y);

            actual = patworks.inspector.plsInnerRelations(model,X,Y, ...
                YScoreMode="projection");

            testCase.verifyEqual(actual.XScores,double(expectedT),AbsTol=2e-11);
            testCase.verifyEqual(actual.YScores,double(expectedU),AbsTol=2e-11);
            testCase.verifyEqual(actual.YScoreMode,"projection");
            testCase.verifyTrue(contains(lower(actual.ScoreDefinition),'projection'));
        end

        function unitDirectionScoresRetainResponseLoadingMagnitude(testCase)
            [X,Y] = data();
            model = fit(patworks.regression.PLS(NumComponents=3),X,Y);
            deflated = patworks.inspector.plsInnerRelations(model,X,Y);

            actual = patworks.inspector.plsInnerRelations(model,X,Y, ...
                YScoreMode="unit-direction");

            testCase.verifyEqual(actual.YScores, ...
                deflated.YScores.*vecnorm(model.YLoadings,2,1),AbsTol=2e-10);
            testCase.verifyEqual(actual.YScoreMode,"unit-direction");
        end

        function nonconsecutiveComponentsStillDeflateTheirPredecessors(testCase)
            [X,Y] = data();
            model = fit(patworks.regression.PLS(NumComponents=3),X,Y);
            full = patworks.inspector.plsInnerRelations(model,X,Y);

            actual = patworks.inspector.plsInnerRelations(model,X,Y,Components=[3 1]);

            testCase.verifyEqual(actual.Components,[3 1]);
            testCase.verifyEqual(actual.XScores,full.XScores(:,[3 1]),AbsTol=1e-13);
            testCase.verifyEqual(actual.YScores,full.YScores(:,[3 1]),AbsTol=1e-13);
            testCase.verifyEqual(actual.ResidualYSSBefore, ...
                full.ResidualYSSBefore(:,[3 1]),AbsTol=1e-13);
        end

        function heldoutScoresUseOnlyTrainingFactors(testCase)
            [X,Y,Xtest,Ytest] = data();
            model = fit(patworks.regression.PLS(NumComponents=3),X,Y);
            expected = independentDeflatedScores(model,Xtest,Ytest);
            before = model.YLoadings;
            beforeMean = model.YMean;

            actual = patworks.inspector.plsInnerRelations(model,Xtest,Ytest);

            testCase.verifyEqual(actual.YScores,expected,AbsTol=2e-9);
            testCase.verifyEqual(model.YLoadings,before);
            testCase.verifyEqual(model.YMean,beforeMean);
            testCase.verifyNotEqual(mean(actual.XScores,1),zeros(1,3));
        end

        function fittedPipelinePrefixIsAppliedWithoutRefitting(testCase)
            [X,Y,Xtest,Ytest] = data();
            pipeline = fit(patworks.Pipeline({ ...
                patworks.preprocessing.StandardScaler(), ...
                patworks.regression.PLS(NumComponents=3,Scale=false)}),X,Y);
            prefix = pipeline.Steps{1};
            expected = patworks.inspector.plsInnerRelations( ...
                pipeline.Steps{2},prefix.transform(Xtest),Ytest);

            actual = patworks.inspector.plsInnerRelations(pipeline,Xtest,Ytest);

            testCase.verifyEqual(actual.XScores,expected.XScores,AbsTol=1e-12);
            testCase.verifyEqual(actual.YScores,expected.YScores,AbsTol=1e-12);
            testCase.verifyEqual(pipeline.Steps{1}.Mean,prefix.Mean);
        end

        function singletonMultiresponseRowsRemainOneSample(testCase)
            [X,Y,Xtest,Ytest] = data();
            model = fit(patworks.regression.PLS(NumComponents=3),X,Y);

            actual = patworks.inspector.plsInnerRelations( ...
                model,Xtest(1,:),Ytest(1,:));

            testCase.verifySize(actual.XScores,[1 3]);
            testCase.verifySize(actual.YScores,[1 3]);
            testCase.verifyEqual(actual.NumResponses,2);
        end

        function zeroResponseComponentsAreExplicitlyUndefined(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                'patworks:regression:UnstableComponents'));
            X = [-1 -2;-1 2;1 -2;1 2];
            model = fit(patworks.regression.PLS( ...
                NumComponents=2,Scale=false),X,ones(4,1));

            actual = patworks.inspector.plsInnerRelations(model,X,ones(4,1));

            testCase.verifyEqual(actual.ValidComponents,[false false]);
            testCase.verifyTrue(all(isnan(actual.YScores),'all'));
            testCase.verifyTrue(all(strlength(actual.InvalidReasons)>0));
            testCase.verifyEqual(actual.ResidualYSSAfter,zeros(4,2));
        end

        function rejectsUnfittedAndIncompatibleModels(testCase)
            [X,Y] = data();
            unfitted = patworks.regression.PLS();
            pcaModel = fit(patworks.decomposition.PCA(NumComponents=2),X);
            classModel = fit(patworks.classification.PLSDA(NumComponents=2), ...
                X,double(X(:,1)>0));

            testCase.verifyError(@() patworks.inspector.plsInnerRelations( ...
                unfitted,X,Y),'patworks:estimator:NotFitted');
            testCase.verifyError(@() patworks.inspector.plsInnerRelations( ...
                pcaModel,X,Y),'patworks:diagnostics:InvalidModel');
            testCase.verifyError(@() patworks.inspector.plsInnerRelations( ...
                classModel,X,Y),'patworks:diagnostics:InvalidModel');
            testCase.verifyError(@() patworks.inspector.plsInnerRelations( ...
                struct(),X,Y),'patworks:diagnostics:InvalidModel');
        end

        function rejectsDuplicateOrOutOfRangeComponents(testCase)
            [X,Y] = data();
            model = fit(patworks.regression.PLS(NumComponents=3),X,Y);

            testCase.verifyError(@() patworks.inspector.plsInnerRelations( ...
                model,X,Y,Components=[1 1]),'patworks:diagnostics:InvalidComponent');
            testCase.verifyError(@() patworks.inspector.plsInnerRelations( ...
                model,X,Y,Components=[1 4]),'patworks:diagnostics:InvalidComponent');
        end

        function rejectsResponseSizeMismatch(testCase)
            [X,Y] = data();
            model = fit(patworks.regression.PLS(NumComponents=3),X,Y);

            testCase.verifyError(@() patworks.inspector.plsInnerRelations( ...
                model,X,Y(:,1)),'patworks:regression:ResponseSize');
            testCase.verifyError(@() patworks.inspector.plsInnerRelations( ...
                model,X,Y(1:end-1,:)),'patworks:regression:ResponseSize');
        end
    end
end

function [X,Y,Xtest,Ytest] = data()
    t = linspace(-1,1,40).';
    X = [t,t.^2,sin(2*t),cos(3*t),exp(.4*t)];
    Y = [2*t-.1*t.^2+.6*sin(2*t),-t+.4*cos(3*t)];
    holdout = [-.91;-.27;.37;1.12];
    Xtest = [holdout,holdout.^2,sin(2*holdout),cos(3*holdout),exp(.4*holdout)];
    Ytest = [2*holdout-.1*holdout.^2+.6*sin(2*holdout), ...
        -holdout+.4*cos(3*holdout)];
end

function expected = independentDeflatedScores(model,X,Y)
    T = double(model.transform(X));
    Q = double(model.YLoadings);
    scaled = (Y-double(model.YMean))./double(model.YStd);
    expected = zeros(size(T));
    for component=1:size(T,2)
        residual = scaled-T(:,1:component-1)*Q(:,1:component-1).';
        expected(:,component) = residual*Q(:,component)/sum(Q(:,component).^2);
    end
end

function value = correlation(left,right)
    left = left-mean(left);
    right = right-mean(right);
    value = sum(left.*right)/sqrt(sum(left.^2)*sum(right.^2));
end
