classdef SelectionTest < matlab.unittest.TestCase
    methods (Test)
        function defaultIndexSelectionKeepsAllVariables(testCase)
            [Y,step] = fitTransform(patworks.preprocessing.IndexSelector(),[1 2 3]);
            testCase.verifyEqual(Y,[1 2 3],AbsTol=eps);
            testCase.verifyEqual(step.getSupport(),true(1,3));
        end
        function duplicatesAndReverseOrderKeepOriginalColumnOrder(testCase)
            step = patworks.preprocessing.IndexSelector(Features=[-1 1 1]);
            [Y,step] = step.fitTransform([10 20 30;40 50 60]);
            testCase.verifyEqual(Y,[10 30;40 60],AbsTol=eps);
            testCase.verifyEqual(step.getSupport(Indices=true),[1 3]);
            testCase.verifyEqual(step.inverseTransform(Y),[10 0 30;40 0 60],AbsTol=eps);
        end
        function acceptsLogicalMask(testCase)
            step = patworks.preprocessing.IndexSelector(Features=[false true true]);
            testCase.verifyEqual(step.fitTransform([10 20 30]),[20 30],AbsTol=eps);
        end
        function coordinateSelectionUsesNearestAndOriginalOrder(testCase)
            step = patworks.preprocessing.IndexSelector( ...
                Features=[1240 905],XAxis=[900 1000 1100 1200]);
            [Y,step] = step.fitTransform([1 2 3 4]);
            testCase.verifyEqual(Y,[1 4],AbsTol=eps);
            metadata = step.transformMetadata(struct());
            testCase.verifyEqual(metadata.XAxis,[900 1200],AbsTol=eps);
        end
        function emptyExplicitIndicesSelectNothing(testCase)
            step = fit(patworks.preprocessing.IndexSelector(Features=[]),[1 2;3 4]);
            testCase.verifyEqual(step.getSupport(),false(1,2));
            testCase.verifyWarning(@()step.transform([1 2;3 4]),'patworks:featureSelection:NoFeaturesSelected');
        end
        function rangeDefaultKeepsTheFullSpectrum(testCase)
            step = patworks.preprocessing.RangeSelector();
            testCase.verifyEqual(step.fitTransform([1 2 3 4]),[1 2 3 4],AbsTol=eps);
            % The former default, End=-1, still drops the last variable.
            step = patworks.preprocessing.RangeSelector(End=-1);
            testCase.verifyEqual(step.fitTransform([1 2 3 4]),[1 2 3],AbsTol=eps);
        end
        function rangeEndIsExclusiveAndClipsBounds(testCase)
            step = patworks.preprocessing.RangeSelector(Start=2,End=4);
            clipped = patworks.preprocessing.RangeSelector(Start=3,End=999,PositionUnits="index");
            testCase.verifyEqual(step.fitTransform([1 2 3 4 5]),[2 3],AbsTol=eps);
            testCase.verifyEqual(clipped.fitTransform([1 2 3 4 5]),[3 4 5],AbsTol=eps);
        end
        function coordinateRangeIsAnInclusiveValueInterval(testCase)
            % Axis values keep every variable in [1050, 1240]: 1100 and 1200.
            step = patworks.preprocessing.RangeSelector( ...
                Start=1050,End=1240,XAxis=[900 1000 1100 1200 1300]);
            testCase.verifyEqual(step.fitTransform([1 2 3 4 5]),[3 4],AbsTol=eps);
        end
        function metadataTracksSelectionAcrossAPipeline(testCase)
            pipeline = patworks.Pipeline({ ...
                patworks.preprocessing.IndexSelector(Features=[3 1]), ...
                patworks.preprocessing.StandardScaler(WithStd=false)});
            metadata = struct('XAxis',[900 1000 1100], ...
                'FeatureNames',["a" "b" "c"]);
            [Y,pipeline] = pipeline.fitTransform([1 2 3;3 4 7],Metadata=metadata);
            result = pipeline.transformMetadata(metadata);
            testCase.verifyEqual(Y,[-1 -2;1 2],AbsTol=1e-13);
            testCase.verifyEqual(result.XAxis,[900 1100],AbsTol=eps);
            testCase.verifyEqual(result.FeatureNames,["a" "c"]);
            testCase.verifyEqual(pipeline.NumFeaturesOut,2,AbsTol=eps);
            testCase.verifyEqual(pipeline.Steps{1}.getFeatureNamesOut(),["x0" "x2"]);
        end
        function featureNamesAndPerRowAxesRetainAlignment(testCase)
            step = fit(patworks.preprocessing.IndexSelector(Features=[2 4]),ones(2,4));
            metadata = step.transformMetadata(struct('XAxis',[1 2 3 4;5 6 7 8]));
            testCase.verifyEqual(metadata.XAxis,[2 4;6 8],AbsTol=eps);
            testCase.verifyEqual(step.getFeatureNamesOut(["a" "b" "c" "d"]),["b" "d"]);
        end
    end
end
