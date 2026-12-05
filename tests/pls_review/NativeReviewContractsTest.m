classdef NativeReviewContractsTest < matlab.unittest.TestCase
    %NativeReviewContractsTest - Establish analytical transfer baselines
    %   These native contracts need no optional toolboxes or vendor data.

    properties (TestParameter)
        storage = {"dense","band"}
        scale = {true,false}
    end

    methods (TestClassSetup)
        function addPaths(testCase)
            reviewFolder = fileparts(mfilename('fullpath'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(reviewFolder));
            plsreview.prepare(testCase);
        end
    end

    methods (Test,TestTags={'PLSReview','PLSReviewNative','NativeContract'})
        function directTransferRecoversKnownHeldoutInstrumentSpectra(testCase)
            fixture = plsreview.data("transfer");
            template = patworks.adaptation.DirectStandardization();
            fitted = template.fit(fixture.Target,Metadata=struct('XSource',fixture.Source));
            actual = fitted.transform(fixture.TargetTest);
            testCase.verifyEqual(actual,fixture.SourceTest,AbsTol=3e-11);
            testCase.verifyFalse(template.IsFitted);
        end

        function directTransferIsIndependentOfCalibrationRowOrder(testCase)
            fixture = plsreview.data("transfer");
            order = size(fixture.Target,1):-1:1;
            template = patworks.adaptation.DirectStandardization();
            fitted = template.fit(fixture.Target(order,:), ...
                Metadata=struct('XSource',fixture.Source(order,:)));
            testCase.verifyEqual(fitted.transform(fixture.TargetTest), ...
                fixture.SourceTest,AbsTol=3e-11);
        end

        function testSpectraCannotChangeTheCalibratedTransferMap(testCase)
            fixture = plsreview.data("transfer");
            fitted = fit(patworks.adaptation.DirectStandardization(), ...
                fixture.Target,Metadata=struct('XSource',fixture.Source));
            fitted.transform(1e6*fixture.TargetTest);
            actual = fitted.transform(fixture.TargetTest);
            testCase.verifyEqual(actual,fixture.SourceTest,AbsTol=3e-11);
        end

        function piecewiseTransferRecoversAffineHeldoutSpectra(testCase,storage,scale)
            [target,source,targetTest,expected] = affineStandards();
            template = patworks.adaptation.PiecewiseDirectStandardization( ...
                WindowLength=1,NumComponents=1,Storage=storage,Scale=scale);
            fitted = template.fit(target,Metadata=struct('XSource',source));
            testCase.verifyEqual(fitted.transform(targetTest),expected,AbsTol=3e-10);
            testCase.verifyFalse(template.IsFitted);
        end

        function nativeEpoRemovesOnlyKnownNuisanceAroundCalibrationMean(testCase)
            fixture = plsreview.data("clutter");
            calibrationMean = [9 4 2];
            calibration = [-2 1 0;2 -1 0;-1 0 1;1 0 -1]+calibrationMean;
            template = patworks.preprocessing.EPO( ...
                NumComponents=1);
            fitted = template.fit(calibration, ...
                Metadata=struct('XExternal',fixture.External));
            actual = fitted.transform(fixture.Observed+calibrationMean);
            testCase.verifyEqual(actual,fixture.Signal+calibrationMean,AbsTol=3e-12);
            testCase.verifyEqual(fitted.MeanX,calibrationMean,AbsTol=3e-12);
        end
    end
end

function [target,source,targetTest,expected] = affineStandards()
    t = (-4:5).';
    heldout = [-3.5;.25;6.5];
    slopes = [1 2 .5 3 1.5];
    offsets = [3 -2 1 4 -.5];
    gain = [1.3 .8 1.1 1.7 .6];
    shift = [-.2 .4 1.2 -.5 .7];
    target = t*slopes+offsets;
    targetTest = heldout*slopes+offsets;
    source = target.*gain+shift;
    expected = targetTest.*gain+shift;
end
