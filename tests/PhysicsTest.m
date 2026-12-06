classdef PhysicsTest < matlab.unittest.TestCase
    properties (TestParameter)
        logarithmicInput = struct('transmittance',"transmittance", ...
            'reflectance',"reflectance");
    end

    methods (Test)
        function convertsAbsorbanceToFractions(testCase)
            step = patworks.preprocessing.IntensityConverter();
            testCase.verifyEqual(step.fitTransform([0 1 2]),[1 .1 .01],AbsTol=1e-14);
        end

        function roundTripsReflectanceKubelkaMunk(testCase)
            forward = patworks.preprocessing.IntensityConverter( ...
                InputUnit="reflectance",OutputUnit="kubelka_munk");
            reverse = patworks.preprocessing.IntensityConverter( ...
                InputUnit="kubelka_munk",OutputUnit="reflectance");
            X = [.1 .3 .6 1];
            testCase.verifyEqual(reverse.fitTransform(forward.fitTransform(X)),X,AbsTol=1e-13);
        end

        function unsupportedPairsFailAtFitting(testCase)
            step = patworks.preprocessing.IntensityConverter( ...
                InputUnit="reflectance",OutputUnit="absorbance");
            testCase.verifyError(@() step.fit([.1 .5 1]), ...
                'patworks:preprocessing:UnsupportedConversion');
        end

        function logsWarnForNonpositiveInputs(testCase,logarithmicInput)
            outputs = struct('transmittance',"absorbance", ...
                'reflectance',"pseudoabsorbance");
            step = patworks.preprocessing.IntensityConverter( ...
                InputUnit=logarithmicInput,OutputUnit=outputs.(logarithmicInput));
            fitted = step.fit([0 -1 1]);
            testCase.verifyWarning(@() fitted.transform([0 -1 1]), ...
                'patworks:preprocessing:NonPhysicalInput');
        end

        function invalidLogsStayReal(testCase)
            step = patworks.preprocessing.IntensityConverter( ...
                InputUnit="transmittance",OutputUnit="absorbance");
            state = warning('off','patworks:preprocessing:NonPhysicalInput');
            testCase.addTeardown(@() warning(state));
            Y = step.fitTransform([0 -1 1]);
            testCase.verifyEqual(Y,[Inf NaN 0],AbsTol=1e-14);
            testCase.verifyTrue(isreal(Y));
        end

        function negativeKubelkaMunkFollowsRealNumpyFormula(testCase)
            step = patworks.preprocessing.IntensityConverter( ...
                InputUnit="kubelka_munk",OutputUnit="reflectance");
            state = warning('off','patworks:preprocessing:NonPhysicalInput');
            testCase.addTeardown(@() warning(state));
            Y = step.fitTransform([-3 -1 0]);
            testCase.verifyEqual(Y,[-2-sqrt(3) NaN 1],AbsTol=1e-13);
            testCase.verifyTrue(isreal(Y));
        end
    end
end
