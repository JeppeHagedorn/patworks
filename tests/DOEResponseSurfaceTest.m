classdef DOEResponseSurfaceTest < matlab.unittest.TestCase
    %DOEResponseSurfaceTest - Check estimability and native OLS uncertainty
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
        end
    end
    methods (Test)
        function interactionsMatchIndependentKnownColumns(testCase)
            schema=doetest.processSchema();
            runs=table([20;20;80;80],[4;8;4;8], ...
                VariableNames={'Temperature','pH'});
            [actual,info]=patworks.doe.modelMatrix(schema,runs,Model="interactions");
            expected=[ones(4,1),[-1;-1;1;1],[-1;1;-1;1],[1;-1;-1;1]];
            testCase.verifyEqual(actual,expected,AbsTol=1e-14);
            testCase.verifyEqual(info.TermNames,["Intercept","Temperature","pH","Temperature:pH"]);
        end
        function compositionUsesIndependentCoordinatesWithoutInterceptAlias(testCase)
            schema=doetest.mixtureSchema();
            runs=table([1;0;0],[0;1;0],[0;0;1], ...
                VariableNames={'Water','Ethanol','Acetone'});
            [matrix,info]=patworks.doe.modelMatrix(schema,runs,Model="linear");
            testCase.verifyEqual(rank(matrix),3);
            testCase.verifyEqual(size(matrix,2),3);
            testCase.verifyEqual(info.DroppedMixtureFactors,"Acetone");
        end
        function categoryModelUsesTreatmentIndicators(testCase)
            schema=patworks.doe.FactorSchema("Catalyst", ...
                Types="categorical",Levels={["A","B","C"]});
            [matrix,info]=patworks.doe.modelMatrix(schema, ...
                table(["A";"B";"C"],VariableNames={'Catalyst'}));
            testCase.verifyEqual(matrix,[1 0 0;1 1 0;1 0 1],AbsTol=1e-14);
            testCase.verifyEqual(info.BasisNames,["Catalyst=B","Catalyst=C"]);
        end
        function exactInteractionModelRecoversIndependentCoefficients(testCase)
            plan=patworks.doe.design(doetest.processSchema(), ...
                Family="full-factorial",Replicates=2,Randomize=false);
            z=plan.CodedRuns{:,:};
            y=2+3*z(:,1)-4*z(:,2)+5*z(:,1).*z(:,2);
            model=patworks.doe.fitResponseSurface(plan.Schema, ...
                plan.PhysicalRuns,y,Model="interactions");
            [prediction,lower,upper,info]=model.predict(plan.PhysicalRuns);
            testCase.verifyEqual(model.Coefficients,[2;3;-4;5],AbsTol=1e-12);
            testCase.verifyEqual(prediction,y,AbsTol=1e-12);
            testCase.verifyEqual(model.DFE,4);
            testCase.verifyEqual(model.Residuals,zeros(8,1),AbsTol=1e-12);
            testCase.verifyLessThanOrEqual(lower,prediction+1e-12);
            testCase.verifyGreaterThanOrEqual(upper,prediction-1e-12);
            testCase.verifyTrue(info.UncertaintyDefined);
        end
        function meanAndPredictionIntervalsUseStudentTAndResidualDof(testCase)
            schema=patworks.doe.FactorSchema("Dose",Bounds=[-1 1]);
            runs=table([-1;-1;0;0;1;1],VariableNames={'Dose'});
            y=[-2;0;0;2;2;4];
            model=patworks.doe.fitResponseSurface(schema,runs,y);
            center=table(0,VariableNames={'Dose'});
            [p,lo,hi]=model.predict(center,Confidence=.95,Interval="mean");
            [~,predLo,predHi]=model.predict(center,Confidence=.95,Interval="prediction");
            expectedHalfWidth=2.7764451051977987*sqrt(1.5/6);
            testCase.verifyEqual(p,1,AbsTol=1e-12);
            testCase.verifyEqual([lo hi],[1-expectedHalfWidth 1+expectedHalfWidth],AbsTol=1e-10);
            testCase.verifyLessThan(predLo,lo);
            testCase.verifyGreaterThan(predHi,hi);
        end
        function rankAndPredictionVarianceAreExplicit(testCase)
            plan=patworks.doe.design(doetest.processSchema(), ...
                Family="full-factorial",Model="linear",Randomize=false);
            info=patworks.doe.diagnostics(plan, ...
                PredictionRuns=table(50,6,VariableNames={'Temperature','pH'}));
            testCase.verifyEqual(info.Rank,3);
            testCase.verifyEqual(info.NumTerms,3);
            testCase.verifyEqual(info.PredictionVariance,.25,AbsTol=1e-12);
            testCase.verifyEmpty(info.AliasDirections);
        end
        function aliasedModelIsReportedAndCannotBeFitSilently(testCase)
            schema=doetest.processSchema();
            runs=table([20;50;80],[4;6;8],VariableNames={'Temperature','pH'});
            testCase.verifyError(@() patworks.doe.fitResponseSurface( ...
                schema,runs,[1;2;3]),'patworks:doe:RankDeficient');
        end
        function saturatedFitHasNoFabricatedUncertainty(testCase)
            schema=patworks.doe.FactorSchema("Dose",Bounds=[0 1]);
            model=patworks.doe.fitResponseSurface(schema, ...
                table([0;1],VariableNames={'Dose'}),[2;4]);
            [p,lo,hi,info]=model.predict(table(.5,VariableNames={'Dose'}));
            testCase.verifyEqual(p,3,AbsTol=1e-12);
            testCase.verifyTrue(isnan(lo) && isnan(hi));
            testCase.verifyFalse(info.UncertaintyDefined);
        end
    end
end
