classdef RangeSelectorRangesTest < matlab.unittest.TestCase
    %RangeSelectorRangesTest - RangeSelector(Ranges=[a b; c d]) keeps axis ranges
    %   The axis is 1000:10:1190, so axis value 1000 + 10*(k-1) is variable k.

    methods (Test)
        function keepsTheUnionOfInclusiveRanges(testCase)
            d = example();
            step = patworks.preprocessing.RangeSelector(Ranges=[1020 1050; 1100 1120]);
            [out, fitted] = fitTransform(step, d);
            expected = [3:6, 11:13];
            testCase.verifyEqual(getSupport(fitted, Indices=true), expected);
            testCase.verifyClass(out, 'patworks.SpectralData');
            testCase.verifyEqual(out.X, d.X(:, expected));
            testCase.verifyEqual(out.Axis, d.Axis(expected));
            testCase.verifyEqual(fitted.FittedAxis, d.Axis);
            testCase.verifyEqual(fitted.Ranges, [1020 1050; 1100 1120]);
        end

        function orderOverlapAndDirectionDoNotMatter(testCase)
            d = example();
            a = fit(patworks.preprocessing.RangeSelector(Ranges=[1100 1120; 1020 1050]), d);
            b = fit(patworks.preprocessing.RangeSelector(Ranges=[1050 1020; 1120 1100; 1030 1040]), d);
            descending = patworks.SpectralData(fliplr(d.X), Axis=fliplr(d.Axis));
            c = fit(patworks.preprocessing.RangeSelector(Ranges=[1020 1050; 1100 1120]), descending);
            testCase.verifyEqual(getSupport(a, Indices=true), [3:6, 11:13]);
            testCase.verifyEqual(getSupport(b, Indices=true), [3:6, 11:13]);
            testCase.verifyEqual(fliplr(getSupport(c)), getSupport(a));
        end

        function readsAxisFromOptionOrMetadataAndMatchesStartEnd(testCase)
            d = example();
            onData = fit(patworks.preprocessing.RangeSelector(Ranges=[1050 1120]), d);
            withAxis = fit(patworks.preprocessing.RangeSelector(Ranges=[1050 1120], Axis=d.Axis), d.X);
            withMeta = fit(patworks.preprocessing.RangeSelector(Ranges=[1050 1120]), d.X, ...
                Metadata=struct('XAxis', d.Axis));
            oneRange = fit(patworks.preprocessing.RangeSelector(Start=1050, End=1120), d);
            testCase.verifyEqual(getSupport(onData), getSupport(oneRange));
            testCase.verifyEqual(getSupport(withAxis), getSupport(oneRange));
            testCase.verifyEqual(getSupport(withMeta), getSupport(oneRange));
        end

        function aRangeMayReachPastTheAxis(testCase)
            d = example();
            fitted = fit(patworks.preprocessing.RangeSelector(Ranges=[900 1015; 1180 2000]), d);
            testCase.verifyEqual(getSupport(fitted, Indices=true), [1 2 19 20]);
        end

        function fitsInsideAPipelineOnTrainingRowsOnly(testCase)
            d = example();
            pipe = patworks.Pipeline({patworks.preprocessing.RangeSelector(Ranges=[1000 1040; 1150 1190]), ...
                patworks.preprocessing.MeanCenter()});
            fitted = fit(pipe, d.rows(1:6));
            out = transform(fitted, d.rows(7:12));
            kept = [1:5, 16:20];
            expected = d.X(7:12, kept) - mean(d.X(1:6, kept), 1);
            testCase.verifyEqual(out.X, expected, AbsTol=1e-12);
            testCase.verifyEqual(out.Axis, d.Axis(kept));
        end

        function errorsAreClear(testCase)
            d = example();
            testCase.verifyError(@() fit(patworks.preprocessing.RangeSelector(Ranges=[1000 1040]), d.X), ...
                'patworks:preprocessing:NoAxis');
            testCase.verifyError(@() fit(patworks.preprocessing.RangeSelector(Ranges=[1000 1040; 1041 1049]), d), ...
                'patworks:preprocessing:EmptyRange');
            testCase.verifyError(@() fit(patworks.preprocessing.RangeSelector(Ranges=[2000 2100]), d), ...
                'patworks:preprocessing:EmptyRange');
            testCase.verifyError(@() patworks.preprocessing.RangeSelector(Ranges=[1 2 3]), ...
                'patworks:preprocessing:InvalidRange');
            testCase.verifyError(@() patworks.preprocessing.RangeSelector(Ranges=[1000 1040], Start=1000), ...
                'patworks:preprocessing:InvalidRange');
            testCase.verifyError(@() patworks.preprocessing.RangeSelector(Ranges=[1000 1040], PositionUnits="index"), ...
                'patworks:preprocessing:InvalidRange');
            testCase.verifyError(@() patworks.preprocessing.RangeSelector(Ranges=[1000 NaN]), ...
                'MATLAB:validators:mustBeFinite');
            testCase.verifyError(@() fit(patworks.preprocessing.RangeSelector(Ranges=[1000 1040], Axis=1:3), d.X), ...
                'patworks:preprocessing:InvalidAxis');
        end

        function namesShowTheRanges(testCase)
            step = patworks.preprocessing.RangeSelector(Ranges=[1020 1050; 1100 1120]);
            testCase.verifyEqual(patworks.modelSelection.internal.describeScreeningStep(step, struct()), ...
                "Ranges[1020..1050,1100..1120]");
            fitted = fit(step, example());
            testCase.verifyEqual(patworks.preprocessing.RangeSelector().Ranges, zeros(0, 2));
            testCase.verifyEqual(nnz(getSupport(fitted)), 7);
        end
    end
end

function d = example()
    axisValues = 1000:10:1190;
    X = (1:12).' * (1:20) / 10 + sin((1:12).' * axisValues / 370);
    d = patworks.SpectralData(X, Axis=axisValues, AxisUnits="nm");
end
