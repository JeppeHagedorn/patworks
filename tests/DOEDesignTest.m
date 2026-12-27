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
            text=patworks.doe.design(doetest.processSchema(), ...
                Family="full-factorial",Blocks=string(labels),Seed=8);
            testCase.verifyEqual(plan.RunOrder,text.RunOrder);
            testCase.verifyEqual(plan.CodedRuns,text.CodedRuns);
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
            schema=patworks.doe.FactorSchema(["A","B","C"], ...
                Bounds=repmat([-1 1],3,1));
            plan=patworks.doe.design(schema,Family="fractional-factorial", ...
                Generators="a b ab",Randomize=false);
            coded=plan.CodedRuns{:,:};
            testCase.verifySize(coded,[4 3]);
            testCase.verifyEqual(coded(:,3),coded(:,1).*coded(:,2),AbsTol=1e-14);
            testCase.verifyEqual(plan.Provenance.Engine,"native:fractional-factorial");
        end
        function fractionalFactorialReportsConfoundingWithFactorNames(testCase)
            schema=patworks.doe.FactorSchema(["Temperature","pH","Flow"], ...
                Bounds=[20 80;4 8;1 5]);
            plan=patworks.doe.design(schema,Family="fractional-factorial", ...
                Generators="a b ab",Randomize=false);
            provenance=plan.Provenance;
            testCase.verifyEqual(plan.PhysicalRuns{:,:}, ...
                [20 4 5;20 8 1;80 4 1;80 8 5],AbsTol=1e-12);
            testCase.verifyEqual(provenance.Resolution,3);
            testCase.verifyEqual(provenance.DefiningRelation,"Temperature:pH:Flow");
            testCase.verifyClass(provenance.Confounding,'table');
            testCase.verifySize(provenance.Confounding,[6 3]);
            testCase.verifyEqual(string(provenance.Confounding.Properties.VariableNames), ...
                ["Term","Generator","Confounding"]);
            testCase.verifyEqual(provenance.Confounding.Term(4),"Temperature:pH");
            testCase.verifyEqual(provenance.Confounding.Generator,["a";"b";"ab";"ab";"b";"a"]);
            testCase.verifyEqual(provenance.Confounding.Confounding(3),"Flow + Temperature:pH");
            testCase.verifyEqual(provenance.Construction,"2^(3-1) two-level fractional factorial");
            testCase.verifyEqual(provenance.FractionInfo,struct('NumBaseFactors',2,'Rank',2, ...
                'Replication',1,'DefiningRelationComplete',true, ...
                'ResolutionIsLowerBound',false,'WordLengthPattern',[0 0 1]));
        end
        function generatorsOfAllFactorsGiveAFullFactorial(testCase)
            plan=patworks.doe.design(doetest.processSchema(), ...
                Family="fractional-factorial",Generators='a b',Randomize=false);
            testCase.verifyEqual(plan.CodedRuns{:,:},[-1 -1;-1 1;1 -1;1 1],AbsTol=1e-14);
            testCase.verifyEqual(plan.Provenance.Construction,"2^2 two-level full factorial");
            testCase.verifyEqual(plan.Provenance.Resolution,Inf);
            testCase.verifyEqual(plan.Provenance.DefiningRelation,strings(0,1));
        end
        function centralCompositeUsesBoundedFaceCenteredAxialPoints(testCase)
            plan=patworks.doe.design(doetest.processSchema(), ...
                Family="central-composite",CenterPoints=2,Randomize=false);
            coded=plan.CodedRuns{:,:};
            testCase.verifyEqual(height(plan.PhysicalRuns),10);
            testCase.verifyLessThanOrEqual(abs(coded),1+1e-14);
            testCase.verifyEqual(sum(all(coded==0,2)),2);
            testCase.verifyEqual(plan.Provenance.Engine,"native:central-composite:faced");
            testCase.verifyEqual(plan.Provenance.Construction, ...
                "2^2 factorial and 4 axial points, face centered");
        end
        function physicalCompositePointsSitOnTheDeclaredBounds(testCase)
            plan=patworks.doe.design(doetest.processSchema(), ...
                Family="central-composite",Randomize=false);
            testCase.verifyEqual(plan.PhysicalRuns{:,:}, ...
                [20 4;20 8;80 4;80 8;20 6;80 6;50 4;50 8],AbsTol=1e-12);
        end
        function inscribedCompositeHasItsAxialPointsOnTheBounds(testCase)
            % Center 50 and 6, half ranges 30 and 2; the cube at 1/sqrt(2) of them.
            plan=patworks.doe.design(doetest.processSchema(),Family="central-composite", ...
                CompositeType="inscribed",CenterPoints=1,Randomize=false);
            t=30/sqrt(2); h=2/sqrt(2);
            testCase.verifyEqual(plan.PhysicalRuns{:,:}, ...
                [50-t 6-h;50-t 6+h;50+t 6-h;50+t 6+h;20 6;80 6;50 4;50 8;50 6],AbsTol=1e-12);
            testCase.verifyEqual(plan.Provenance.Engine,"native:central-composite:inscribed");
            testCase.verifyEqual(plan.Provenance.AlgorithmSettings.CompositeType,"inscribed");
            testCase.verifyEqual(plan.Provenance.Construction, ...
                "2^2 factorial and 4 axial points, inscribed (cube at +-0.7071, rotatable)");
            testCase.verifyError(@() patworks.doe.design(doetest.processSchema(), ...
                Family="central-composite",CompositeType="circumscribed"), ...
                'MATLAB:validators:mustBeMember');
        end
        function inscribedCompositeNeedsACenterPointForTwoAndFourFactors(testCase)
            for p=2:5
                schema=patworks.doe.FactorSchema("X"+(1:p),Bounds=repmat([20 80],p,1));
                for type=["faced","inscribed"]
                    without=patworks.doe.design(schema,Family="central-composite", ...
                        CompositeType=type,Model="quadratic");
                    with=patworks.doe.design(schema,Family="central-composite", ...
                        CompositeType=type,Model="quadratic",CenterPoints=1);
                    label=type+", "+p+" factors";
                    testCase.verifyEqual(without.Diagnostics.IsFullRank, ...
                        type=="faced" || ~any(p==[2 4]),label);
                    testCase.verifyTrue(with.Diagnostics.IsFullRank,label);
                end
            end
        end
        function boxBehnkenAddsCenterPointsToTheNativeDesign(testCase)
            schema=patworks.doe.FactorSchema(["A","B","C"], ...
                Bounds=repmat([-1 1],3,1));
            plan=patworks.doe.design(schema,Family="box-behnken", ...
                CenterPoints=1,Randomize=false);
            testCase.verifyEqual(height(plan.PhysicalRuns),13);
            testCase.verifyEqual(sum(all(plan.CodedRuns{:,:}==0,2)),1);
            testCase.verifyEqual(plan.Provenance.Engine,"native:box-behnken");
            testCase.verifyEqual(plan.Provenance.Construction, ...
                "Box and Behnken (1960), Table 4, design 1: 3 blocks of 2 factors");
        end
        function classicFamiliesEqualTheReferenceThroughThePublicCall(testCase)
            reference=doetest.classicReference();
            for entry=reshape(reference.FractionalFactorial,1,[])
                verifyStandardOrder(testCase,entry.Values,"fractional-factorial",entry.Generators);
            end
            for entry=reshape(reference.CentralComposite,1,[])
                verifyStandardOrder(testCase,entry.Values,"central-composite");
            end
            for entry=reshape(reference.BoxBehnken,1,[])
                verifyStandardOrder(testCase,entry.Values,"box-behnken");
            end
        end
        function classicFamilyErrors(testCase)
            two=doetest.processSchema();
            testCase.verifyError(@() patworks.doe.design(two, ...
                Family="fractional-factorial",Generators="a b ab"), ...
                'patworks:doe:Generators');
            testCase.verifyError(@() patworks.doe.design(two, ...
                Family="fractional-factorial"),'patworks:doe:Generators');
            testCase.verifyError(@() patworks.doe.design(two, ...
                Family="box-behnken"),'patworks:doe:UnsupportedFamily');
            testCase.verifyError(@() patworks.doe.design(patworks.doe.FactorSchema("A"), ...
                Family="central-composite"),'patworks:doe:UnsupportedFamily');
            mixed=patworks.doe.FactorSchema(["A","B","Catalyst"], ...
                Types=["continuous","continuous","categorical"], ...
                Bounds=[-1 1;-1 1;NaN NaN],Levels={[],[],["X","Y","Z"]});
            for family=["fractional-factorial","central-composite","box-behnken"]
                testCase.verifyError(@() patworks.doe.design(mixed, ...
                    Family=family,Generators="a b ab"), ...
                    'patworks:doe:UnsupportedFamily',family);
            end
        end
        function fractionalFactorialTakesTwoLabels(testCase)
            schema=patworks.doe.FactorSchema(["Temperature","pH","Catalyst"], ...
                Types=["continuous","continuous","categorical"], ...
                Bounds=[20 80;4 8;NaN NaN],Levels={[],[],["X","Y"]});
            plan=patworks.doe.design(schema,Family="fractional-factorial", ...
                Generators="a b ab",Randomize=false);
            testCase.verifyEqual(plan.PhysicalRuns{:,1:2},[20 4;20 8;80 4;80 8],AbsTol=1e-12);
            testCase.verifyEqual(string(plan.PhysicalRuns.Catalyst),["Y";"X";"X";"Y"]);
            testCase.verifyEqual(plan.Provenance.Confounding.Confounding(3), ...
                "Catalyst + Temperature:pH");
            for family=["central-composite","box-behnken"]
                testCase.verifyError(@() patworks.doe.design(schema,Family=family), ...
                    'patworks:doe:UnsupportedFamily',family);
            end
        end
        function gridPlansKeepTheirRowsAndOrder(testCase)
            % Rows and execution order of version 1.2.0.
            stream=RandStream('mt19937ar','Seed',2300);
            plan=patworks.doe.design(doetest.processSchema());
            testCase.verifyEqual(plan.PhysicalRuns{:,:},[20 4;80 4;20 8;80 8],AbsTol=1e-12);
            testCase.verifyEqual(plan.RunOrder,randperm(stream,4).');
            testCase.verifyFalse(isfield(plan.Provenance,'MixturePoints'));

            stream=RandStream('mt19937ar','Seed',2300);
            plan=patworks.doe.design(doetest.mixtureSchema(),Family="mixture",MixtureDegree=2);
            testCase.verifyEqual(plan.PhysicalRuns{:,:}, ...
                [0 0 1;0 .5 .5;0 1 0;.5 0 .5;.5 .5 0;1 0 0],AbsTol=1e-14);
            testCase.verifyEqual(plan.RunOrder,randperm(stream,6).');
            testCase.verifyEqual(plan.Provenance.MixturePoints,"lattice");
        end
        function pureQuadraticModelHasNoProducts(testCase)
            plan=patworks.doe.design(doetest.processSchema(),Family="central-composite", ...
                CenterPoints=1,Model="purequadratic");
            testCase.verifyEqual(plan.Model,"purequadratic");
            testCase.verifyEqual(sortrows(plan.Terms),[0 0;0 1;0 2;1 0;2 0]);
            testCase.verifyEqual(plan.Diagnostics.ResidualDegreesOfFreedom,4);
            plan=patworks.doe.design(doetest.processSchema(),Family="d-optimal", ...
                NumRuns=7,Model="purequadratic");
            testCase.verifyEqual(plan.Diagnostics.Rank,5);
        end
        function settingsOfOtherFamiliesAreRefused(testCase)
            process=doetest.processSchema(); mixture=doetest.mixtureSchema();
            candidates=table([1;0;0],[0;1;0],[0;0;1], ...
                VariableNames={'Water','Ethanol','Acetone'});
            calls={ ...
                @() patworks.doe.design(process,FoldOver=true), ...
                @() patworks.doe.design(process,FakeFactors=0), ...
                @() patworks.doe.design(process,HypercubeCriterion="maximin"), ...
                @() patworks.doe.design(process,MixturePoints="vertices"), ...
                @() patworks.doe.design(process,Family="d-optimal",NumRuns=4, ...
                    MixturePoints="lattice"), ...
                @() patworks.doe.design(mixture,Family="d-optimal",NumRuns=3, ...
                    Candidates=candidates,MixturePoints="vertices")};
            for k=1:numel(calls)
                testCase.verifyError(calls{k},'patworks:doe:FamilyOption',"Call "+k);
            end
            % The defaults may be stated with every family.
            plan=patworks.doe.design(process,FoldOver=false,FakeFactors=[], ...
                MixtureDegree=[],MixturePoints='auto',HypercubeCriterion='random');
            testCase.verifyEqual(height(plan.PhysicalRuns),4);
            settings=plan.Provenance.AlgorithmSettings;
            testCase.verifyEqual([settings.MixtureDegree settings.FakeFactors],[3 2]);
            testCase.verifyEqual(settings.FoldOver,false);
            testCase.verifyEqual([settings.MixturePoints settings.HypercubeCriterion], ...
                ["auto" "random"]);
        end
        function wholeNumberSettingsAreChecked(testCase)
            process=doetest.processSchema();
            for name=["MixtureDegree","FakeFactors"]
                call=@(value) patworks.doe.design(process,name,value);
                testCase.verifyError(@() call(1.5),'MATLAB:validators:mustBeInteger',name);
                testCase.verifyError(@() call([1 2]),'MATLAB:validators:mustBeScalarOrEmpty',name);
                testCase.verifyError(@() call("2"),'MATLAB:validators:mustBeNumeric',name);
                testCase.verifyError(@() call(-1), ...
                    'MATLAB:validators:mustBeGreaterThanOrEqual',name);
            end
            testCase.verifyError(@() patworks.doe.design(process,MixtureDegree=0), ...
                'MATLAB:validators:mustBeGreaterThanOrEqual');
        end
        function noFamilyCallsTheStatisticsToolbox(testCase)
            folder=fullfile(fileparts(fileparts(mfilename('fullpath'))),'+patworks','+doe');
            listing=[dir(fullfile(folder,'design.m'));dir(fullfile(folder,'+internal','*.m'))];
            testCase.assertGreaterThan(numel(listing),1);
            for k=1:numel(listing)
                calls=regexp(fileread(fullfile(listing(k).folder,listing(k).name)), ...
                    '\<(fracfact|ccdesign|bbdesign|candexch|rowexch|cordexch|statset)\s*\(','match');
                testCase.verifyEmpty(calls,listing(k).name);
            end
        end
        function classicFamiliesEqualTheInstalledToolbox(testCase)
            testCase.assumeTrue(license('test','Statistics_Toolbox') && ...
                ~isempty(which('fracfact')) && ~isempty(which('ccdesign')) && ...
                ~isempty(which('bbdesign')), ...
                "Statistics and Machine Learning Toolbox is not installed and licensed: parity is not checked.");
            verifyStandardOrder(testCase,fracfact('a b c d abc bcd'), ...
                "fractional-factorial","a b c d abc bcd");
            verifyStandardOrder(testCase,ccdesign(3,'Type','faced','Fraction',0,'Center',0), ...
                "central-composite");
            for k=[3 6]
                verifyStandardOrder(testCase,bbdesign(k,'Center',0),"box-behnken");
            end
        end
        function dOptimalRetainsForcedRowsAndFitsTheRunBudget(testCase)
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
        function nativeSearchMatchesCandexch(testCase)
            % Both searches get the same candidates, fixed rows and number of
            % starts. The ratios lie between 0.9987 and 1.0148 (R2026b, these
            % problems and seeds), so the limit 0.98 leaves room for another
            % random stream. The log lines marked DOE-CANDEXCH give them.
            testCase.assumeTrue(license('test','Statistics_Toolbox') && ...
                ~isempty(which('candexch')), ...
                "Statistics and Machine Learning Toolbox is not installed and licensed: candexch is not compared.");
            problems=searchProblems();
            for k=1:numel(problems)
                problem=problems(k); q=size(problem.C,2); ratio=zeros(1,5);
                for seed=1:5
                    native=patworks.doe.internal.exchangeDesign(problem.C,problem.NumRuns, ...
                        FixedRows=problem.F,AvoidDuplicates=problem.AvoidDuplicates, ...
                        NumStarts=10,Stream=RandStream('mt19937ar','Seed',seed));
                    settings=statset('Streams',RandStream('mt19937ar','Seed',seed),'UseParallel',false);
                    toolbox=candexch(problem.C,problem.NumRuns,'FixedRows',problem.F, ...
                        'NumTries',10,'AvoidDuplicates',problem.AvoidDuplicates, ...
                        'Display','off','Options',settings);
                    ratio(seed)=exp((logDeterminant([problem.C(native,:);problem.F])- ...
                        logDeterminant([problem.C(toolbox,:);problem.F]))/q);
                end
                testCase.log(1,"DOE-CANDEXCH "+problem.Name+": D-efficiency relative to candexch "+ ...
                    join(compose("%.6f",ratio)," "));
                limit=.98;
                if problem.UniqueOptimum, limit=1-1e-9; end
                testCase.verifyGreaterThanOrEqual(ratio,limit,problem.Name);
            end
        end
    end
end

function problems=searchProblems()
    % The enumerated cases with one optimal design, and larger problems.
    problems=struct('Name',{},'C',{},'F',{},'NumRuns',{},'AvoidDuplicates',{},'UniqueOptimum',{});
    reference=doetest.exchangeReference();
    for item=reshape(reference.Optima,1,[])
        if size(item.OptimalD,1)==1
            problems(end+1)=struct('Name',item.Name,'C',item.C,'F',item.F,'NumRuns',item.NumRuns, ...
                'AvoidDuplicates',item.AvoidDuplicates,'UniqueOptimum',true); %#ok<AGROW>
        end
    end
    sizes={4,"quadratic",20;6,"quadratic",34;7,"linear",12};
    for k=1:size(sizes,1)
        [p,model,numRuns]=sizes{k,:};
        schema=patworks.doe.FactorSchema("X"+(1:p));
        problems(end+1)=gridProblem(p+" factors, "+model,schema,3,model,numRuns); %#ok<AGROW>
    end
    schema=patworks.doe.FactorSchema(["Temperature","pH","Water","Ethanol","Acetone"], ...
        Types=["continuous","continuous","mixture","mixture","mixture"], ...
        Bounds=[20 80;4 8;.2 .8;0 .8;0 .8]);
    problems(end+1)=gridProblem("mixture and process factors",schema,5,"quadratic",20);
end

function problem=gridProblem(name,schema,degree,model,numRuns)
    runs=patworks.doe.internal.candidateGrid(schema,degree,true,50000);
    C=patworks.doe.modelMatrix(schema,runs,Model=model);
    problem=struct('Name',name,'C',C,'F',zeros(0,size(C,2)),'NumRuns',numRuns, ...
        'AvoidDuplicates',true,'UniqueOptimum',false);
end

function value=logDeterminant(rows)
    [~,r]=qr(rows,0);
    value=2*sum(log(abs(diag(r))));
end

function verifyStandardOrder(testCase,expected,family,generators)
    % The plan on -1..1 bounds holds the EXPECTED coded rows in their order.
    if nargin<4, generators=""; end
    [n,p]=size(expected);
    schema=patworks.doe.FactorSchema("X"+(1:p),Bounds=repmat([-1 1],p,1));
    plan=patworks.doe.design(schema,Family=family,Generators=generators,Randomize=false);
    label=family+" "+generators+", "+p+" factors";
    testCase.verifyEqual(plan.CodedRuns{:,:},expected,label,AbsTol=1e-14);
    testCase.verifyEqual(plan.RunIDs,"RUN-"+compose("%06d",(1:n).'),label);
    testCase.verifyEqual(plan.RunOrder,(1:n).',label);
end
