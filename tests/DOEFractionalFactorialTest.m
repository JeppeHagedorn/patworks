classdef DOEFractionalFactorialTest < matlab.unittest.TestCase
    %DOEFractionalFactorialTest - Check fractions and their alias structure
    properties (TestParameter)
        fraction = struct( ...
            'halfOfThree', "a b ab", ...
            'fullThree', "a b c", ...
            'halfOfFour', "a b c abc", ...
            'quarterOfFive', "a b c ab ac", ...
            'halfOfFive', "a b c d abcd", ...
            'quarterOfSix', "a b c d abc bcd", ...
            'quarterOfSixOther', "a b c d bcd acd", ...
            'saturatedSeven', "a b c ab ac bc abc", ...
            'sixteenthOfEight', "a b c d bcd acd abc abd", ...
            'negativeHalfOfFour', "a b c -abc", ...
            'mixedSigns', "a b -ab c abc", ...
            'lettersOutOfOrder', "b a ab", ...
            'dependentWords', "ab ac bc", ...
            'repeatedWords', "a b ab ab", ...
            'rotatedLetters', "c a b abc", ...
            'interactionFirst', "ab b a", ...
            'halfOfSeven', "a b c d e f abcdef")
        invalid = struct( ...
            'empty', "", ...
            'blank', "   ", ...
            'skippedLetter', "a c ac", ...
            'noFirstLetter', "b c bc", ...
            'upperCaseOnly', "A B AB", ...
            'digit', "a b a2", ...
            'repeatedLetter', "a b aab", ...
            'signInsideWord', "a b a-b", ...
            'bareSign', "a b ab -")
    end
    properties
        Reference
    end
    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(mfilename('fullpath'))));
            decoded = doetest.classicReference();
            testCase.Reference = decoded.FractionalFactorial;
        end
    end
    methods (Test)
        function baseFactorialCountsWithTheFirstFactorSlowest(testCase)
            testCase.verifyEqual(patworks.doe.internal.twoLevelFactorial(3), ...
                [-1 -1 -1; -1 -1 1; -1 1 -1; -1 1 1; 1 -1 -1; 1 -1 1; 1 1 -1; 1 1 1]);
            testCase.verifySize(patworks.doe.internal.twoLevelFactorial(0), [1 0]);
        end
        function eightRunHalfFractionHasTheClosedFormRows(testCase)
            testCase.verifyEqual(runsOf("a b c abc"), ...
                [-1 -1 -1 -1; -1 -1 1 1; -1 1 -1 1; -1 1 1 -1; ...
                1 -1 -1 1; 1 -1 1 -1; 1 1 -1 -1; 1 1 1 1]);
        end
        function designEqualsTheReference(testCase, fraction)
            expected = testCase.expectedFor(fraction);
            testCase.verifyEqual(runsOf(fraction), expected.Values);
        end
        function aliasStructureEqualsTheReference(testCase, fraction)
            expected = testCase.expectedFor(fraction);
            info = aliasesOf(fraction);
            testCase.verifyEqual(string(info.Confounding.Properties.VariableNames), ...
                ["Term", "Generator", "Confounding"]);
            testCase.verifyEqual(info.Confounding.Term, expected.Terms);
            testCase.verifyEqual(info.Confounding.Generator, expected.Generator);
            testCase.verifyEqual(info.Confounding.Confounding, expected.Chains);
            testCase.verifyEqual(info.DefiningRelation, expected.DefiningRelation);
            testCase.verifyEqual(info.Resolution, expected.Resolution);
            testCase.verifyTrue(info.DefiningRelationComplete);
            testCase.verifyFalse(info.ResolutionIsLowerBound);
        end
        function generatorColumnHoldsTheReducedSignedWords(testCase)
            info = aliasesOf("a b -ab c abc");
            testCase.verifyEqual(info.Confounding.Generator, ...
                ["a"; "b"; "-ab"; "c"; "abc"; "ab"; "-b"; "ac"; "bc"; ...
                "-a"; "bc"; "ac"; "-abc"; "-c"; "ab"]);
            info = aliasesOf("a b ab ab");
            testCase.verifyEqual(info.Confounding.Generator, ...
                ["a"; "b"; "ab"; "ab"; "ab"; "b"; "b"; "a"; "a"; "1"]);
        end
        function aliasChainsEqualColumnComparison(testCase)
            for text = ["a b c d e abc bcd cde", "a b c -ab ac -bc abc"]
                runs = runsOf(text);
                [numRuns, numFactors] = size(runs);
                pairs = nchoosek(1:numFactors, 2);
                columns = [runs, runs(:, pairs(:, 1)).*runs(:, pairs(:, 2))];
                products = columns.'*columns/numRuns;     % +1 equal, -1 opposite, 0 orthogonal
                confounding = aliasesOf(text).Confounding;
                chains = confounding.Confounding;
                testCase.assertSize(chains, [size(columns, 2) 1]);
                testCase.verifyEqual(chains == chains.', abs(products) == 1, text);
                for t = 1:numel(chains)
                    lead = find(abs(products(:, t)) == 1, 1);
                    if lead == t
                        testCase.verifyTrue(startsWith(chains(t) + " ", ...
                            confounding.Term(t) + " "), chains(t));
                    else
                        mark = " + ";
                        if products(lead, t) < 0
                            mark = " - ";
                        end
                        testCase.verifyTrue(contains(chains(t) + " ", ...
                            mark + confounding.Term(t) + " "), chains(t));
                    end
                end
            end
        end
        function publishedFractionsHaveTheirDefiningRelations(testCase)
            % Box and Hunter (1961): the standard 2^(5-2) III, 2^(6-2) IV,
            % 2^(5-1) V, 2^(7-4) III and 2^(8-4) IV fractions.
            info = aliasesOf("a b c ab ac");
            testCase.verifyEqual(info.DefiningRelation, ...
                ["X1:X2:X4"; "X1:X3:X5"; "X2:X3:X4:X5"]);
            testCase.verifyEqual(info.Resolution, 3);
            info = aliasesOf("a b c d abc bcd");
            testCase.verifyEqual(info.DefiningRelation, ...
                ["X1:X2:X3:X5"; "X1:X4:X5:X6"; "X2:X3:X4:X6"]);
            testCase.verifyEqual(info.Resolution, 4);
            info = aliasesOf("a b c d abcd");
            testCase.verifyEqual(info.DefiningRelation, "X1:X2:X3:X4:X5");
            testCase.verifyEqual(info.Resolution, 5);
            info = aliasesOf("a b c ab ac bc abc");
            testCase.verifyEqual(info.WordLengthPattern, [0 0 7 7 0 0 1]);
            info = aliasesOf("a b c d bcd acd abc abd");
            testCase.verifyEqual(info.WordLengthPattern, [0 0 0 14 0 0 0 1]);
        end
        function aMinusSignGivesTheOtherHalf(testCase)
            both = [runsOf("a b c abc"); runsOf("a b c -abc")];
            testCase.verifyEqual(sortrows(both), 2*(dec2bin(0:15, 4) - '0') - 1);
            info = aliasesOf("a b c -abc");
            testCase.verifyEqual(info.DefiningRelation, "-X1:X2:X3:X4");
            interaction = info.Confounding.Term == "X1:X2";
            testCase.verifyEqual(info.Confounding.Confounding(interaction), "X1:X2 - X3:X4");
            testCase.verifyEqual(runsOf("+a b +ab"), runsOf("a b ab"));
        end
        function wordsFollowTheirLettersNotTheirPosition(testCase)
            testCase.verifyEqual(runsOf("b a ab"), [-1 -1 1; 1 -1 -1; -1 1 -1; 1 1 1]);
        end
        function dependentAndRepeatedWordsAreReported(testCase)
            runs = runsOf("ab ac bc");
            testCase.verifySize(runs, [8 3]);
            testCase.verifySize(unique(runs, 'rows'), [4 3]);
            info = aliasesOf("ab ac bc");
            testCase.verifyEqual([info.Rank info.Replication info.Resolution], [2 2 3]);
            info = aliasesOf("a b ab ab");
            testCase.verifyEqual([info.Rank info.Replication info.Resolution], [2 1 2]);
            constant = info.Confounding.Term == "X3:X4";
            testCase.verifyEqual(info.Confounding.Confounding(constant), "Intercept + X3:X4");
        end
        function fullFactorialsHaveNoDefiningRelation(testCase)
            info = aliasesOf("a b c");
            testCase.verifyEqual(info.DefiningRelation, strings(0, 1));
            testCase.verifyEqual(info.Resolution, Inf);
            testCase.verifyEqual(info.WordLengthPattern, [0 0 0]);
            testCase.verifyEqual([info.Rank info.Replication], [3 1]);
            testCase.verifyEqual(runsOf("-a"), [1; -1]);      % one factor has no interaction
            info = aliasesOf("-a");
            testCase.verifyEqual(info.Confounding{:, :}, ["X1" "-a" "X1"]);
            testCase.verifyEqual(info.DefiningRelation, strings(0, 1));
            testCase.verifyEqual(info.Resolution, Inf);
        end
        function factorNamesAppearInTermsChainsAndWords(testCase)
            generators = patworks.doe.internal.parseGenerators("a b ab");
            info = patworks.doe.internal.aliasStructure(generators, ["Temperature" "pH" "Flow"]);
            testCase.verifyEqual(info.Confounding.Term, ["Temperature"; "pH"; "Flow"; ...
                "Temperature:pH"; "Temperature:Flow"; "pH:Flow"]);
            testCase.verifyEqual(info.Confounding.Confounding(3), "Flow + Temperature:pH");
            testCase.verifyEqual(info.DefiningRelation, "Temperature:pH:Flow");
        end
        function aSingleFactorMayHaveTheNameOfATableOption(testCase)
            generators = patworks.doe.internal.parseGenerators("a");
            for name = ["Size" "RowNames" "VariableNames" "VariableTypes" "DimensionNames"]
                info = patworks.doe.internal.aliasStructure(generators, name);
                testCase.verifySize(info.Confounding, [1 3], name);
                testCase.verifyEqual(info.Confounding{:, :}, [name "a" name], name);
            end
        end
        function largeRelationsKeepTheirGenerators(testCase)
            % All 31 words on five letters: 31 - 5 = 26 independent words.
            info = aliasesOf(join(wordsOnLetters(5, 1:5), " "));
            testCase.verifyFalse(info.DefiningRelationComplete);
            testCase.verifySize(info.DefiningRelation, [26 1]);
            testCase.verifyEqual(info.Resolution, 3);
            testCase.verifyFalse(info.ResolutionIsLowerBound);
            testCase.verifyEmpty(info.WordLengthPattern);
        end
        function unenumeratedRelationsUseEveryCollisionRule(testCase)
            % A second factor on the word a: a defining word of two factors.
            info = aliasesOf(join([wordsOnLetters(5, 1:5); "a"], " "));
            testCase.verifyFalse(info.DefiningRelationComplete);
            testCase.verifySize(info.DefiningRelation, [27 1]);
            testCase.verifyEqual(info.Resolution, 2);
            testCase.verifyFalse(info.ResolutionIsLowerBound);
            % Words of odd length: no product of two or three is constant.
            info = aliasesOf(join(wordsOnLetters(6, [1 3 5]), " "));
            testCase.verifyFalse(info.DefiningRelationComplete);
            testCase.verifySize(info.DefiningRelation, [26 1]);
            testCase.verifyEqual(info.Resolution, 4);
            testCase.verifyFalse(info.ResolutionIsLowerBound);
            % All 52 base factors: the shortest words are a four-letter
            % generator with its four letters.
            text = join(string(['a':'z', 'A':'Z'].'), " ") + ...
                " abcd efgh ijkl mnop qrst uvwx yzAB CDEF GHIJ KLMN OPQR STUV WXYZ";
            generators = patworks.doe.internal.parseGenerators(text);
            testCase.verifyEqual(generators.NumBaseFactors, 52);
            testCase.verifyEqual(generators.NumRuns, 2^52);
            info = aliasesOf(text);
            testCase.verifyFalse(info.DefiningRelationComplete);
            testCase.verifySize(info.DefiningRelation, [13 1]);
            testCase.verifyEqual(info.Resolution, 5);
            testCase.verifyTrue(info.ResolutionIsLowerBound);
            testCase.verifyEqual(info.Replication, 1);
            testCase.verifyEqual(info.Confounding.Generator([27 59 65]), ["A"; "yzAB"; "WXYZ"]);
        end
        function invalidGeneratorsAreRefused(testCase, invalid)
            testCase.verifyError(@() patworks.doe.internal.parseGenerators(invalid), ...
                'patworks:doe:Generators');
        end
        function missingAndCharacterTextAreHandled(testCase)
            testCase.verifyError(@() patworks.doe.internal.parseGenerators(string(missing)), ...
                'patworks:doe:Generators');
            testCase.verifyError(@() patworks.doe.internal.parseGenerators(''), ...
                'patworks:doe:Generators');
            generators = patworks.doe.internal.parseGenerators(sprintf(' a\tb  -ab '));
            testCase.verifyEqual(generators.Words, ["a"; "b"; "-ab"]);
            testCase.verifyEqual(generators.Signs, [1; 1; -1]);
            testCase.verifyEqual(generators.Incidence, logical([1 0; 0 1; 1 1]));
            testCase.verifyEqual([generators.NumBaseFactors generators.NumRuns], [2 4]);
        end
    end
    methods (Access = private)
        function expected = expectedFor(testCase, text)
            found = [testCase.Reference.Generators] == text;
            testCase.assertEqual(nnz(found), 1, "No single reference entry for " + text);
            expected = testCase.Reference(found);
        end
    end
end

function runs = runsOf(text)
    generators = patworks.doe.internal.parseGenerators(text);
    runs = patworks.doe.internal.fractionalFactorial(generators);
end

function info = aliasesOf(text)
    generators = patworks.doe.internal.parseGenerators(text);
    info = patworks.doe.internal.aliasStructure(generators, "X" + (1:numel(generators.Signs)));
end

function words = wordsOnLetters(numLetters, sizes)
    % Every word with one of the given numbers of letters, shortest first.
    words = strings(0, 1);
    for count = sizes
        words = [words; string(char('a' - 1 + nchoosek(1:numLetters, count)))]; %#ok<AGROW>
    end
end
