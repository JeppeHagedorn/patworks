classdef DOEDesignTest < matlab.unittest.TestCase
    %DOEDesignTest - Check model-aware plans and isolated randomization
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
        end
    end
    methods (Test)
        function fullFactorialContainsEveryKnownCorner(testCase)
            plan=patworks.doe.design(doetest.processSchema(), ...
                Family="full-factorial",Randomize=false);
            decoded=plan.Schema.decode(plan.CodedRuns);
            testCase.verifyEqual(sortrows(plan.CodedRuns{:,:}), ...
                [-1 -1;-1 1;1 -1;1 1],AbsTol=1e-14);
            testCase.verifyEqual(plan.PhysicalRuns{:,:}, ...
                decoded{:,:},AbsTol=1e-12);
            testCase.verifyEqual(plan.RunOrder,(1:4).');
            testCase.verifyEqual(numel(unique(plan.RunIDs)),4);
        end
        function levelsCategoricalFactorsAndReplicatesAreExplicit(testCase)
            schema=patworks.doe.FactorSchema(["Dose","Catalyst"], ...
                Types=["continuous","categorical"],Bounds=[1 3;NaN NaN], ...
                Levels={[1 2 3],["A","B"]});
            plan=patworks.doe.design(schema,Family="full-factorial", ...
                Replicates=2,Randomize=false);
            testCase.verifyEqual(height(plan.PhysicalRuns),12);
            testCase.verifyEqual(numel(unique(plan.ReplicateGroup)),6);
            testCase.verifyEqual(sort(plan.ReplicateIndex),[ones(6,1);2*ones(6,1)]);
        end
        function centersForcedRowsAndBudgetHaveNoSilentOverrun(testCase)
            schema=doetest.processSchema();
            forced=table(35,5,VariableNames={'Temperature','pH'});
            plan=patworks.doe.design(schema,Family="full-factorial", ...
                ForcedRuns=forced,CenterPoints=2,NumRuns=7,Randomize=false);
            testCase.verifyEqual(height(plan.PhysicalRuns),7);
            testCase.verifyEqual(plan.PhysicalRuns(1,:),forced);
            testCase.verifyEqual(sum(plan.RunTypes=="center"),2);
            testCase.verifyError(@() patworks.doe.design(schema, ...
                Family="full-factorial",CenterPoints=2,NumRuns=5), ...
                'patworks:doe:RunBudget');
        end
        function latinHypercubeHasOneValuePerStratum(testCase)
            plan=patworks.doe.design(doetest.processSchema(), ...
                Family="latin-hypercube",NumRuns=9,Seed=15);
            strata=floor((plan.CodedRuns{:,:}+1)/2*9);
            testCase.verifyEqual(sort(strata,1),repmat((0:8).',1,2));
            testCase.verifyGreaterThanOrEqual(plan.PhysicalRuns.Temperature,20);
            testCase.verifyLessThanOrEqual(plan.PhysicalRuns.Temperature,80);
        end
        function localSeedDoesNotConsumeTheCallerStream(testCase)
            stream=RandStream.getGlobalStream(); before=stream.State;
            first=patworks.doe.design(doetest.processSchema(), ...
                Family="latin-hypercube",NumRuns=10,Seed=99);
            second=patworks.doe.design(doetest.processSchema(), ...
                Family="latin-hypercube",NumRuns=10,Seed=99);
            testCase.verifyEqual(first.PhysicalRuns,second.PhysicalRuns);
            testCase.verifyEqual(first.RunOrder,second.RunOrder);
            testCase.verifySameHandle(RandStream.getGlobalStream(),stream);
            testCase.verifyEqual(stream.State,before);
        end
        function runIDsDoNotDependOnRandomizedOrder(testCase)
            first=patworks.doe.design(doetest.processSchema(), ...
                Family="full-factorial",Seed=10);
            second=patworks.doe.design(doetest.processSchema(), ...
                Family="full-factorial",Seed=20);
            testCase.verifyEqual(first.RunIDs,second.RunIDs);
            testCase.verifyEqual(first.PhysicalRuns,second.PhysicalRuns);
        end
        function blocksAndWholePlotsRemainContiguous(testCase)
            plan=patworks.doe.design(doetest.processSchema(), ...
                Family="full-factorial",Replicates=2, ...
                Blocks=[1;1;1;1;2;2;2;2],HardToChange="Temperature",Seed=8);
            sheet=patworks.doe.planRunSheet(plan);
            testCase.verifyEqual(sheet.Block,[ones(4,1);2*ones(4,1)]);
            testCase.verifyEqual(sum(diff(sheet.Temperature(1:4))~=0),1);
            testCase.verifyEqual(sum(diff(sheet.Temperature(5:8))~=0),1);
            testCase.verifyEqual(sort(sheet.StandardOrder),(1:8).');
        end
        function cellTextBlocksGiveOnePlanAndKeepTheirType(testCase)
            labels={'day 1';'day 1';'day 2';'day 2'};
            plan=patworks.doe.design(doetest.processSchema(), ...
                Family="full-factorial",Blocks=labels.',Seed=8);
            testCase.assertSize(plan,[1 1]);
            testCase.verifyEqual(plan.Blocks,labels);
            sheet=patworks.doe.planRunSheet(plan);
            testCase.verifyEqual(sheet.Block,labels);
            testCase.verifyEqual(sort(sheet.StandardOrder(1:2)),[1;2]);
        end
        function constrainedMixtureLatticeStaysOnSimplex(testCase)
            schema=patworks.doe.FactorSchema(["A","B","C"], ...
                Types=["mixture","mixture","mixture"], ...
                Bounds=[.2 .8;0 .8;0 .8]);
            plan=patworks.doe.design(schema,Family="mixture", ...
                MixtureDegree=5,Randomize=false);
            fractions=plan.PhysicalRuns{:,:};
            testCase.verifyEqual(sum(fractions,2),ones(height(plan.PhysicalRuns),1),AbsTol=1e-12);
            testCase.verifyGreaterThanOrEqual(fractions(:,1),.2-1e-12);
            testCase.verifyLessThanOrEqual(fractions,.8+1e-12);
        end
        function constraintsCannotBeSilentlyIgnored(testCase)
            testCase.verifyError(@() patworks.doe.design( ...
                doetest.processSchema(),Family="full-factorial", ...
                ConstraintFcn=@(runs) runs.Temperature<0), ...
                'patworks:doe:NoFeasibleRuns');
        end
        function rankDeficientDOptimalCandidateSetFailsClearly(testCase)
            candidates=table([20;20;20],[4;6;8], ...
                VariableNames={'Temperature','pH'});
            testCase.verifyError(@() patworks.doe.design( ...
                doetest.processSchema(),Family="d-optimal",NumRuns=3, ...
                Candidates=candidates,Model="linear"), ...
                'patworks:doe:RankDeficient');
        end
        function fractionalFactorialUsesAnExplicitGenerator(testCase)
            testCase.assumeTrue(~isempty(which('fracfact')) && ...
                license('test','Statistics_Toolbox'));
            schema=patworks.doe.FactorSchema(["A","B","C"], ...
                Bounds=repmat([-1 1],3,1));
            plan=patworks.doe.design(schema,Family="fractional-factorial", ...
                Generators="a b ab",Randomize=false);
            coded=plan.CodedRuns{:,:};
            testCase.verifySize(coded,[4 3]);
            testCase.verifyEqual(coded(:,3),coded(:,1).*coded(:,2),AbsTol=1e-14);
        end
        function centralCompositeUsesBoundedFaceCenteredAxialPoints(testCase)
            testCase.assumeTrue(~isempty(which('ccdesign')) && ...
                license('test','Statistics_Toolbox'));
            plan=patworks.doe.design(doetest.processSchema(), ...
                Family="central-composite",CenterPoints=2,Randomize=false);
            coded=plan.CodedRuns{:,:};
            testCase.verifyEqual(height(plan.PhysicalRuns),10);
            testCase.verifyLessThanOrEqual(abs(coded),1+1e-14);
            testCase.verifyEqual(sum(all(coded==0,2)),2);
        end
        function boxBehnkenUsesTheInstalledStatisticsEngine(testCase)
            testCase.assumeTrue(~isempty(which('bbdesign')) && ...
                license('test','Statistics_Toolbox'));
            schema=patworks.doe.FactorSchema(["A","B","C"], ...
                Bounds=repmat([-1 1],3,1));
            plan=patworks.doe.design(schema,Family="box-behnken", ...
                CenterPoints=1,Randomize=false);
            testCase.verifyEqual(height(plan.PhysicalRuns),13);
            testCase.verifyEqual(sum(all(plan.CodedRuns{:,:}==0,2)),1);
        end
        function dOptimalRetainsForcedRowsAndFitsTheRunBudget(testCase)
            testCase.assumeTrue(~isempty(which('candexch')) && ...
                license('test','Statistics_Toolbox'));
            candidates=table([20;20;50;50;80;80],[4;8;4;8;4;8], ...
                VariableNames={'Temperature','pH'});
            forced=table(35,5,VariableNames={'Temperature','pH'});
            plan=patworks.doe.design(doetest.processSchema(), ...
                Family="d-optimal",NumRuns=5,Candidates=candidates, ...
                ForcedRuns=forced,Model="linear",Seed=9);
            testCase.verifyEqual(height(plan.PhysicalRuns),5);
            testCase.verifyEqual(plan.PhysicalRuns(1,:),forced);
            testCase.verifyEqual(plan.Diagnostics.Rank,3);
            testCase.verifyFalse(plan.Provenance.GlobalOptimumCertified);
        end
    end
end
