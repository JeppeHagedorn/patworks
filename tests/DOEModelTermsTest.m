classdef DOEModelTermsTest < matlab.unittest.TestCase
    %DOEModelTermsTest - Model terms, category coding, aliases and term sums
    %   Expected values are closed forms or come from
    %   tests/fixtures/doe_analysis_reference.json (nested least-squares fits
    %   in statsmodels) and doe_screening_reference.json (independent
    %   constructions); their generators are in the same folder.

    methods (TestClassSetup)
        function addPackage(testCase)
            tests=fileparts(mfilename('fullpath'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(tests)));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(tests));
        end
    end

    methods (Test)
        function pureQuadraticColumns(testCase)
            runs=table([20;50;80],[4;8;5],VariableNames={'Temperature','pH'});
            [matrix,info]=patworks.doe.modelMatrix(doetest.processSchema(),runs, ...
                Model="purequadratic");
            testCase.verifyEqual(info.TermNames, ...
                ["Intercept","Temperature","pH","Temperature^2","pH^2"]);
            testCase.verifyEqual(info.Model,"purequadratic");
            testCase.verifyEqual(matrix,[1 -1 -1 1 1;1 0 1 0 1;1 1 -.5 1 .25],AbsTol=1e-14);
        end

        function pureQuadraticSkipsCategories(testCase)
            schema=patworks.doe.FactorSchema(["Dose","Catalyst"],Bounds=[-1 1;NaN NaN], ...
                Types=["continuous","categorical"],Levels={[],["A","B","C"]});
            [~,info]=patworks.doe.modelMatrix(schema, ...
                table(0,"B",VariableNames={'Dose','Catalyst'}),Model="purequadratic");
            testCase.verifyEqual(info.TermNames, ...
                ["Intercept","Dose","Catalyst=B","Catalyst=C","Dose^2"]);
        end

        function effectCodingSumsToZero(testCase)
            [schema,runs]=threeLabels();
            [matrix,info]=patworks.doe.modelMatrix(schema,runs,CategoryCoding="effect");
            testCase.verifyEqual(matrix,[1 -1 -1;1 1 0;1 0 1]);
            testCase.verifyEqual(info.TermNames,["Intercept","Catalyst=B","Catalyst=C"]);
            testCase.verifyEqual(info.CategoryCoding,"effect");
            % An exponent above 1 names the same indicator, as for treatment coding.
            squared=patworks.doe.modelMatrix(schema,runs,Terms=[0 0;2 0;0 3], ...
                CategoryCoding="effect");
            testCase.verifyEqual(squared,matrix);
        end

        function defaultCodingUnchanged(testCase)
            [schema,runs]=threeLabels();
            [matrix,info]=patworks.doe.modelMatrix(schema,runs);
            testCase.verifyEqual(matrix,[1 0 0;1 1 0;1 0 1]);
            testCase.verifyEqual(info.CategoryCoding,"treatment");
        end

        function aliasMatrixOfHalfFraction(testCase)
            schema=patworks.doe.FactorSchema(["A","B","C","D"]);
            plan=patworks.doe.design(schema,Family="fractional-factorial", ...
                Generators="a b c abc");
            aliases=patworks.doe.aliasMatrix(plan);
            testCase.verifyEqual(string(aliases.Properties.RowNames), ...
                ["Intercept";"A";"B";"C";"D"]);
            testCase.verifyEqual(string(aliases.Properties.VariableNames), ...
                ["A:B","A:C","A:D","B:C","B:D","C:D"]);
            testCase.verifyEqual(aliases{:,:},zeros(5,6));

            plan=patworks.doe.design(schema,Family="fractional-factorial", ...
                Generators="a b c abc",Terms=[zeros(1,4);eye(4);1 1 0 0]);
            aliases=patworks.doe.aliasMatrix(plan);
            testCase.verifyEqual(string(aliases.Properties.VariableNames), ...
                ["A:C","A:D","B:C","B:D","C:D"]);
            expected=zeros(6,5); expected(6,5)=1;
            testCase.verifyEqual(aliases{:,:},expected,AbsTol=1e-12);
        end

        function aliasMatrixOfTwelveRuns(testCase)
            % Plackett and Burman (1946), 12 runs, first five columns.
            first=double('++-+++---+-'=='+')*2-1;
            values=-ones(12,11);
            for row=1:11, values(row,:)=circshift(first,row-1,2); end
            aliases=patworks.doe.aliasMatrix(planOf(values(:,1:5)));
            entries=abs(aliases{:,:});
            testCase.verifyEqual(sort(entries(:)),[zeros(30,1);ones(30,1)/3],AbsTol=1e-12);
        end

        function aliasMatrixOfDSD(testCase)
            % Six factors in 17 runs: every column has 14 nonzero settings.
            reference=readReference('doe_screening_reference.json');
            item=reference.Screening(2);
            testCase.assertEqual([item.NumFactors item.Order size(item.Runs,1)],[6 8 17]);
            plan=planOf(item.Runs);
            aliases=patworks.doe.aliasMatrix(plan,Omitted="quadratic");
            testCase.verifySize(aliases,[7 21]);
            testCase.verifyEqual(aliases{2:7,:},zeros(6,21));
            testCase.verifyEqual(aliases{1,:},[zeros(1,15),repmat(14/17,1,6)],AbsTol=1e-12);
            squares=patworks.doe.aliasMatrix(plan,Omitted="purequadratic");
            testCase.verifyEqual(string(squares.Properties.VariableNames),"X"+(1:6)+"^2");
            testCase.verifyEqual(squares{:,:},aliases{:,16:21},AbsTol=1e-14);
        end

        function categoriesUseEffectCoding(testCase)
            % A balanced factorial has no aliases. Treatment coding would show
            % the dose effect of the first label instead of the average one.
            schema=patworks.doe.FactorSchema(["Dose","Catalyst"],Bounds=[0 1;NaN NaN], ...
                Types=["continuous","categorical"],Levels={[],["A","B","C"]});
            plan=patworks.doe.design(schema,Family="full-factorial");
            aliases=patworks.doe.aliasMatrix(plan);
            testCase.verifyEqual(string(aliases.Properties.VariableNames), ...
                ["Dose:Catalyst=B","Dose:Catalyst=C"]);
            testCase.verifyEqual(aliases{:,:},zeros(4,2));
        end

        function aliasesFollowTheFittedModel(testCase)
            % Without the lower-order terms effect coding is another model.
            % The fitted column is Dose where the label is B, so an omitted
            % Dose effect shifts its coefficient by exactly 1.
            schema=patworks.doe.FactorSchema(["Dose","Catalyst"],Bounds=[-1 1;NaN NaN], ...
                Types=["continuous","categorical"],Levels={[],["A","B"]});
            runs=table([-1;1;-1;1],["A";"A";"B";"B"],VariableNames={'Dose','Catalyst'});
            plan=struct('Schema',schema,'PhysicalRuns',runs,'Model',"linear", ...
                'Terms',[0 0;1 1]);
            aliases=patworks.doe.aliasMatrix(plan);
            testCase.verifyEqual(string(aliases.Properties.RowNames), ...
                ["Intercept";"Dose:Catalyst=B"]);
            testCase.verifyEqual(string(aliases.Properties.VariableNames), ...
                ["Dose","Catalyst=B"]);
            testCase.verifyEqual(aliases{:,:},[0 .5;1 0],AbsTol=1e-12);
            fitted=patworks.doe.fitResponseSurface(schema,runs,2*runs.Dose,Terms=plan.Terms);
            testCase.verifyEqual(fitted.Coefficients,2*aliases.Dose,AbsTol=1e-12);

            % One indicator of three labels: the reference is A and C together.
            [schema,runs]=threeLabels();
            plan=struct('Schema',schema,'PhysicalRuns',runs,'Model',"linear", ...
                'Terms',[0 0;1 0]);
            aliases=patworks.doe.aliasMatrix(plan);
            testCase.verifyEqual(string(aliases.Properties.VariableNames),"Catalyst=C");
            testCase.verifyEqual(aliases{:,:},[.5;-.5],AbsTol=1e-12);
        end

        function oneRuleForTheCategoryCoding(testCase)
            % analyze and designPower test the same columns, so the sums of
            % squares of a response without noise are the noncentralities.
            schema=patworks.doe.FactorSchema(["Dose","Catalyst"],Bounds=[-1 1;NaN NaN], ...
                Types=["continuous","categorical"],Levels={[-1 0 1],["A","B","C"]});
            complete=[0 0 0;eye(3);1 1 0;1 0 1];
            coefficients=[1;2;-1;.5;.7;-.3]; keep={1:6,[1 3 4 5 6]};
            expected=["effect","treatment"];
            for k=1:2
                plan=patworks.doe.design(schema,Terms=complete(keep{k},:));
                stated=patworks.doe.modelMatrix(schema,plan.PhysicalRuns,Terms=plan.Terms);
                [~,coding]=patworks.doe.internal.effectCoding(schema,plan.PhysicalRuns, ...
                    plan.Model,plan.Terms,stated);
                testCase.verifyEqual(coding,expected(k));
                model=patworks.doe.fitResponseSurface(schema,plan.PhysicalRuns, ...
                    stated*coefficients(keep{k}),Terms=plan.Terms);
                anova=model.analyze().Anova;
                power=patworks.doe.designPower(plan,Coefficients=coefficients(keep{k}));
                testCase.verifyEqual(anova.Source(anova.RowType=="term"),power.Term);
                testCase.verifyEqual(power.Noncentrality, ...
                    anova.SumSq(anova.RowType=="term"),RelTol=1e-10);
            end
            % Without categories there is nothing to choose.
            matrix=[1 -1;1 1];
            [same,coding]=patworks.doe.internal.effectCoding(patworks.doe.FactorSchema("Dose"), ...
                table([-1;1],VariableNames={'Dose'}),"linear",[],matrix);
            testCase.verifyEqual(same,matrix);
            testCase.verifyEqual(coding,"effect");
        end

        function nothingOmittedGivesNoVariables(testCase)
            plan=patworks.doe.design(doetest.processSchema(),Model="interactions");
            aliases=patworks.doe.aliasMatrix(plan);
            testCase.verifySize(aliases,[4 0]);
            testCase.verifyEqual(string(aliases.Properties.RowNames), ...
                ["Intercept";"Temperature";"pH";"Temperature:pH"]);
        end

        function longTermNamesAreShortened(testCase)
            long=string(repmat('x',1,namelengthmax-5));
            schema=patworks.doe.FactorSchema(["Dose","Catalyst"],Bounds=[0 1;NaN NaN], ...
                Types=["continuous","categorical"],Levels={[],["A",long+"1",long+"2"]});
            aliases=patworks.doe.aliasMatrix(patworks.doe.design(schema));
            names=string(aliases.Properties.VariableNames);
            testCase.verifyLessThanOrEqual(strlength(names),namelengthmax);
            testCase.verifyEqual(numel(unique(names)),2);
            testCase.verifyEqual(string(aliases.Properties.VariableDescriptions), ...
                "Dose:Catalyst="+long+["1","2"]);
        end

        function rankDeficientPlanErrors(testCase)
            plan=patworks.doe.design(patworks.doe.FactorSchema(["A","B","C"]), ...
                Family="fractional-factorial",Generators="a b ab",Model="interactions");
            testCase.verifyError(@() patworks.doe.aliasMatrix(plan), ...
                'patworks:doe:RankDeficient');
            % As many runs as terms, but two columns are equal.
            plan=planOf([-1 -1;1 1;0 0]);
            testCase.verifyError(@() patworks.doe.aliasMatrix(plan), ...
                'patworks:doe:RankDeficient');
        end

        function termGroupsJoinIndicatorsAndParts(testCase)
            % A factor and the mixture group share the name "mixture".
            schema=patworks.doe.FactorSchema(["mixture","Catalyst","Water","Oil","Wax"], ...
                Types=["continuous","categorical","mixture","mixture","mixture"], ...
                Levels={[],["A","B","C"],[],[],[]});
            runs=table(0,"A",.2,.3,.5,VariableNames=cellstr(schema.Names));
            [~,info]=patworks.doe.modelMatrix(schema,runs,Model="quadratic");
            groups=patworks.doe.internal.termGroups(schema,info);
            testCase.verifyEqual(groups.Label,["Intercept";"mixture";"Catalyst";"mixture"; ...
                "mixture:Catalyst";"mixture:mixture";"Catalyst:mixture";"mixture^2";"mixture^2"]);
            testCase.verifyEqual(groups.Signature, ...
                [0 0 0;1 0 0;0 1 0;0 0 1;1 1 0;1 0 1;0 1 1;0 0 2;2 0 0]);
            % Intercept, 5 linear, 9 products, then the squares of the factor and two parts.
            testCase.verifyEqual(groups.Index, ...
                [1;2;3;3;4;4;5;5;6;6;7;7;7;7;8;9;8;8]);
            testCase.verifyEqual(groups.IsMixtureUnit,[false false true]);
            testCase.verifyEqual(groups.UnitSource,[1 2 3]);
        end

        function termGroupsOfOnePartMixture(testCase)
            schema=patworks.doe.FactorSchema("Water",Types="mixture");
            [matrix,info]=patworks.doe.modelMatrix(schema,table(1,VariableNames={'Water'}));
            groups=patworks.doe.internal.termGroups(schema,info);
            testCase.verifyEqual(matrix,1);
            testCase.verifyEqual(groups.Label,"Intercept");
            testCase.verifyEqual(groups.Index,1);
            result=patworks.doe.internal.termSumsOfSquares(matrix,groups,2,"partial");
            testCase.verifyEqual(result.SumSq,NaN);
            testCase.verifyEqual(result.DF,0);
        end

        function termSumsMatchNestedFits(testCase)
            % Unbalanced dose by three catalysts, two responses in one call.
            cases={referenceCase('doseCatalyst1'),referenceCase('doseCatalyst2')};
            schema=patworks.doe.FactorSchema(["Dose","Catalyst"],Bounds=[1 3;NaN NaN], ...
                Types=["continuous","categorical"],Levels={[],["A","B","C"]});
            labels=["A";"B";"C"];
            runs=table(cases{1}.Dose,labels(cases{1}.Catalyst),VariableNames={'Dose','Catalyst'});
            [matrix,info]=patworks.doe.modelMatrix(schema,runs,Model="interactions", ...
                CategoryCoding="effect");
            groups=patworks.doe.internal.termGroups(schema,info);
            testCase.verifyEqual(groups.Label,["Intercept";"Dose";"Catalyst";"Dose:Catalyst"]);
            y=[cases{1}.Response,cases{2}.Response];
            for type=["Partial","Sequential"]
                result=patworks.doe.internal.termSumsOfSquares(matrix,groups,y,lower(type));
                testCase.verifyEqual(result.DF,[0;1;2;2]);
                testCase.verifyEqual(result.SumSq(1,:),[NaN NaN]);
                for response=1:2
                    terms=cases{response}.Terms; dfe=cases{response}.DFE;
                    testCase.verifyEqual(result.SumSq(2:4,response), ...
                        reshape([terms.(type)],[],1),RelTol=1e-7);
                    F=result.SumSq(2:4,response)./result.DF(2:4)/(cases{response}.SSE/dfe);
                    testCase.verifyEqual(patworks.doe.internal.fUpperTail(F,result.DF(2:4),dfe), ...
                        reshape([terms.(type+"P")],[],1),RelTol=1e-7);
                end
                for g=2:4
                    basis=result.U{g};
                    testCase.verifyEqual(basis.'*basis,eye(result.DF(g)),AbsTol=1e-13);
                end
            end
        end

        function mixtureSumsDoNotDependOnTheDroppedPart(testCase)
            % Flare data of McLean and Anderson (1966).
            item=referenceCase('flare1966');
            names=["Magnesium","Nitrate","Strontium","Binder"];
            bounds=[.4 .6;.1 .5;.1 .5;.03 .08];
            for order=[1 2 3 4;4 2 1 3;2 3 4 1].'
                schema=patworks.doe.FactorSchema(names(order),Types=repmat("mixture",1,4), ...
                    Bounds=bounds(order,:));
                runs=array2table(item.Runs(:,order),VariableNames=cellstr(names(order)));
                [matrix,info]=patworks.doe.modelMatrix(schema,runs,Model="quadratic");
                groups=patworks.doe.internal.termGroups(schema,info);
                testCase.verifyEqual(groups.Label,["Intercept";"mixture";"mixture^2"]);
                result=patworks.doe.internal.termSumsOfSquares(matrix,groups, ...
                    item.Response,"partial");
                testCase.verifyEqual(result.DF,[0;3;6]);
                testCase.verifyEqual(result.SumSq(2:3),[item.MixtureSS;item.Mixture2SS], ...
                    RelTol=1e-6);
            end
        end

        function blockColumnsStayInEveryComparison(testCase)
            item=referenceCase('fixedBlocks');
            schema=patworks.doe.FactorSchema(["X1","X2"]);
            runs=array2table(item.Runs,VariableNames={'X1','X2'});
            [matrix,info]=patworks.doe.modelMatrix(schema,runs,Model="quadratic");
            groups=patworks.doe.internal.termGroups(schema,info);
            result=patworks.doe.internal.termSumsOfSquares(matrix,groups,item.Response, ...
                "partial",double(item.Blocks==1)-double(item.Blocks==2));
            testCase.verifyEqual(groups.Label(2:6),string({item.Terms.Source}).');
            testCase.verifyEqual(result.SumSq(2:6),[item.Terms.Partial].',RelTol=1e-8);
        end

        function roundingCountsAsZero(testCase)
            % A constant response and one without an effect of the second factor.
            values=[-1 -1;1 -1;-1 1;1 1;0 0];
            schema=patworks.doe.FactorSchema(["X1","X2"]);
            [matrix,info]=patworks.doe.modelMatrix(schema, ...
                array2table(values,VariableNames={'X1','X2'}));
            groups=patworks.doe.internal.termGroups(schema,info);
            y=[repmat(.3,5,1),.3+.1*values(:,1)];
            result=patworks.doe.internal.termSumsOfSquares(matrix,groups,y,"partial");
            testCase.verifyEqual(result.SumSq,[NaN NaN;0 .04;0 0],AbsTol=1e-15);
            testCase.verifyEqual(result.SumSq([2 3 6]),[0 0 0]);
            % No response: the bases alone.
            result=patworks.doe.internal.termSumsOfSquares(matrix,groups,zeros(5,0),"partial");
            testCase.verifySize(result.SumSq,[3 0]);
            testCase.verifySize(result.U{2},[5 1]);
        end

        function upperTailOfF(testCase)
            tail=@patworks.doe.internal.fUpperTail;
            testCase.verifyEqual(tail([NaN 0 Inf 1],[1 1 1 0],[5 5 5 5]),[NaN 1 0 NaN],AbsTol=1e-15);
            % Two numerator degrees of freedom: (1+2F/df2)^(-df2/2).
            testCase.verifyEqual(tail([.5;3;40],2,[1 4 9]), ...
                (1+2*[.5;3;40]./[1 4 9]).^(-[1 4 9]/2),RelTol=1e-12);
            testCase.verifyEqual(tail(2,2,[4 Inf -1]),[.25 NaN NaN],RelTol=1e-12);
            testCase.verifyEqual(tail(-1e-17,3,7),1,AbsTol=1e-15);
        end

        function criticalValueOfT(testCase)
            critical=@patworks.doe.internal.tCritical;
            testCase.verifyEqual(critical(.05,[0;10;NaN]),[NaN;2.2281388519862747;NaN],RelTol=1e-12);
            % One degree of freedom: tan(pi/2*(1-alpha)).
            testCase.verifyEqual(critical(.1,1),tan(.45*pi),RelTol=1e-12);
            schema=patworks.doe.FactorSchema("Dose",Bounds=[0 1]);
            runs=table([0;.2;.5;.9;1],VariableNames={'Dose'});
            model=patworks.doe.fitResponseSurface(schema,runs,[1;2;4;3;5]);
            for confidence=[.95 .9]
                [~,~,~,details]=model.predict(runs,Confidence=confidence);
                testCase.verifyEqual(critical(details.Alpha,model.DFE),details.CriticalValue);
            end
        end
    end
end

function plan=planOf(values)
    % The fields aliasMatrix reads, for factors X1, X2, ... on the coded scale.
    names="X"+(1:size(values,2));
    plan=struct('Schema',patworks.doe.FactorSchema(names), ...
        'PhysicalRuns',array2table(values,VariableNames=cellstr(names)), ...
        'Model',"linear",'Terms',[]);
end

function [schema,runs]=threeLabels()
    schema=patworks.doe.FactorSchema("Catalyst",Types="categorical", ...
        Levels={["A","B","C"]});
    runs=table(["A";"B";"C"],VariableNames={'Catalyst'});
end

function reference=readReference(name)
    folder=fullfile(fileparts(mfilename('fullpath')),'fixtures');
    reference=jsondecode(fileread(fullfile(folder,name)));
end

function item=referenceCase(name)
    % The cases have different fields, so jsondecode returns a cell array.
    reference=readReference('doe_analysis_reference.json');
    item=reference.Cases{cellfun(@(c) strcmp(c.Name,name),reference.Cases)};
end
