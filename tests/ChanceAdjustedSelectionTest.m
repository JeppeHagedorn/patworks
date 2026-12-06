classdef ChanceAdjustedSelectionTest < matlab.unittest.TestCase
    methods (TestClassSetup)
        function project(test)
            test.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function matchesPaperFormulaAndStableBands(test)
            masks=logical([1 0 1 0;0 1 1 0;1 0 1 0;0 1 1 0]);
            r=runMasks(masks,["A","A","B","C"]);
            test.verifyEqual(r.ChanceAdjustedStability,1/3,AbsTol=1e-14);
            test.verifyEqual(r.Bands.Band,["A";"B";"C"]);
            test.verifyEqual(r.Bands.NumVariables,[2;1;1]);
            test.verifyEqual(r.Bands.SelectionFrequency,[1;1;0]);
            test.verifyEqual(r.BandChanceAdjustedStability,1);
        end

        function negativeAgreementAndDegenerateCasesAreRetained(test)
            r=runMasks(logical([1 0;0 1]),[]);
            test.verifyEqual(r.ChanceAdjustedStability,-1);
            test.verifyEmpty(r.Bands);
            test.verifyTrue(isnan(runMasks(true(3,2),[]).ChanceAdjustedStability));
            test.verifyTrue(isnan(runMasks(false(3,2),[]).ChanceAdjustedStability));
            test.verifyTrue(isnan(runMasks(logical([1 0]),[]).ChanceAdjustedStability));
        end

        function varyingSizesAndFailureDenominator(test)
            masks={1,[1,2],0};
            result=patworks.modelSelection.selectionStability( ...
                @(~,~,ctx)masks{ctx.ResampleIndex},ones(3,3),(1:3)', ...
                Resamples={1;2;3},BandGroups=[10,20,20],ErrorAction="record",NJobs=1);
            % Successful masks [1 0 0] and [1 1 0]: variance=(0+.5+0)/3.
            test.verifyEqual(result.SuccessfulResamples,2);
            test.verifyEqual(result.ChanceAdjustedStability,1/3,AbsTol=1e-14);
            test.verifyEqual(result.Bands.SelectionFrequency,[1;.5]);
            test.verifyEqual(result.BandChanceAdjustedStability,-1/3,AbsTol=1e-14);
        end

        function invalidBandLabelsRejectedBeforeRunningSelector(test)
            test.verifyError(@()runMasks(true(2,2),"A"), ...
                'patworks:modelSelection:StabilityBandGroups');
            test.verifyError(@()runMasks(true(2,2),["A"," "]), ...
                'patworks:modelSelection:StabilityBandGroups');
        end
    end
end

function result=runMasks(masks,bandIDs)
    [n,p]=size(masks);
    result=patworks.modelSelection.selectionStability( ...
        @(~,~,ctx)masks(ctx.ResampleIndex,:),ones(n,p),(1:n)', ...
        Resamples=num2cell((1:n)'),BandGroups=bandIDs,NJobs=1);
end
