classdef DOEClassicReferenceTest < matlab.unittest.TestCase
    %DOEClassicReferenceTest - Check the decoded classical-design fixture
    %   The fractional factorial, central composite and Box-Behnken tests and
    %   the toolbox parity test read their expected values through
    %   doetest.classicReference; this class pins its contents and shapes.
    properties (Access=private)
        Reference
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
            testCase.Reference=doetest.classicReference();
        end
    end
    methods (Test)
        function referenceHasTheExpectedEntries(testCase)
            fractions=testCase.Reference.FractionalFactorial;
            testCase.verifyEqual([fractions.Generators],["a b ab","a b c","a b c abc", ...
                "a b c ab ac","a b c d abcd","a b c d abc bcd","a b c d bcd acd", ...
                "a b c ab ac bc abc","a b c d bcd acd abc abd","a b c -abc", ...
                "a b -ab c abc","b a ab","ab ac bc","a b ab ab","c a b abc","ab b a", ...
                "a b c d e f abcdef"]);
            for k=1:numel(fractions)
                text=char(fractions(k).Generators); p=numel(split(fractions(k).Generators));
                numBase=numel(unique(text(isletter(text))));
                testCase.verifySize(fractions(k).Values,[2^numBase p],fractions(k).Generators);
                testCase.verifyEqual(abs(fractions(k).Values),ones(2^numBase,p),fractions(k).Generators);
                testCase.verifySize(fractions(k).Terms,[p+p*(p-1)/2 1],fractions(k).Generators);
                testCase.verifySize(fractions(k).Generator,[p+p*(p-1)/2 1],fractions(k).Generators);
                testCase.verifySize(fractions(k).Chains,[p+p*(p-1)/2 1],fractions(k).Generators);
            end
            composites=testCase.Reference.CentralComposite;
            testCase.verifyEqual([composites.NumFactors],2:6);
            for k=1:numel(composites)
                p=composites(k).NumFactors;
                testCase.verifySize(composites(k).Values,[2^p+2*p p]);
            end
            % Box and Behnken (1960), Table 4; 2k(k-1) for 8 and 13 factors.
            boxes=testCase.Reference.BoxBehnken;
            testCase.verifyEqual([boxes.NumFactors],[3 4 5 6 7 8 9 10 11 12 13 16]);
            testCase.verifyEqual([boxes.NumRuns],[12 24 40 48 56 112 120 160 176 192 312 384]);
            for k=1:numel(boxes)
                testCase.verifySize(boxes(k).Values,[boxes(k).NumRuns boxes(k).NumFactors]);
            end
            testCase.verifySize(testCase.Reference.BoxBehnkenExample.Values,[27 4]);
            testCase.verifySize(testCase.Reference.BoxBehnkenExample.Y,[27 1]);
            testCase.verifySize(testCase.Reference.BoxBehnkenExample.Coefficients,[15 1]);
        end
        function referenceShapesAreFixed(testCase)
            fractions=testCase.Reference.FractionalFactorial;
            whole=fractions([fractions.Generators]=="a b c");
            testCase.verifyEqual(whole.DefiningRelation,strings(0,1));
            testCase.verifyEqual(whole.Resolution,Inf);
            half=fractions([fractions.Generators]=="a b ab");
            testCase.verifyEqual(half.Terms,["X1";"X2";"X3";"X1:X2";"X1:X3";"X2:X3"]);
            testCase.verifyEqual(half.Generator,["a";"b";"ab";"ab";"b";"a"]);
            testCase.verifyEqual(half.Chains(4),"X3 + X1:X2");
            testCase.verifyEqual(half.DefiningRelation,"X1:X2:X3");
            testCase.verifyEqual(half.Resolution,3);
            boxes=testCase.Reference.BoxBehnken; sizes=[boxes.NumFactors];
            testCase.verifyEqual(boxes(sizes==3).Blocks,[1 2;1 3;2 3]);
            testCase.verifySize(boxes(sizes==3).VarianceInteraction,[1 1]);
            testCase.verifySize(boxes(sizes==6).VarianceInteraction,[2 1]);
            testCase.verifySize(boxes(sizes==6).CovarianceQuadratic,[2 1]);
            testCase.verifyTrue(boxes(sizes==16).Tabulated);
            testCase.verifyFalse(boxes(sizes==8).Tabulated);
            testCase.verifyEmpty(boxes(sizes==8).VarianceLinear);
            testCase.verifyEmpty(boxes(sizes==8).Balanced);
        end
        function smallestDesignsHaveTheirClosedForms(testCase)
            fractions=testCase.Reference.FractionalFactorial;
            half=fractions([fractions.Generators]=="a b ab");
            testCase.verifyEqual(half.Values,[-1 -1 1;-1 1 -1;1 -1 -1;1 1 1]);
            composites=testCase.Reference.CentralComposite;
            testCase.verifyEqual(composites([composites.NumFactors]==2).Values, ...
                [-1 -1;-1 1;1 -1;1 1;-1 0;1 0;0 -1;0 1]);
            boxes=testCase.Reference.BoxBehnken;
            testCase.verifyEqual(boxes([boxes.NumFactors]==3).Values, ...
                [-1 -1 0;-1 1 0;1 -1 0;1 1 0;-1 0 -1;-1 0 1;1 0 -1;1 0 1; ...
                0 -1 -1;0 -1 1;0 1 -1;0 1 1]);
        end
        function twoLevelRowsEqualTheCubeOfEveryComposite(testCase)
            testCase.verifySize(patworks.doe.internal.twoLevelFactorial(0),[1 0]);
            testCase.verifyEqual(patworks.doe.internal.twoLevelFactorial(1),[-1;1]);
            composites=testCase.Reference.CentralComposite;
            for k=1:numel(composites)
                p=composites(k).NumFactors;
                testCase.verifyEqual(patworks.doe.internal.twoLevelFactorial(p), ...
                    composites(k).Values(1:2^p,:));
            end
        end
    end
end
