classdef AxisFromDataTest < matlab.unittest.TestCase
    %AxisFromDataTest - Steps that take spectral positions read the data's axis
    %   RangeSelector, PeakNormalizer, BandNormalizer, ConstantBaseline and
    %   ReferenceBaseline read Start/End/Point as axis values when the data
    %   carries an axis (SpectralData or Metadata.XAxis) and PositionUnits="auto";
    %   PositionUnits="index" keeps variable indices; omitted positions are the
    %   documented variables in any units. The data axis is 1000:10:1190, so
    %   axis value 1000 + 10*(k-1) is variable k.

    methods (Test)
        % ------------------------------------------------------ RangeSelector
        function rangeReadsTheAxisFromSpectralData(testCase)
            d = example();
            step = patworks.preprocessing.RangeSelector(Start=1050, End=1120);
            [out, fitted] = fitTransform(step, d);
            withAxis = patworks.preprocessing.RangeSelector(Start=1050, End=1120, XAxis=d.Axis);
            expected = fitTransform(withAxis, d.X);
            testCase.verifyClass(out, 'patworks.SpectralData');
            testCase.verifyEqual(out.X, expected);
            % Axis values: inclusive interval [1050, 1120] nm.
            testCase.verifyEqual(out.X, d.X(:, 6:13));
            testCase.verifyEqual(out.Axis, d.Axis(6:13));
            testCase.verifyEqual(getSupport(fitted, Indices=true), 6:13);
            testCase.verifyEqual(fitted.FittedAxis, d.Axis);
            testCase.verifyEmpty(fitted.XAxis);
        end

        function rangeIndexUnitsMatchTheMatrixCall(testCase)
            d = example();
            out = fitTransform(patworks.preprocessing.RangeSelector(Start=3, End=8, PositionUnits="index"), d);
            expected = fitTransform(patworks.preprocessing.RangeSelector(Start=3, End=8), d.X);
            testCase.verifyEqual(out.X, expected);
            testCase.verifyEqual(out.X, d.X(:, 3:7));
            testCase.verifyEqual(out.Axis, d.Axis(3:7));
        end

        function rangeDefaultKeepsAllVariablesWithAndWithoutAxis(testCase)
            d = example();
            p = d.NumVariables;
            onData = fit(patworks.preprocessing.RangeSelector(), d);
            onMatrix = fit(patworks.preprocessing.RangeSelector(), d.X);
            withAxis = fit(patworks.preprocessing.RangeSelector(XAxis=d.Axis), d.X);
            testCase.verifyEqual(getSupport(onData, Indices=true), 1:p);
            testCase.verifyEqual(getSupport(onMatrix, Indices=true), 1:p);
            testCase.verifyEqual(getSupport(withAxis, Indices=true), 1:p);
            % Only one limit given: the other keeps its default meaning.
            startOnly = fit(patworks.preprocessing.RangeSelector(Start=1150), d);
            testCase.verifyEqual(getSupport(startOnly, Indices=true), 16:p);
            endOnly = fit(patworks.preprocessing.RangeSelector(End=1030), d);
            testCase.verifyEqual(getSupport(endOnly, Indices=true), 1:4);
        end

        function rangeRefitReadsTheNewAxis(testCase)
            d = example();
            template = patworks.preprocessing.RangeSelector(Start=1050, End=1120);
            fittedA = fit(template, d);
            shifted = patworks.SpectralData(d.X, Axis=d.Axis + 20);
            fittedB = fit(fittedA, shifted);
            testCase.verifyEqual(getSupport(fittedA, Indices=true), 6:13);
            testCase.verifyEqual(getSupport(fittedB, Indices=true), 4:11);
            testCase.verifyEqual(fittedB.FittedAxis, shifted.Axis);
            testCase.verifyFalse(template.IsFitted);
        end

        function rangeUsesMetadataAxisAndKeepsItInTransformMetadata(testCase)
            d = example();
            step = patworks.preprocessing.RangeSelector(Start=1050, End=1120);
            fitted = fit(step, d.X, [], Metadata=struct('XAxis', d.Axis));
            metadata = transformMetadata(fitted, struct());
            testCase.verifyEqual(getSupport(fitted, Indices=true), 6:13);
            testCase.verifyEqual(metadata.XAxis, d.Axis(6:13));
            testCase.verifyEqual(transform(fitted, d.X), d.X(:, 6:13));
        end

        function rangeInAPipelineReadsTheRoutedAxis(testCase)
            d = example();
            pipe = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.preprocessing.RangeSelector(Start=1050, End=1120)});
            out = fitTransform(pipe, d);
            testCase.verifyEqual(out.Axis, d.Axis(6:13));
            testCase.verifySize(out.X, [d.NumSamples 8]);
        end

        function rangeAutoFallsBackToIndicesWithoutAMatchingAxis(testCase)
            d = example();
            step = patworks.preprocessing.RangeSelector(Start=2, End=4);
            fitted = fit(step, d.X, [], Metadata=struct('XAxis', 1:3));
            testCase.verifyEqual(getSupport(fitted, Indices=true), 2:3);
            testCase.verifyEmpty(fitted.FittedAxis);
        end

        function axisUnitsWithoutAnAxisError(testCase)
            d = example();
            X = d.X;
            rangeStep = patworks.preprocessing.RangeSelector(Start=1050, PositionUnits="axis");
            testCase.verifyError(@() fit(rangeStep, X), 'patworks:preprocessing:NoAxis');
            testCase.verifyError(@() fit(rangeStep, X, [], Metadata=struct('XAxis', 1:3)), ...
                'patworks:preprocessing:NoAxis');
            peak = patworks.preprocessing.PeakNormalizer(Point=1050, PositionUnits="axis");
            testCase.verifyError(@() fit(peak, X), 'patworks:preprocessing:NoAxis');
            band = patworks.preprocessing.BandNormalizer(Start=1050, End=1100, PositionUnits="axis");
            testCase.verifyError(@() fit(band, X), 'patworks:preprocessing:NoAxis');
            constant = patworks.preprocessing.ConstantBaseline(Start=1050, End=1100, PositionUnits="axis");
            testCase.verifyError(@() fit(constant, X), 'patworks:preprocessing:NoAxis');
            reference = patworks.preprocessing.ReferenceBaseline(Reference=mean(X, 1), ...
                ScaleReference=true, PositionUnits="axis");
            testCase.verifyError(@() fit(reference, X), 'patworks:preprocessing:NoAxis');
        end

        function suppliedAxisOfTheWrongLengthErrors(testCase)
            d = example();
            rangeStep = patworks.preprocessing.RangeSelector(Start=1050, XAxis=1000:10:1050);
            testCase.verifyError(@() fit(rangeStep, d), 'patworks:preprocessing:InvalidAxis');
            peak = patworks.preprocessing.PeakNormalizer(Point=1050, XAxis=1000:10:1050);
            testCase.verifyError(@() fit(peak, d), 'patworks:preprocessing:AxisSize');
        end

        % ----------------------------------------------------- PeakNormalizer
        function peakReadsTheAxisFromSpectralData(testCase)
            d = example();
            [out, fitted] = fitTransform(patworks.preprocessing.PeakNormalizer(Point=1083), d);
            withAxis = patworks.preprocessing.PeakNormalizer(Point=1083, XAxis=d.Axis);
            expected = fitTransform(withAxis, d.X);
            testCase.verifyEqual(fitted.PointIndex, 9);
            testCase.verifyEqual(out.X, expected, AbsTol=1e-14);
            testCase.verifyEqual(out.X, d.X ./ d.X(:, 9), AbsTol=1e-14);
        end

        function peakIndexUnitsAndDefault(testCase)
            d = example();
            out = fitTransform(patworks.preprocessing.PeakNormalizer(Point=3, PositionUnits="index"), d);
            expected = fitTransform(patworks.preprocessing.PeakNormalizer(Point=3), d.X);
            testCase.verifyEqual(out.X, expected, AbsTol=1e-14);
            testCase.verifyEqual(out.X, d.X ./ d.X(:, 3), AbsTol=1e-14);
            onData = fit(patworks.preprocessing.PeakNormalizer(), d);
            onMatrix = fit(patworks.preprocessing.PeakNormalizer(), d.X);
            testCase.verifyEqual(onData.PointIndex, 1);
            testCase.verifyEqual(onMatrix.PointIndex, 1);
        end

        % ----------------------------------------------------- BandNormalizer
        function bandReadsTheAxisFromSpectralData(testCase)
            d = example();
            step = patworks.preprocessing.BandNormalizer(Start=1040, End=1100, Aggregation="area");
            [out, fitted] = fitTransform(step, d);
            withAxis = patworks.preprocessing.BandNormalizer(Start=1040, End=1100, ...
                XAxis=d.Axis, Aggregation="area");
            expected = fitTransform(withAxis, d.X);
            testCase.verifyEqual(fitted.Indices, 5:11);
            testCase.verifyEqual(out.X, expected, AbsTol=1e-14);
            bandArea = trapz(d.Axis(5:11), d.X(:, 5:11), 2);
            testCase.verifyEqual(out.X, d.X ./ bandArea, AbsTol=1e-12);
        end

        function bandIndexUnitsAndDefault(testCase)
            d = example();
            p = d.NumVariables;
            out = fitTransform(patworks.preprocessing.BandNormalizer(Start=2, End=6, PositionUnits="index"), d);
            expected = fitTransform(patworks.preprocessing.BandNormalizer(Start=2, End=6), d.X);
            testCase.verifyEqual(out.X, expected, AbsTol=1e-14);
            testCase.verifyEqual(out.X, d.X ./ mean(d.X(:, 2:5), 2), AbsTol=1e-14);
            % The default band is the whole spectrum, with or without an axis.
            onData = fit(patworks.preprocessing.BandNormalizer(), d);
            onMatrix = fit(patworks.preprocessing.BandNormalizer(), d.X);
            withAxis = fit(patworks.preprocessing.BandNormalizer(XAxis=d.Axis), d.X);
            testCase.verifyEqual(onData.Indices, 1:p);
            testCase.verifyEqual(onMatrix.Indices, 1:p);
            testCase.verifyEqual(withAxis.Indices, 1:p);
        end

        % --------------------------------------------------- ConstantBaseline
        function constantReadsTheAxisFromSpectralData(testCase)
            d = example();
            step = patworks.preprocessing.ConstantBaseline(Start=1150, End=1190);
            [out, fitted] = fitTransform(step, d);
            withAxis = patworks.preprocessing.ConstantBaseline(Start=1150, End=1190, XAxis=d.Axis);
            expected = fitTransform(withAxis, d.X);
            testCase.verifyEqual(fitted.Indices, 16:20);
            testCase.verifyEqual(out.X, expected, AbsTol=1e-14);
            testCase.verifyEqual(out.X, d.X - mean(d.X(:, 16:20), 2), AbsTol=1e-14);
        end

        function constantIndexUnitsAndDefault(testCase)
            d = example();
            out = fitTransform(patworks.preprocessing.ConstantBaseline(Start=2, End=4, PositionUnits="index"), d);
            expected = fitTransform(patworks.preprocessing.ConstantBaseline(Start=2, End=4), d.X);
            testCase.verifyEqual(out.X, expected, AbsTol=1e-14);
            onData = fit(patworks.preprocessing.ConstantBaseline(), d);
            onMatrix = fit(patworks.preprocessing.ConstantBaseline(), d.X);
            withAxis = fit(patworks.preprocessing.ConstantBaseline(XAxis=d.Axis), d.X);
            testCase.verifyEqual(onData.Indices, 1:2);
            testCase.verifyEqual(onMatrix.Indices, 1:2);
            testCase.verifyEqual(withAxis.Indices, 1:2);
        end

        % -------------------------------------------------- ReferenceBaseline
        function referenceReadsTheAxisFromSpectralData(testCase)
            d = example();
            background = mean(d.X, 1);
            step = patworks.preprocessing.ReferenceBaseline(Reference=background, ...
                ScaleReference=true, Start=1050, End=1150);
            [out, fitted] = fitTransform(step, d);
            withAxis = patworks.preprocessing.ReferenceBaseline(Reference=background, ...
                ScaleReference=true, Start=1050, End=1150, XAxis=d.Axis);
            expected = fitTransform(withAxis, d.X);
            testCase.verifyEqual(fitted.ScalingIndices, 6:16);
            testCase.verifyEqual(fitted.ScalingAxis, d.Axis(6:16));
            testCase.verifyEqual(out.X, expected, AbsTol=1e-13);
        end

        function referenceIndexUnitsAndDefault(testCase)
            d = example();
            p = d.NumVariables;
            background = mean(d.X, 1);
            step = patworks.preprocessing.ReferenceBaseline(Reference=background, ...
                ScaleReference=true, Start=2, End=5, PositionUnits="index");
            [out, fitted] = fitTransform(step, d);
            onMatrix = patworks.preprocessing.ReferenceBaseline(Reference=background, ...
                ScaleReference=true, Start=2, End=5);
            expected = fitTransform(onMatrix, d.X);
            testCase.verifyEqual(fitted.ScalingIndices, 2:4);
            testCase.verifyEqual(out.X, expected, AbsTol=1e-13);
            onData = fit(patworks.preprocessing.ReferenceBaseline(Reference=background, ...
                ScaleReference=true), d);
            testCase.verifyEqual(onData.ScalingIndices, 1:p);
            testCase.verifyEqual(onData.ScalingAxis, d.Axis);
            % Without ScaleReference no positions are read, so no axis is needed.
            plain = fit(patworks.preprocessing.ReferenceBaseline(Reference=background, ...
                PositionUnits="axis"), d.X);
            testCase.verifyEqual(transform(plain, d.X), d.X - background, AbsTol=1e-14);
        end

        function defaultIndexAxisKeepsIndexRules(testCase)
            % SpectralData without an axis has 1:p; "auto" must keep index rules there.
            X = reshape(1:24, 4, 6);
            d = patworks.SpectralData(X);
            fitted = fit(patworks.preprocessing.RangeSelector(End=-1), d);
            testCase.verifyEqual(getSupport(fitted, Indices=true), 1:5);
            testCase.verifyEmpty(fitted.FittedAxis);
        end
    end
end

function d = example()
    % Five positive spectra on a 1000:10:1190 nm axis (20 variables).
    rowsIn = (1:5).';
    columnsIn = 1:20;
    X = 2 + 0.1*rowsIn + 0.5*sin(columnsIn/3) + 0.01*rowsIn*columnsIn;
    d = patworks.SpectralData(X, Axis=1000:10:1190, AxisName="Wavelength", AxisUnits="nm");
end
