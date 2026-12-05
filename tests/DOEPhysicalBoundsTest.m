classdef DOEPhysicalBoundsTest < matlab.unittest.TestCase
    %DOEPhysicalBoundsTest - Enforce bounds independently of physical units
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end
    methods (Test)
        function smallUnitRangesCannotAdmitLargeRelativeExtrapolation(testCase)
            schema=patworks.doe.FactorSchema("Trace", ...
                Bounds=[0 1e-15],Units="mol/L");
            outside=table(1e-13,VariableNames={'Trace'});
            testCase.verifyError(@() schema.encode(outside), ...
                'patworks:doe:FactorBounds');
        end
        function smallUnitEndpointsKeepTheirExactPhysicalMeanings(testCase)
            schema=patworks.doe.FactorSchema("Trace", ...
                Bounds=[0 1e-15],Units="mol/L");
            physical=table([0;5e-16;1e-15],VariableNames={'Trace'});
            coded=schema.encode(physical);
            restored=schema.decode(coded);
            testCase.verifyEqual(coded.Trace,[-1;0;1],AbsTol=1e-14);
            testCase.verifyEqual(restored.Trace,physical.Trace,AbsTol=1e-29);
        end
    end
end
