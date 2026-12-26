classdef Audit121TiltAxisTest < matlab.unittest.TestCase
    %Audit121TiltAxisTest - The baseline tilt of propagateSpectralUncertainty follows the axis
    %   Closed forms with testSupport.FunctionPredictor: a tilt orthogonal
    %   to the coefficients of a linear predictor does not change its
    %   predictions, and a predictor that returns the spectrum of zeros it
    %   is given shows the tilt itself.

    methods (TestClassSetup)
        function addRepository(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        function tiltFollowsAnUnevenAxis(testCase)
            % The tilt on this axis is z = [-1 -0.8 -0.6 1]. b is orthogonal
            % to it: -0.8*0.6 + 0.6*0.8 = 0. With z linear in variable
            % number, [-1 -1/3 1/3 1], z*b was -0.467.
            b = [0; 0.6; -0.8; 0];
            model = testSupport.FunctionPredictor(@(Z) Z * b + 2);
            X = [1 2 3 4; 2 0 1 5];
            r = patworks.validation.propagateSpectralUncertainty(model, X, ...
                Axis=[1000 1100 1200 2000], BaselineSlopeSD=0.1, NumSimulations=50, Seed=4);
            testCase.verifyEqual(r.Components.BaselineSD, zeros(2, 1), AbsTol=1e-12);
            testCase.verifyEqual(r.TotalAnalyticalSD, zeros(2, 1), AbsTol=1e-12);
            % The same axis read from the metadata.
            r = patworks.validation.propagateSpectralUncertainty(model, X, ...
                Metadata=struct('XAxis', [1000 1100 1200 2000]), ...
                BaselineSlopeSD=0.1, NumSimulations=50, Seed=4);
            testCase.verifyEqual(r.Components.BaselineSD, zeros(2, 1), AbsTol=1e-12);
        end

        function tiltRunsFromTheFirstToTheLastVariable(testCase)
            % Copies of a zero spectrum are s*z, so their mean is mean(s)*z.
            % The last variable has z = 1 on a one-directional axis and the
            % same draws s as in the run on the default axis.
            even = Audit121TiltAxisTest.meanTilt(1:4);
            testCase.assertGreaterThan(abs(even(4)), 1e-6);
            up = Audit121TiltAxisTest.meanTilt([1000 1100 1200 2000]);
            testCase.verifyEqual(up / even(4), [-1 -0.8 -0.6 1], AbsTol=1e-9);
            down = Audit121TiltAxisTest.meanTilt([2000 1200 1100 1000]);
            testCase.verifyEqual(down / even(4), [-1 0.6 0.8 1], AbsTol=1e-9);
            % Joined ranges: linear over the axis and inside [-1, 1].
            joined = Audit121TiltAxisTest.meanTilt([500 900 400 1200]);
            testCase.verifyEqual(joined / even(4), [-0.75 0.25 -1 1], AbsTol=1e-9);
        end

        function evenlySpacedAxesKeepTheirResults(testCase)
            model = testSupport.FunctionPredictor(@(Z) Z * [1; -2; 0.5; 3]);
            X = [1 2 3 4; 2 0 1 5];
            simulate = @(varargin) patworks.validation.propagateSpectralUncertainty(model, X, ...
                'BaselineSlopeSD', 0.1, 'NumSimulations', 50, 'Seed', 4, varargin{:});
            expected = simulate();
            testCase.verifyGreaterThan(expected.Components.BaselineSD, 0);
            % Tolerance 0: the tilt of an evenly spaced axis is unchanged.
            testCase.verifyEqual(simulate('Axis', 1000:100:1300), expected);
            testCase.verifyEqual(simulate('Axis', 1300:-100:1000), expected);
        end

        function axisWithMissingValuesFallsBackToVariableNumber(testCase)
            % Metadata.XAxis is not validated; a NaN must not reach the spectra.
            model = testSupport.FunctionPredictor(@(Z) Z * [1; -2; 0.5; 3]);
            X = [1 2 3 4; 2 0 1 5];
            simulate = @(xAxis) patworks.validation.propagateSpectralUncertainty(model, X, ...
                'BaselineSlopeSD', 0.1, 'NumSimulations', 50, 'Seed', 4, ...
                'Metadata', struct('XAxis', xAxis));
            testCase.verifyEqual(simulate([1000 NaN 1200 2000]), simulate(1:4));
        end
    end

    methods (Static, Access = private)
        function values = meanTilt(xAxis)
            model = testSupport.FunctionPredictor(@(Z) Z);
            r = patworks.validation.propagateSpectralUncertainty(model, zeros(1, 4), ...
                Axis=xAxis, BaselineSlopeSD=1, NumSimulations=50, Seed=4);
            values = r.PerturbationBias;
        end
    end
end
