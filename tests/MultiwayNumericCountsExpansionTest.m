classdef MultiwayNumericCountsExpansionTest < matlab.unittest.TestCase
    %MultiwayNumericCountsExpansionTest - Keep control arithmetic in doubles
    methods (TestClassSetup)
        function addProject(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test)
        function cpIntegerControlOptionsHaveDoubleArithmetic(testCase)
            model=patworks.multiway.PARAFAC(NumComponents=uint8(1), ...
                SampleMode=uint8(3),MaxIterations=uint8(2),Seed=uint32(17),Center=true);
            testCase.verifyClass(model.NumComponents,'double');
            testCase.verifyClass(model.SampleMode,'double');
            testCase.verifyClass(model.MaxIterations,'double');
            testCase.verifyClass(model.Seed,'double');
            fitted=model.fit(tensor());
            testCase.verifyEqual(fitted.NumIterations,2);
            testCase.verifyNumElements(fitted.ObjectiveHistory,3);
        end
        function tuckerIntegerControlOptionsHaveDoubleArithmetic(testCase)
            model=patworks.multiway.Tucker(Ranks=uint8([1 1 1]), ...
                SampleMode=uint8(3),MaxIterations=uint8(2),Algorithm="hooi");
            testCase.verifyClass(model.Ranks,'double');
            testCase.verifyClass(model.SampleMode,'double');
            testCase.verifyClass(model.MaxIterations,'double');
            fitted=model.fit(tensor());
            testCase.verifyEqual(fitted.NumIterations,2);
            testCase.verifyNumElements(fitted.ObjectiveHistory,3);
        end
        function nplsNormalizesNativeControlOptionsBeforeFitting(testCase)
            model=patworks.multiway.NPLS(NumComponents=uint8(1), ...
                SampleMode=uint8(3),Seed=uint32(17), ...
                MaxIterations=uint8(2),FeatureShape=uint8([3 4]));
            testCase.verifyClass(model.NumComponents,'double');
            testCase.verifyClass(model.SampleMode,'double');
            testCase.verifyClass(model.Seed,'double');
            testCase.verifyClass(model.MaxIterations,'double');
            testCase.verifyClass(model.FeatureShape,'double');
            testCase.verifyFalse(model.IsFitted);
            fitted=model.fit(tensor(),(-2:2)');
            testCase.verifyEqual(fitted.NumComponentsFitted,1);
            testCase.verifyEqual(fitted.predict(tensor()),(-2:2)',AbsTol=1e-11);
        end
        function mlpcaNormalizesNativeControlOptionsBeforeFitting(testCase)
            model=patworks.multiway.MLPCA(NumComponents=uint8(1),MaxIterations=uint8(2),NJobs=1);
            testCase.verifyClass(model.NumComponents,'double');
            testCase.verifyClass(model.MaxIterations,'double');
            testCase.verifyFalse(model.IsFitted);
            X=[(1:6)' 2*(1:6)' -3*(1:6)'];
            fitted=model.fit(X,StandardDeviations=ones(size(X)));
            testCase.verifyEqual(fitted.reconstruct(),X,AbsTol=1e-11);
        end
    end
end
function X=tensor()
    X=reshape([1;2;3],3,1,1).*reshape([2 1 -1 3],1,4,1).*reshape((-2:2),1,1,5);
end
