classdef PLSVarianceOptimizationTest < matlab.unittest.TestCase
    %PLSVarianceOptimizationTest - Check public variance reconstructions

    properties (TestParameter)
        algorithm = struct('direct',1,'gram',2)
        scale = struct('raw',false,'scaled',true)
        precision = struct( ...
            'double',struct('Name','double','Tolerance',2e-12), ...
            'single',struct('Name','single','Tolerance',4e-5))
    end

    methods (TestClassSetup)
        function addProject(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function cumulativeVarianceMatchesIndependentResidualReconstruction( ...
                testCase,algorithm,scale,precision)
            stream = RandStream('mt19937ar','Seed',4300);
            X = randn(stream,48,60)+linspace(1,100,60);
            Y = X(:,1:3)*[2 .3;-.4 1;.7 -.2]+.05*randn(stream,48,2);
            template = patworks.regression.PLS( ...
                NumComponents=6,Algorithm=algorithm,Scale=scale,DType=precision.Name);
            fitted = template.fit(X,Y);
            preparedX = (cast(X,precision.Name)-fitted.XMean)./fitted.XStd;
            preparedY = (cast(Y,precision.Name)-fitted.YMean)./fitted.YStd;
            expectedX = cumulativeResidualVariance( ...
                preparedX,fitted.XScores,fitted.XLoadings);
            expectedY = cumulativeResidualVariance( ...
                preparedY,fitted.XScores,fitted.YLoadings);

            testCase.verifyEqual(double(cumsum(fitted.ExplainedXVarianceRatio)), ...
                double(expectedX),AbsTol=precision.Tolerance,RelTol=precision.Tolerance);
            testCase.verifyEqual(double(cumsum(fitted.ExplainedYVarianceRatio)), ...
                double(expectedY),AbsTol=precision.Tolerance,RelTol=precision.Tolerance);
            testCase.verifyClass(fitted.ExplainedXVarianceRatio,precision.Name);
            testCase.verifyClass(fitted.ExplainedYVarianceRatio,precision.Name);
        end
    end
end

function ratios = cumulativeResidualVariance(original,scores,loadings)
    total = sum(var(original,1,1));
    ratios = zeros(1,size(scores,2),'like',original);
    for component=1:size(scores,2)
        % One bulk reconstruction differs from sequential kernel deflation.
        residual = original-scores(:,1:component)*loadings(:,1:component).';
        ratios(component) = (total-sum(var(residual,1,1)))/total;
    end
end
