classdef KernelTwoSampleTest < matlab.unittest.TestCase
    %KernelTwoSampleTest - Check a spectral distribution comparison
    methods (TestClassSetup)
        function source(t)
            root=fileparts(fileparts(mfilename('fullpath')));
            t.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end
    methods (Test,TestTags={'Unit','Native','Monitoring'})
        function agreesWithOffDiagonalFormulaForUnequalGroups(t)
            a=[-1;2];
            b=[1;3;4];
            sigma=2;
            k=@(d)exp(-(d.^2)/(2*sigma^2));
            withinA = k(3);
            withinB = (k(2)+k(3)+k(1))/3;
            across = mean(k([2;4;5;1;1;2]));
            r=patworks.monitoring.kernelTwoSampleTest(a,b,KernelScale=sigma);
            swapped=patworks.monitoring.kernelTwoSampleTest(b,a,KernelScale=sigma);
            t.verifyEqual(r.MMD2,withinA+withinB-2*across,AbsTol=2e-14);
            t.verifyEqual(r.MMD2,swapped.MMD2,AbsTol=2e-14);
            t.verifyEqual([r.ReferenceUnits r.NewUnits],[2 3]);
            t.verifyEqual(r.BandwidthMethod,"specified");
            t.verifyEmpty(r.PValue);
            t.verifyEmpty(r.NullStatistics);
        end

        function sameMarginalsCanHaveDifferentJointDistributions(t)
            x=linspace(-1,1,35)';
            reference=[x x];
            incoming=[x -x];
            r=patworks.monitoring.kernelTwoSampleTest(reference,incoming, ...
                KernelScale=.55,NumPermutations=199,Seed=341);
            t.verifyEqual(sort(reference),sort(incoming),AbsTol=5e-16);
            t.verifyGreaterThan(r.MMD2,0.1);
            t.verifyLessThanOrEqual(r.PValue,.02);
            t.verifyEqual(r.PValue,(r.ExtremeCount+1)/200);
        end

        function medianUsesAllUniquePairsAndIsInvariantToLabels(t)
            a=[0;2]; b=[3;8;9];
            r=patworks.monitoring.kernelTwoSampleTest(a,b);
            alternate=patworks.monitoring.kernelTwoSampleTest([0;9],[2;3;8]);
            t.verifyEqual(r.Bandwidth,median([2 3 8 9 1 6 7 5 6 1]));
            t.verifyEqual(r.Bandwidth,alternate.Bandwidth);
            t.verifyEqual(r.BandwidthMethod,"pooled median");
        end

        function permutationRetainsSeedAndCallerState(t)
            state=rng;
            a=[0;1;3]; b=[4;6;8;9];
            one=patworks.monitoring.kernelTwoSampleTest(a,b,NumPermutations=25,Seed=71);
            two=patworks.monitoring.kernelTwoSampleTest(a,b,NumPermutations=25,Seed=71);
            t.verifyEqual(one.NullStatistics,two.NullStatistics);
            t.verifyEqual(one.PValue,two.PValue);
            t.verifyEqual(rng,state);
            t.verifyTrue(all(isfinite(one.NullStatistics)));
        end

        function repeatedScansBecomeOneIndependentSpectrumPerSpecimen(t)
            ref=[1;3;8;10]; newer=[3;5;6;9];
            a=patworks.monitoring.kernelTwoSampleTest(ref,newer, ...
                ReferenceSpecimenIDs=["p1";"p1";"p2";"p3"], ...
                NewSpecimenIDs=["q1";"q1";"q2";"q3"],NumPermutations=29,Seed=2);
            b=patworks.monitoring.kernelTwoSampleTest([2;8;10],[4;6;9],NumPermutations=29,Seed=2);
            t.verifyEqual(a.ReferenceScanCounts,[2;1;1]);
            t.verifyEqual(a.NewScanCounts,[2;1;1]);
            t.verifyEqual(a.MMD2,b.MMD2,AbsTol=2e-14);
            t.verifyEqual(a.NullStatistics,b.NullStatistics,AbsTol=2e-14);
            t.verifyEqual(a.PValue,b.PValue);
            t.verifyEqual(a.Unit,"specimen");
        end

        function identicalSpectraAndDuplicateDominatedBandwidth(t)
            a=patworks.monitoring.kernelTwoSampleTest(ones(4,7),ones(3,7),NumPermutations=12);
            t.verifyEqual(a.MMD2,0);
            t.verifyEqual(a.PValue,1);
            t.verifyEqual(a.NullStatistics,zeros(12,1));
            t.verifyEqual(a.Bandwidth,0);
            r=patworks.monitoring.kernelTwoSampleTest([0;0;0],[0;0;3],NumPermutations=7);
            t.verifyEqual(r.Bandwidth,3);
            t.verifyEqual(r.BandwidthMethod,"pooled positive median");
            t.verifyEqual(r.PValue,1);
        end

        function finiteSampleStatisticMayBeNegative(t)
            r=patworks.monitoring.kernelTwoSampleTest([0;1],[0;1],KernelScale=1);
            t.verifyLessThan(r.MMD2,0);
            t.verifyEqual(r.MMD2,exp(-.5)-1,AbsTol=1e-14);
        end

        function rejectsSharedSpecimensMissingUnitsAndOversizeKernels(t)
            f=@patworks.monitoring.kernelTwoSampleTest;
            t.verifyError(@()f([1;2],[5;6],ReferenceSpecimenIDs=[1;2],NewSpecimenIDs=[2;3]), ...
                'patworks:monitoring:KernelSpecimens');
            t.verifyError(@()f([1;2],[5;6],ReferenceSpecimenIDs=[1;2]),'patworks:monitoring:KernelSpecimens');
            t.verifyError(@()f([1;2],[5;6],ReferenceSpecimenIDs=[1;1],NewSpecimenIDs=[2;3]), ...
                'patworks:monitoring:KernelUnits');
            t.verifyError(@()f([1;2],[5;6],MaxKernelBytes=32),'patworks:monitoring:KernelMemory');
            t.verifyError(@()f(ones(2,3),ones(3,2)),'patworks:monitoring:KernelWidth');
            t.verifyError(@()f([1;2],[5;6],KernelScale=[1 2]),'patworks:monitoring:KernelBandwidth');
        end
    end
end
