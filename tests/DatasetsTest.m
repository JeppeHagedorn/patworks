classdef DatasetsTest < matlab.unittest.TestCase
    methods (Test)
        function coffeeLabelsAndNumericHeadersArePreserved(testCase)
            [X,Y,info] = patworks.datasets.loadCoffee();
            testCase.verifySize(X,[60 1841]);
            testCase.verifySize(Y,[60 1]);
            testCase.verifyClass(Y.labels,'string');
            testCase.verifyEqual(Y.labels(1),"Ethiopia");
            testCase.verifyEqual(string(X.Properties.VariableNames(1:3)),["0" "1" "2"]);
            testCase.verifyEqual(info.Axis,0:1840,AbsTol=1e-14);
            testCase.verifyEqual(X{1,1},0.05037488974520657,AbsTol=1e-15);
        end

        function fermentationCalibrationReturnsPairedMatrices(testCase)
            [X,Y,info] = patworks.datasets.loadFermentationTrain(Output="matrix");
            testCase.verifySize(X,[21 1047]);
            testCase.verifySize(Y,[21 1]);
            testCase.verifyEqual(X(1,1:3),[.493506 -.383721 .356846],AbsTol=1e-12);
            testCase.verifyEqual(Y(1),1.664707074,AbsTol=1e-12);
            testCase.verifyEqual(info.Axis(1:3),[428 429 431],AbsTol=1e-12);
            testCase.verifyTrue(info.ResponseAligned);
        end

        function onlineHPLCStaysOnItsOriginalTimeline(testCase)
            [X,Y,info] = patworks.datasets.loadFermentationTest(Output="matrix");
            testCase.verifySize(X,[1629 1047]);
            testCase.verifySize(Y,[34 6]);
            testCase.verifyEqual(X(1,1:3),[1.878788 1.185065 1.247312],AbsTol=1e-12);
            testCase.verifyEqual(Y(1,1:3),[0 44.41567094 21.25891737],AbsTol=1e-11);
            testCase.verifyFalse(info.ResponseAligned);
            testCase.verifyEqual(info.ResponseNames(1:3),["time" "glucose" "xylose"]);
        end

        function matrixCoffeeRetainsTableValuesLabelsAndAxis(testCase)
            [tableX,tableY,tableInfo] = patworks.datasets.loadCoffee();
            [X,Y,info] = patworks.datasets.loadCoffee(Output="matrix");
            testCase.verifyEqual(X,tableX{:,:});
            testCase.verifyEqual(Y,tableY{:,:});
            testCase.verifyEqual(info.Axis,tableInfo.Axis);
            testCase.verifyClass(Y,'string');
        end

        function unknownBundledKindRaisesAnErrorID(testCase)
            % The switch on KIND had no otherwise branch: an unknown kind
            % failed later with an undefined-variable error.
            testCase.verifyError(@() patworks.datasets.internal.loadData("corn","table"), ...
                'patworks:datasets:UnknownDataset');
        end
    end
end
