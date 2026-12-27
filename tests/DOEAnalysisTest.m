classdef DOEAnalysisTest < matlab.unittest.TestCase
    %DOEAnalysisTest - Analysis table of a fitted response surface
    %   Expected values are published, closed forms, or come from
    %   tests/fixtures/doe_analysis_reference.json (statsmodels; the generator
    %   is in the same folder) and doe_mixed_reference.json.

    methods (TestClassSetup)
        function addPackage(testCase)
            tests=fileparts(mfilename('fullpath'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(tests)));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(tests));
        end
    end

    methods (Test)
        function boxBehnkenExampleMatchesThePaper(testCase)
            % Box and Behnken (1960), Table 6.
            result=boxBehnken().analyze();
            residual=result.Anova(result.Anova.RowType=="residual",:);
            testCase.verifyEqual(residual.SumSq,126.71,AbsTol=.005);
            testCase.verifyEqual(residual.DF,12);
        end

        function coefficientTableMatchesStatsmodels(testCase)
            for name=["boxBehnken1960","doseCatalyst1","doseCatalyst2"]
                [model,item]=fitReference(name);
                rows=model.analyze().Coefficients;
                testCase.verifyEqual(rows.Term,model.TermNames.');
                testCase.verifyEqual(rows.Response,repmat("Y1",numel(model.TermNames),1));
                testCase.verifyEqual(rows.Estimate,item.Coefficients,RelTol=1e-8);
                testCase.verifyEqual(rows.DFE,repmat(item.DFE,height(rows),1));
                for column=["StandardError","tStatistic","pValue","Lower","Upper","VIF"]
                    testCase.verifyEqual(rows.(column),item.(column),RelTol=1e-8);
                end
            end
        end

        function termRowsMatchNestedFits(testCase)
            for name=["boxBehnken1960","doseCatalyst1","doseCatalyst2"]
                [model,item]=fitReference(name);
                for type=["Partial","Sequential"]
                    result=model.analyze(SumOfSquares=lower(type));
                    testCase.verifyEqual(result.SumOfSquares,lower(type));
                    rows=result.Anova(result.Anova.RowType=="term",:);
                    testCase.verifyEqual(rows.Source,string({item.Terms.Source}).');
                    testCase.verifyEqual(rows.DF,[item.Terms.DF].');
                    testCase.verifyEqual(rows.DenominatorDF,repmat(item.DFE,height(rows),1));
                    testCase.verifyEqual(rows.SumSq,[item.Terms.(type)].',RelTol=1e-7);
                    testCase.verifyEqual(rows.MeanSq,rows.SumSq./rows.DF,RelTol=1e-14);
                    testCase.verifyEqual(rows.F,[item.Terms.(type+"F")].',RelTol=1e-7);
                    testCase.verifyEqual(rows.pValue,[item.Terms.(type+"P")].',RelTol=1e-7);
                    whole=result.Anova(result.Anova.RowType=="model",:);
                    testCase.verifyEqual(whole.DF,item.TotalDF-item.DFE);
                    testCase.verifyEqual(whole.F,item.ModelF,RelTol=1e-8);
                    testCase.verifyEqual(whole.pValue,item.ModelP,RelTol=1e-8);
                end
            end
        end

        function coefficientIntervalMatchesPredict(testCase)
            model=boxBehnken();
            center=array2table(zeros(1,4),VariableNames=model.Schema.Names);
            for confidence=[.95 .9]
                result=model.analyze(Confidence=confidence);
                [~,lower,upper]=model.predict(center,Confidence=confidence);
                testCase.verifyEqual(result.Coefficients{1,["Lower","Upper"]}, ...
                    [lower upper],RelTol=1e-12);
                testCase.verifyEqual(result.Confidence,confidence,AbsTol=1e-15);
            end
        end

        function lackOfFitUsesReplicates(testCase)
            literal=[.998778,.598532;1.440245,.310205];
            names=["boxBehnken1960","doseCatalyst1"];
            for k=1:2
                [model,item]=fitReference(names(k));
                result=model.analyze(); anova=result.Anova;
                lack=anova(anova.RowType=="lack-of-fit",:);
                pure=anova(anova.RowType=="pure-error",:);
                testCase.verifyEqual([lack.F lack.pValue],literal(k,:),AbsTol=1e-6);
                testCase.verifyEqual([lack.F lack.pValue],[item.LackOfFitF item.LackOfFitP], ...
                    RelTol=1e-8);
                testCase.verifyEqual([lack.DF lack.DenominatorDF pure.DF], ...
                    [item.LackOfFitDF item.PureErrorDF item.PureErrorDF]);
                testCase.verifyEqual(pure.SumSq,item.PureErrorSS,RelTol=1e-8);
                testCase.verifyTrue(all(isnan([pure.F pure.pValue pure.DenominatorDF])));
                testCase.verifyEqual(result.Statistics.LackOfFitP,lack.pValue);
            end
        end

        function statisticsMatchStatsmodels(testCase)
            for name=["boxBehnken1960","doseCatalyst1","doseCatalyst2","noIntercept"]
                [model,item]=fitReference(name);
                statistics=model.analyze().Statistics;
                testCase.verifyEqual([statistics.NumRuns statistics.DFE],[item.NumRuns item.DFE]);
                testCase.verifyEqual(statistics.ResidualSD,sqrt(item.SSE/item.DFE),RelTol=1e-10);
                for column=["R2","AdjustedR2","PredictedR2","PRESS"]
                    testCase.verifyEqual(statistics.(column),item.(column),RelTol=1e-8);
                end
                testCase.verifyEqual(statistics.TotalCorrected,name~="noIntercept");
            end
        end

        function sequentialSumsAddUp(testCase)
            model=fitReference("doseCatalyst1");
            anova=model.analyze(SumOfSquares="sequential").Anova;
            total=@(type) sum(anova.SumSq(ismember(anova.RowType,type)));
            count=@(type) sum(anova.DF(ismember(anova.RowType,type)));
            for value={total,count}
                add=value{1};
                testCase.verifyEqual(add("term"),add("model"),RelTol=1e-12);
                testCase.verifyEqual(add(["model","residual"]),add("total"),RelTol=1e-12);
                testCase.verifyEqual(add(["lack-of-fit","pure-error"]),add("residual"), ...
                    RelTol=1e-12);
            end
        end

        function orthogonalPlanHasUnitVIF(testCase)
            model=cube();
            partial=model.analyze(); sequential=model.analyze(SumOfSquares="sequential");
            testCase.verifyEqual(partial.Coefficients.VIF,[NaN;ones(6,1)],AbsTol=1e-12);
            % Contrast sums of the 2^3 factorial, squared, over eight.
            rows=partial.Anova.RowType=="term";
            testCase.verifyEqual(partial.Anova.Source(rows),["A";"B";"C";"A:B";"A:C";"B:C"]);
            testCase.verifyEqual(partial.Anova.SumSq(rows),[4.5;50;1058;0;200;4.5],RelTol=1e-10);
            testCase.verifyEqual(sequential.Anova.SumSq,partial.Anova.SumSq,AbsTol=1e-9);
        end

        function noReplicatesGivesNaNLackOfFit(testCase)
            result=cube().analyze(); anova=result.Anova;
            testCase.verifyEqual(anova.DF(anova.RowType=="pure-error"),0);
            lack=anova(anova.RowType=="lack-of-fit",:);
            testCase.verifyEqual([lack.DF lack.DenominatorDF],[1 0]);
            testCase.verifyEqual(lack.SumSq,.5,RelTol=1e-10);
            testCase.verifyTrue(isnan(lack.F) && isnan(lack.pValue));
            testCase.verifyTrue(any(contains(result.Notes,"No runs were repeated")));
        end

        function blendingMatchesScheffe(testCase)
            % Flare data of McLean and Anderson (1966), against a direct fit of
            % the Scheffe columns.
            names=["Magnesium","Nitrate","Strontium","Binder"];
            pairs=nchoosek(1:4,2);
            keys=[names.';sortedNames(reshape(names(pairs(:,1))+":"+names(pairs(:,2)),[],1))];
            for order=[1 2 3 4;4 2 1 3].'
                for form=["Linear","Quadratic"]
                    [model,item]=fitFlare(order,lower(form));
                    result=model.analyze(); blending=result.Blending;
                    expected=item.("Scheffe"+form); numRows=numel(expected);
                    testCase.assertEqual(height(blending),numRows);
                    testCase.verifyEqual(blending.Term(1:4),names(order).');
                    [found,at]=ismember(sortedNames(blending.Term),keys);
                    testCase.assertTrue(all(found));
                    testCase.verifyEqual(blending.Estimate,expected(at),RelTol=1e-6);
                    errors=item.("Scheffe"+form+"SE");
                    testCase.verifyEqual(blending.StandardError,errors(at),RelTol=1e-6);
                    testCase.verifyEqual(isnan(blending.tStatistic),(1:numRows).'<=4);
                    testCase.verifyEqual(isnan(blending.pValue),(1:numRows).'<=4);
                    testCase.verifyTrue(all(isfinite(blending.Lower) & isfinite(blending.Upper)));
                    testCase.verifyTrue(any(contains(result.Notes, ...
                        "left out ("+names(order(4))+")")));
                end
            end
        end

        function incompleteBlendingIsExplained(testCase)
            result=fitFlare(1:4,"interactions").analyze();
            testCase.verifyEqual(height(result.Blending),0);
            testCase.verifyTrue(any(contains(result.Notes,"Blending is empty")));
            result=cube().analyze();
            testCase.verifyEqual(height(result.Blending),0);
            testCase.verifyEqual(string(result.Blending.Properties.VariableNames), ...
                ["Response","Term","Estimate","StandardError","DFE","tStatistic", ...
                "pValue","Lower","Upper"]);
            testCase.verifyFalse(any(contains(result.Notes,"Blending")));
            % Two mixture groups.
            schema=patworks.doe.FactorSchema(["a","b","c","d"],Types=repmat("mixture",1,4), ...
                MixtureGroups=["first","first","second","second"]);
            a=[0;.5;1;.25;.75]; c=[0;1;.5;.75;.25];
            model=patworks.doe.fitResponseSurface(schema,table(a,1-a,c,1-c, ...
                VariableNames=["a","b","c","d"]),[0;1;2;3;5]);
            result=model.analyze();
            testCase.verifyEqual(height(result.Blending),0);
            testCase.verifyTrue(any(contains(result.Notes,"one mixture group")));
            testCase.verifyEqual(result.Anova.Source(result.Anova.RowType=="term"), ...
                ["first";"second"]);
        end

        function blendingRecoversKnownCoefficients(testCase)
            % A response without error that is written in the form of Scheffe,
            % with a process factor: the seven-point simplex at three settings.
            blend=[0 0 2;0 1 1;0 2 0;1 0 1;1 1 0;2 0 0;2/3 2/3 2/3]/2;
            values=[repmat(blend,3,1),repelem([-1;0;1],7,1)];
            a=values(:,1); b=values(:,2); c=values(:,3); T=values(:,4);
            y=2*a+3*b+4*c+5*a.*b-6*b.*c+T.*(7*a-b+2*c)+1.5*T.^2;
            schema=patworks.doe.FactorSchema(["a","b","c","T"], ...
                Types=["mixture","mixture","mixture","continuous"], ...
                Bounds=[0 1;0 1;0 1;-1 1]);
            model=patworks.doe.fitResponseSurface(schema, ...
                array2table(values,VariableNames=["a","b","c","T"]),y,Model="quadratic");
            blending=model.analyze().Blending;
            testCase.verifyEqual(blending.Term, ...
                ["a";"b";"c";"a:b";"a:c";"b:c";"a:T";"b:T";"c:T";"T^2"]);
            testCase.verifyEqual(blending.Estimate,[2;3;4;5;0;-6;7;-1;2;1.5],AbsTol=1e-10);
            testCase.verifyTrue(all(isnan(blending.StandardError)));

            % Two parts: one free part, so the squares are the only second degree.
            schema=patworks.doe.FactorSchema(["a","b"],Types=["mixture","mixture"]);
            a=[0;.25;.5;.75;1];
            model=patworks.doe.fitResponseSurface(schema,table(a,1-a, ...
                VariableNames=["a","b"]),2*a+5*(1-a)+4*a.*(1-a),Model="quadratic");
            blending=model.analyze().Blending;
            testCase.verifyEqual(blending.Term,["a";"b";"a:b"]);
            testCase.verifyEqual(blending.Estimate,[2;5;4],AbsTol=1e-12);
        end

        function mixtureRowsDoNotDependOnTheDroppedPart(testCase)
            for order=[1 2 3 4;4 2 1 3;2 3 4 1].'
                [model,item]=fitFlare(order,"quadratic");
                for type=["partial","sequential"]
                    anova=model.analyze(SumOfSquares=type).Anova;
                    rows=anova(anova.RowType=="term",:);
                    testCase.verifyEqual(rows.Source,["mixture";"mixture^2"]);
                    testCase.verifyEqual(rows.DF,[3;6]);
                    testCase.verifyEqual(rows.SumSq,[item.MixtureSS;item.Mixture2SS],RelTol=1e-6);
                    testCase.verifyEqual(rows.SumSq,[69465.587;40460.464],RelTol=1e-6);
                end
            end
        end

        function labelOrderDoesNotChangeTheAnova(testCase)
            item=referenceCase("doseCatalyst1");
            first=fitDose(item,["A","B","C"]).analyze();
            second=fitDose(item,["C","A","B"]).analyze();
            testCase.verifyEqual(second.Anova(:,1:3),first.Anova(:,1:3));
            testCase.verifyEqual(second.Anova{:,4:9},first.Anova{:,4:9},RelTol=1e-9);
            % The slope in the coefficient table is that of the first label.
            testCase.verifyNotEqual(second.Coefficients.pValue(2),first.Coefficients.pValue(2));
            testCase.verifyTrue(any(contains(first.Notes,"first label")));
        end

        function missingLowerOrderTermsAreNoted(testCase)
            % Only the slope at label B: its column is z=[0 0 -1 1 0].
            schema=patworks.doe.FactorSchema(["Dose","Catalyst"],Bounds=[-1 1;NaN NaN], ...
                Types=["continuous","categorical"],Levels={[],["A","B"]});
            runs=table([-1;1;-1;1;0],["A";"A";"B";"B";"B"],VariableNames=["Dose","Catalyst"]);
            result=patworks.doe.fitResponseSurface(schema,runs,[1;2;3;5;4], ...
                Terms=[0 0;1 1]).analyze();
            rows=result.Anova(result.Anova.RowType=="term",:);
            testCase.verifyEqual(rows.Source,"Dose:Catalyst");
            testCase.verifyEqual(rows.SumSq,2,RelTol=1e-12);
            testCase.verifyTrue(any(contains(result.Notes,"which label comes first")));

            % No products, but no intercept either.
            result=patworks.doe.fitResponseSurface(schema,runs,[1;2;3;5;4], ...
                Terms=eye(2)).analyze();
            testCase.verifyTrue(any(contains(result.Notes,"the intercept counts as one")));
            testCase.verifyFalse(any(contains(result.Notes,"Products")));
        end

        function rowTypeSeparatesFactorNames(testCase)
            runs=table([-1;1;-1;1;0;0],[-1;-1;1;1;0;0],VariableNames=["Model","Total"]);
            schema=patworks.doe.FactorSchema(["Model","Total"]);
            anova=patworks.doe.fitResponseSurface(schema,runs,[1;2.5;4;6;3;3.4]).analyze().Anova;
            testCase.verifyEqual(anova.RowType,["model";"term";"term";"residual"; ...
                "lack-of-fit";"pure-error";"total"]);
            testCase.verifyEqual(anova.Source,["Model";"Model";"Total";"Residual"; ...
                "Lack of fit";"Pure error";"Total"]);
            % Contrast sums 3.5 and 6.5 over four corner runs.
            testCase.verifyEqual(anova.SumSq(1:3),[13.625;3.0625;10.5625],RelTol=1e-12);
        end

        function noInterceptUsesUncorrectedTotal(testCase)
            [model,item]=fitReference("noIntercept");
            result=model.analyze(); anova=result.Anova;
            total=anova(anova.RowType=="total",:);
            testCase.verifyEqual(total.DF,6);
            testCase.verifyEqual(total.SumSq,sum(item.Response.^2),RelTol=1e-12);
            testCase.verifyEqual(anova.SumSq(anova.RowType=="term"),[item.Terms.Partial].', ...
                RelTol=1e-8);
            testCase.verifyEqual(anova.F(anova.RowType=="model"),item.ModelF,RelTol=1e-8);
            testCase.verifyEqual(anova.F(anova.RowType=="lack-of-fit"),item.LackOfFitF,RelTol=1e-8);
            testCase.verifyTrue(all(isnan(result.Coefficients.VIF)));
            testCase.verifyFalse(result.Statistics.TotalCorrected);
        end

        function saturatedFitReportsNaNs(testCase)
            [model,item]=fitReference("saturated");
            result=model.analyze(); anova=result.Anova;
            testCase.verifyEqual(anova.SumSq(anova.RowType=="term"),[3.0625;10.5625;.0625], ...
                RelTol=1e-10);
            testCase.verifyEqual(anova.SumSq(anova.RowType=="residual"),0);
            testCase.verifyTrue(all(isnan([anova.F;anova.pValue])));
            testCase.verifyEqual(result.Coefficients.Estimate,item.Coefficients,AbsTol=1e-12);
            testCase.verifyEqual(result.Coefficients.VIF,[NaN;1;1;1],AbsTol=1e-12);
            uncertain=result.Coefficients{:,["StandardError","tStatistic","pValue","Lower","Upper"]};
            testCase.verifyTrue(all(isnan(uncertain),'all'));
            testCase.verifyEqual(result.Statistics.R2,1);
            testCase.verifyTrue(all(isnan(result.Statistics{1, ...
                ["ResidualSD","AdjustedR2","PredictedR2","PRESS","LackOfFitP"]})));
            testCase.verifyTrue(any(contains(result.Notes,"saturated")));
        end

        function exactResponsesReportNaNs(testCase)
            % A constant response, one without error, and an ordinary one.
            [x,z]=ndgrid([-1 0 1]); x=x(:); z=z(:);
            y=[repmat(.3,9,1),.3+.7*x,x+.1*sin((1:9).')];
            result=patworks.doe.fitResponseSurface(patworks.doe.FactorSchema(["A","B"]), ...
                table(x,z,VariableNames=["A","B"]),y).analyze();
            for name=["Y1","Y2"]
                anova=result.Anova(result.Anova.Response==name,:);
                testCase.verifyTrue(all(isnan([anova.F;anova.pValue])));
                coefficients=result.Coefficients(result.Coefficients.Response==name,:);
                testCase.verifyTrue(all(isnan([coefficients.StandardError;coefficients.tStatistic; ...
                    coefficients.pValue;coefficients.Lower])));
            end
            testCase.verifyEqual(result.Anova.SumSq(result.Anova.Response=="Y1"),zeros(7,1));
            anova=result.Anova(result.Anova.Response=="Y2",:);
            testCase.verifyEqual(anova.SumSq(2:4),[2.94;0;0],AbsTol=1e-12);
            testCase.verifyEqual(result.Statistics.R2(1:2),[NaN;1]);
            testCase.verifyTrue(all(isnan([result.Statistics.PRESS(1:2); ...
                result.Statistics.AdjustedR2(1:2);result.Statistics.ResidualSD(1:2)])));
            testCase.verifyTrue(isfinite(result.Statistics.PRESS(3)));
            testCase.verifyTrue(any(contains(result.Notes,"fits Y1, Y2 exactly")));
        end

        function interceptOnlyModel(testCase)
            item=referenceCase("noIntercept");
            model=patworks.doe.fitResponseSurface(patworks.doe.FactorSchema(["A","B"]), ...
                array2table(item.Runs,VariableNames=["A","B"]),item.Response,Terms=zeros(1,2));
            result=model.analyze(); anova=result.Anova;
            testCase.verifyEqual(anova.RowType, ...
                ["model";"residual";"lack-of-fit";"pure-error";"total"]);
            testCase.verifyEqual([anova.DF(1) anova.SumSq(1)],[0 0]);
            testCase.verifyTrue(all(isnan([anova.MeanSq(1) anova.F(1) anova.pValue(1)])));
            testCase.verifyEqual(anova.SumSq(2),anova.SumSq(5),RelTol=1e-12);
            testCase.verifyEqual(anova.DF,[0;5;4;1;5]);
            testCase.verifyEqual(result.Statistics.R2,0,AbsTol=1e-14);
        end

        function weakReplicationIsNoted(testCase)
            % Identical repeats: no scatter to compare with.
            schema=patworks.doe.FactorSchema(["A","B"]);
            runs=table([-1;1;-1;1;0;0],[-1;-1;1;1;0;0],VariableNames=["A","B"]);
            result=patworks.doe.fitResponseSurface(schema,runs,[1;2.5;4;6;3;3]).analyze();
            lack=result.Anova(result.Anova.RowType=="lack-of-fit",:);
            testCase.verifyEqual(lack.SumSq,.25,RelTol=1e-10);
            testCase.verifyTrue(isnan(lack.F) && isnan(lack.pValue));
            testCase.verifyTrue(any(contains(result.Notes,"identical values")));

            % Two settings and two coefficients, and one run that decides alone.
            schema=patworks.doe.FactorSchema("A");
            result=patworks.doe.fitResponseSurface(schema, ...
                table([-1;-1;-1;1],VariableNames="A"),[1;2.5;4;6]).analyze();
            lack=result.Anova(result.Anova.RowType=="lack-of-fit",:);
            testCase.verifyEqual([lack.DF lack.SumSq],[0 0]);
            testCase.verifyTrue(isnan(lack.F));
            testCase.verifyTrue(isnan(result.Statistics.PRESS));
            testCase.verifyTrue(isfinite(result.Statistics.AdjustedR2));
            testCase.verifyTrue(any(contains(result.Notes,"every different setting")));
            testCase.verifyTrue(any(contains(result.Notes,"leverage 1")));
        end

        function fixedBlocksStayInEveryModel(testCase)
            item=referenceCase("fixedBlocks");
            model=patworks.doe.fitResponseSurface(patworks.doe.FactorSchema(["X1","X2"]), ...
                array2table(item.Runs,VariableNames=["X1","X2"]),item.Response, ...
                Model="quadratic",Blocks=item.Blocks);
            result=model.analyze(); anova=result.Anova;
            testCase.verifyEqual(anova.RowType,["blocks";"model";repmat("term",5,1); ...
                "residual";"lack-of-fit";"pure-error";"total"]);
            testCase.verifyEqual(anova.DF,[1;5;1;1;1;1;1;6;item.LackOfFitDF;item.PureErrorDF;12]);
            testCase.verifyEqual(anova.SumSq([1:8,10,11]),[item.BlockSS;item.ModelSS; ...
                [item.Terms.Partial].';item.SSE;item.PureErrorSS;item.SST],RelTol=1e-8);
            testCase.verifyTrue(isnan(anova.F(1)) && isnan(anova.pValue(1)));
            testCase.verifyEqual(anova.F(2:7),anova.MeanSq(2:7)/(item.SSE/6),RelTol=1e-8);
            testCase.verifyEqual(anova.F(9),(item.SSE-item.PureErrorSS)/item.LackOfFitDF/ ...
                (item.PureErrorSS/item.PureErrorDF),RelTol=1e-7);
            testCase.verifyEqual(result.Coefficients.StandardError,item.StandardError,RelTol=1e-8);
            testCase.verifyEqual(result.Coefficients.Estimate,item.Coefficients,RelTol=1e-8);
            statistics=result.Statistics;
            testCase.verifyEqual([statistics.R2 statistics.PRESS statistics.PredictedR2], ...
                [item.R2 item.PRESS item.PredictedR2],RelTol=1e-8);
            testCase.verifyEqual(statistics.AdjustedR2,1-(1-item.R2)*11/6,RelTol=1e-8);
            sequential=model.analyze(SumOfSquares="sequential").Anova;
            testCase.verifyEqual(sum(sequential.SumSq(3:7)),item.ModelSS,RelTol=1e-10);
            testCase.verifyTrue(startsWith(result.Notes(1),"Fixed block effects"));
        end

        function repeatsInOtherBlocksGivePureError(testCase)
            % A 2^2 factorial, once in each of two blocks: what is left after
            % four settings and the block difference is pure error.
            schema=patworks.doe.FactorSchema(["A","B"]);
            runs=table(repmat([-1;1;-1;1],2,1),repmat([-1;-1;1;1],2,1), ...
                VariableNames=["A","B"]);
            result=patworks.doe.fitResponseSurface(schema,runs,[1;2;3;5;2;3;4;7], ...
                Model="linear",Blocks=[1;1;1;1;2;2;2;2]).analyze();
            anova=result.Anova;
            testCase.verifyEqual(anova.DF,[1;2;1;1;4;1;3;7]);
            % Contrast sums 5 (blocks), 7, 11 and 3 (A:B) over eight runs.
            testCase.verifyEqual(anova.SumSq, ...
                [3.125;21.25;6.125;15.125;1.5;1.125;.375;25.875], ...
                AbsTol=1e-12);
            lack=anova(anova.RowType=="lack-of-fit",:);
            % F on 1 and 3 degrees of freedom is the square of a t statistic of
            % 3, with the tail 1-2/pi*(atan(sqrt(3))+sqrt(3)/4).
            testCase.verifyEqual([lack.F lack.DenominatorDF],[9 3],RelTol=1e-10);
            testCase.verifyEqual(lack.pValue,1-2/pi*(atan(sqrt(3))+sqrt(3)/4),RelTol=1e-10);
            testCase.verifyNumElements(result.Notes,1);

            % Three settings, two terms: the blocks take up the third.
            result=patworks.doe.fitResponseSurface(patworks.doe.FactorSchema("A"), ...
                table([-1;-1;1;1;0;0],VariableNames="A"),[1;2;4;6;3;5], ...
                Blocks=[1;1;1;1;2;2]).analyze();
            anova=result.Anova;
            testCase.verifyEqual(anova.DF(ismember(anova.RowType, ...
                ["lack-of-fit","pure-error"])),[0;3]);
            testCase.verifyTrue(any(contains(result.Notes,"block effects together describe")));
            testCase.verifyFalse(any(contains(result.Notes,"a term for every")));
        end

        function oneRunBlockHasNoPress(testCase)
            % The run of block 2 says nothing about the factors.
            schema=patworks.doe.FactorSchema(["A","B"]);
            runs=table([-1;1;-1;1;0;0;0],[-1;-1;1;1;0;0;0],VariableNames=["A","B"]);
            y=[1;2.5;4;6;3;3.4;3.1];
            blocked=patworks.doe.fitResponseSurface(schema,runs,y, ...
                Blocks=[1;1;1;1;1;1;2]).analyze();
            alone=patworks.doe.fitResponseSurface(schema,runs(1:6,:),y(1:6)).analyze();
            testCase.verifyEqual(blocked.Anova{2:7,4:9},alone.Anova{1:6,4:9},RelTol=1e-9);
            testCase.verifyTrue(isnan(blocked.Statistics.PRESS));
            testCase.verifyTrue(isnan(blocked.Statistics.PredictedR2));
            testCase.verifyEqual(blocked.Statistics.R2,alone.Statistics.R2,RelTol=1e-10);
        end

        function mixedModelUsesContrasts(testCase)
            % SAS/STAT 9.3 User's Guide, the MIXED procedure, example 58.1:
            % whole plots A in four blocks, B inside the whole plots.
            item=mixedCase("stroup");
            a=repmat("a3",24,1); a(item.X(:,2)==1)="a1"; a(item.X(:,3)==1)="a2";
            b=repmat("b2",24,1); b(item.X(:,4)==1)="b1";
            for reversed=[false true]
                levels={["a1","a2","a3"],["b1","b2"]};
                if reversed, levels={["a3","a1","a2"],["b2","b1"]}; end
                schema=patworks.doe.FactorSchema(["A","B"], ...
                    Types=["categorical","categorical"],Levels=levels);
                model=patworks.doe.fitResponseSurface(schema, ...
                    table(a,b,VariableNames=["A","B"]),item.Y,Model="interactions", ...
                    Blocks=item.Groups(:,1),BlockEffects="random",WholePlots=item.Groups(:,2));
                result=model.analyze(); anova=result.Anova;
                testCase.verifyEqual(anova.RowType,repmat("term",3,1));
                testCase.verifyEqual(anova.Source,["A";"B";"A:B"]);
                testCase.verifyEqual(anova.DF,[2;1;2]);
                testCase.verifyEqual(anova.F,[4.07;19.39;4.02],AbsTol=.005);
                testCase.verifyEqual(anova.F,[item.Tests.F].',RelTol=1e-6);
                testCase.verifyEqual(anova.DenominatorDF,[6;9;9],RelTol=1e-6);
                testCase.verifyTrue(all(isnan([anova.SumSq;anova.MeanSq])));
                statistics=result.Statistics;
                testCase.verifyEqual(statistics.ResidualSD,sqrt(9.3611),RelTol=1e-5);
                testCase.verifyTrue(all(isnan(statistics{1,["DFE","R2","AdjustedR2", ...
                    "PredictedR2","PRESS","LackOfFitP"]})));
                testCase.verifyEqual(result.Coefficients.StandardError, ...
                    model.CoefficientStandardError);
                testCase.verifyEqual(result.Coefficients.DFE,model.CoefficientDFE);
                testCase.verifyTrue(all(isnan(result.Coefficients.VIF)));
                testCase.verifyTrue(contains(result.Notes(1),"blocks and whole plots"));
                testCase.verifyFalse(any(contains(result.Notes,"Fewer than 3")));
                testCase.verifyError(@() model.analyze(SumOfSquares="sequential"), ...
                    'patworks:doe:MixedModelNotSupported');
            end
        end

        function singleColumnTermsEqualTheirCoefficients(testCase)
            % Whole plots in fixed blocks: F is the squared t statistic.
            item=mixedCase("unbalanced, fixed blocks");
            model=patworks.doe.fitResponseSurface(patworks.doe.FactorSchema(["A","B"]), ...
                array2table(item.Runs,VariableNames=["A","B"]),item.Y,Model="quadratic", ...
                Blocks=item.FixedBlocks,WholePlots=item.Groups);
            result=model.analyze();
            testCase.verifyEqual(result.Coefficients.Estimate,item.Coefficients,RelTol=1e-7);
            testCase.verifyEqual(result.Coefficients.tStatistic, ...
                item.Coefficients./item.StandardError,RelTol=1e-6);
            half=(result.Coefficients.Upper-result.Coefficients.Lower)/2;
            testCase.verifyEqual(patworks.doe.internal.fUpperTail( ...
                (half./item.StandardError).^2,1,item.DF),repmat(.05,6,1),RelTol=1e-5);
            testCase.verifyEqual(result.Anova.F, ...
                (item.Coefficients(2:6)./item.StandardError(2:6)).^2,RelTol=1e-6);
            testCase.verifyEqual(result.Anova.DenominatorDF,item.DF(2:6),RelTol=1e-6);
            testCase.verifyEqual(result.Anova.pValue,result.Coefficients.pValue(2:6),RelTol=1e-6);
            testCase.verifyTrue(contains(result.Notes(1),"Block effects are fixed"));
        end

        function fewWholePlotsAreNoted(testCase)
            item=mixedCase("two plot degrees of freedom");
            schema=patworks.doe.FactorSchema(["Method","Time"], ...
                Types=["categorical","continuous"],Bounds=[NaN NaN;-1 1], ...
                Levels={["a","b","c"],[]});
            method=["a";"b";"c";"a";"b"];
            model=patworks.doe.fitResponseSurface(schema,table(method(item.Groups), ...
                item.X(:,4),VariableNames=["Method","Time"]),item.Y,WholePlots=item.Groups);
            result=model.analyze();
            testCase.verifyEqual(result.Anova.F(1),1.6351342801,RelTol=1e-7);
            testCase.verifyEqual(result.Anova.DenominatorDF,[2;14],RelTol=1e-6);
            note=result.Notes(contains(result.Notes,"Fewer than 3"));
            testCase.verifyNumElements(note,1);
            testCase.verifySubstring(char(note),'for Method:');
        end

        function zeroVarianceIsNoted(testCase)
            item=mixedCase("zero whole-plot variance");
            model=testCase.verifyWarning(@() patworks.doe.fitResponseSurface( ...
                patworks.doe.FactorSchema(["A","B"]),array2table(item.Runs, ...
                VariableNames=["A","B"]),item.Y,Model="quadratic", ...
                WholePlots=item.Groups),'patworks:doe:ZeroVarianceComponent');
            result=model.analyze();
            testCase.verifyTrue(any(contains(result.Notes,"estimated as zero")));
            testCase.verifyEqual(result.Anova.DenominatorDF,item.DF(2:6),RelTol=1e-6);
        end

        function exactMixedResponseReportsNaNs(testCase)
            item=mixedCase("unbalanced");
            runs=array2table(item.Runs,VariableNames=["A","B"]);
            model=patworks.doe.fitResponseSurface(patworks.doe.FactorSchema(["A","B"]), ...
                runs,3+2*runs.A,WholePlots=item.Groups);
            result=model.analyze();
            testCase.verifyEqual(result.Coefficients.Estimate,[3;2;0],AbsTol=1e-10);
            testCase.verifyTrue(all(isnan([result.Coefficients.StandardError; ...
                result.Coefficients.pValue;result.Anova.F;result.Anova.pValue])));
            testCase.verifyTrue(isnan(result.Statistics.ResidualSD));
            testCase.verifyTrue(any(contains(result.Notes,"fits Y1 exactly")));
        end

        function twoResponsesAreStacked(testCase)
            items={referenceCase("doseCatalyst1"),referenceCase("doseCatalyst2")};
            both=items{1}; both.Response=[items{1}.Response,items{2}.Response];
            names=["Yield","Purity"];
            stacked=fitDose(both,["A","B","C"]).analyze(ResponseNames=names);
            for k=1:2
                alone=fitDose(items{k},["A","B","C"]).analyze(ResponseNames=names(k));
                for part=["Coefficients","Anova","Statistics"]
                    rows=stacked.(part)(stacked.(part).Response==names(k),:);
                    numeric=varfun(@isnumeric,rows,OutputFormat="uniform");
                    testCase.verifyEqual(rows(:,~numeric),alone.(part)(:,~numeric));
                    testCase.verifyEqual(rows{:,numeric},alone.(part){:,numeric},RelTol=1e-10);
                end
            end
        end

        function pureQuadraticModelIsAccepted(testCase)
            [x,z]=ndgrid([-1 0 1]);
            runs=table(x(:),z(:),VariableNames=["A","B"]);
            model=patworks.doe.fitResponseSurface(patworks.doe.FactorSchema(["A","B"]), ...
                runs,1+x(:)-2*z(:).^2+.1*cos((1:9).'),Model="purequadratic");
            testCase.verifyEqual(model.TermNames,["Intercept","A","B","A^2","B^2"]);
            testCase.verifyEqual(model.Runs,runs);
            anova=model.analyze().Anova;
            testCase.verifyEqual(anova.Source(anova.RowType=="term"),["A";"B";"A^2";"B^2"]);
        end

        function oldModelAsksForRefit(testCase)
            testCase.verifyError(@() patworks.doe.internal.requireRuns([],8), ...
                'patworks:doe:AnalysisData');
            testCase.verifyError(@() patworks.doe.internal.requireRuns(table((1:7).'),8), ...
                'patworks:doe:AnalysisData');
            testCase.verifyWarningFree(@() patworks.doe.internal.requireRuns(table((1:8).'),8));
        end

        function optionsAreChecked(testCase)
            model=cube();
            testCase.verifyError(@() model.analyze(ResponseNames=["a","b"]), ...
                'patworks:doe:ResponseSize');
            testCase.verifyError(@() model.analyze(Confidence=1), ...
                'MATLAB:validators:mustBeLessThan');
            testCase.verifyError(@() model.analyze(SumOfSquares="type3"), ...
                'MATLAB:validators:mustBeMember');
        end
    end
end

function model=boxBehnken()
    model=fitReference("boxBehnken1960");
end

function [model,item]=fitReference(name)
    item=referenceCase(name);
    if startsWith(name,"dose")
        model=fitDose(item,["A","B","C"]);
        return
    end
    names="X"+(1:size(item.Runs,2)); settings={'Model',"quadratic"};
    if name=="noIntercept", names=["A","B"]; settings={'Terms',eye(2)}; end
    if name=="saturated", names=["A","B"]; settings={'Model',"interactions"}; end
    model=patworks.doe.fitResponseSurface(patworks.doe.FactorSchema(names), ...
        array2table(item.Runs,VariableNames=names),item.Response,settings{:});
end

function model=fitDose(item,levels)
    % Unbalanced dose by three catalysts, with repeated runs.
    schema=patworks.doe.FactorSchema(["Dose","Catalyst"],Bounds=[1 3;NaN NaN], ...
        Types=["continuous","categorical"],Levels={[],levels});
    labels=["A";"B";"C"];
    runs=table(item.Dose,labels(item.Catalyst),VariableNames=["Dose","Catalyst"]);
    model=patworks.doe.fitResponseSurface(schema,runs,item.Response,Model="interactions");
end

function [model,item]=fitFlare(order,form)
    item=referenceCase("flare1966");
    names=["Magnesium","Nitrate","Strontium","Binder"];
    bounds=[.4 .6;.1 .5;.1 .5;.03 .08];
    schema=patworks.doe.FactorSchema(names(order),Types=repmat("mixture",1,4), ...
        Bounds=bounds(order,:));
    runs=array2table(item.Runs(:,order),VariableNames=names(order));
    model=patworks.doe.fitResponseSurface(schema,runs,item.Response,Model=form);
end

function model=cube()
    % A 2^3 factorial, one run per setting, all two-factor interactions.
    [c,b,a]=ndgrid([-1 1]);
    runs=table(a(:),b(:),c(:),VariableNames=["A","B","C"]);
    model=patworks.doe.fitResponseSurface(patworks.doe.FactorSchema(["A","B","C"]), ...
        runs,[60;72;54;68;52;83;45;80],Model="interactions");
end

function names=sortedNames(names)
    % "b:a" and "a:b" are the same product.
    names=arrayfun(@(name) strjoin(reshape(sort(split(name,":")),1,[]),":"),names);
end

function item=referenceCase(name)
    % The cases have different fields, so jsondecode returns a cell array.
    folder=fullfile(fileparts(mfilename('fullpath')),'fixtures');
    reference=jsondecode(fileread(fullfile(folder,'doe_analysis_reference.json')));
    item=reference.Cases{cellfun(@(c) strcmp(c.Name,name),reference.Cases)};
end

function item=mixedCase(name)
    items=doetest.mixedReference();
    item=items([items.Name]==name);
end
