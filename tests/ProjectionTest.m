classdef ProjectionTest < matlab.unittest.TestCase
    %ProjectionTest - Verify supervised and external projection behavior

    properties (TestParameter)
        projectionCase = struct( ...
            'direct', "do", 'opls', "opls", 'wold', "wold", ...
            'sjoblom', "sjoblom", 'fearn', "fearn", 'external', "epo");
        supervisedCase = struct('direct', "do", 'opls', "opls", 'osc', "wold");
        varianceCase = struct('direct', "do", 'opls', "opls");
        oscMethod = struct('wold', "wold", 'sjoblom', "sjoblom", 'fearn', "fearn");
        iterativeMethod = struct('wold', "wold", 'sjoblom', "sjoblom");
    end

    methods (Test)
        function projectionsPreserveShapeAndProduceFiniteValues(testCase, projectionCase)
            [X, Y, Xtest] = calibrationData();

            fitted = fitProjection(projectionCase, X, Y);
            actual = fitted.transform(Xtest);

            testCase.verifySize(actual, size(Xtest));
            testCase.verifyTrue(all(isfinite(actual), 'all'));
            testCase.verifyEqual(fitted.NumFeaturesIn, size(X, 2));
            testCase.verifyEqual(fitted.NumFeaturesOut, size(X, 2));
            testCase.verifyTrue(fitted.IsFitted);
        end

        function projectionsRestoreCalibrationMeans(testCase, projectionCase)
            [X, Y] = calibrationData();

            fitted = fitProjection(projectionCase, X, Y);
            actual = fitted.transform(X);

            testCase.verifyEqual(mean(actual, 1), mean(X, 1), AbsTol=1e-11);
        end

        function predictionsDoNotDependOnOtherPredictionRows(testCase, projectionCase)
            [X, Y, Xtest] = calibrationData();
            fitted = fitProjection(projectionCase, X, Y);

            batch = fitted.transform(Xtest);
            single = fitted.transform(Xtest(1, :));

            testCase.verifyEqual(batch(1, :), single, AbsTol=1e-11);
        end

        function supervisedProjectionRequiresResponses(testCase, supervisedCase)
            [X, ~] = calibrationData();
            template = makeProjection(supervisedCase);

            testCase.verifyError(@() template.fit(X), ...
                'patworks:preprocessing:MissingResponse');
        end

        function supervisedProjectionRejectsSingleSample(testCase, supervisedCase)
            template = makeProjection(supervisedCase);

            testCase.verifyError(@() template.fit([1 2 3], 1), ...
                'patworks:preprocessing:TooFewSamples');
        end

        function supervisedProjectionRejectsMisalignedResponses(testCase, supervisedCase)
            template = makeProjection(supervisedCase);

            testCase.verifyError(@() template.fit([1 2; 3 4; 5 6], [1; 2]), ...
                'patworks:preprocessing:ResponseSize');
        end

        function zeroVarianceIsRejectedWhereSourceRequiresIt(testCase, varianceCase)
            template = makeProjection(varianceCase);

            testCase.verifyError(@() template.fit(ones(4, 3), (1:4).'), ...
                'patworks:preprocessing:ZeroVariance');
        end

        function directProjectionSupportsConstantResponse(testCase)
            X = [1 0; -1 0; 0 2; 0 -2];
            template = patworks.preprocessing.DirectOrthogonalization();

            [actual, fitted] = template.fitTransform(X, ones(4, 1));

            testCase.verifyEqual(actual, [1 0; -1 0; 0 0; 0 0], AbsTol=1e-12);
            testCase.verifyEqual(fitted.RetainedVarianceRatio, 0.2, AbsTol=1e-12);
            testCase.verifyEqual(fitted.RemovedVarianceRatio, 0.8, AbsTol=1e-12);
        end

        function directProjectionSupportsMultipleResponses(testCase)
            Y = [-1 -1; -1 1; 1 -1; 1 1];
            nuisance = [1; -1; -1; 1];
            X = [Y, 3*nuisance];
            template = patworks.preprocessing.DirectOrthogonalization();

            fitted = template.fit(X, Y);
            actual = fitted.transform([4 5 6]);

            testCase.verifyEqual(actual, [4 5 0], AbsTol=1e-12);
        end

        function directBoundIncludesEconomyZeroSingularDirection(testCase)
            template = patworks.preprocessing.DirectOrthogonalization(NumComponents=2);

            fitted = template.fit([1 2 4; 3 4 9], [1; 2]);

            testCase.verifySize(fitted.XWeightsOrth, [3 2]);
        end

        function directRejectsMoreThanEconomyComponents(testCase)
            template = patworks.preprocessing.DirectOrthogonalization(NumComponents=3);

            testCase.verifyError(@() template.fit([1 2 4; 3 4 9], [1; 2]), ...
                'patworks:preprocessing:TooManyComponents');
        end

        function oplsMatchesPublishedRetainedVariance(testCase)
            X = [-2.18 -2.18; 1.84 -0.16; -0.48 1.52; 0.83 0.83];
            Y = [2; 2; 0; -4];
            template = patworks.preprocessing.OPLSFilter();

            fitted = template.fit(X, Y);

            testCase.verifyEqual(fitted.RetainedVarianceRatio, ...
                0.5743272092463821, AbsTol=1e-10);
            testCase.verifyEqual(fitted.RetainedVarianceRatio + ...
                fitted.RemovedVarianceRatio, 1, AbsTol=1e-12);
        end

        function oplsRejectsComponentsBeyondCenteredDimensions(testCase)
            template = patworks.preprocessing.OPLSFilter(NumComponents=3);

            testCase.verifyError(@() template.fit([1 2; 3 4; 5 6], [1; 2; 3]), ...
                'patworks:preprocessing:TooManyComponents');
        end

        function oplsRejectsMissingOrthogonalVariation(testCase)
            % With one variable nothing is orthogonal to y: the orthogonal
            % weight is zero and normalising it gave NaN before.
            X = (1:6).' + [0.1; -0.2; 0.3; 0; 0.2; -0.1];
            testCase.verifyError(@() fit(patworks.preprocessing.OPLSFilter(), X, (1:6).'), ...
                'patworks:preprocessing:ZeroNorm');
        end

        function oplsRemovesOnlyResponseOrthogonalVariation(testCase)
            % Trygg and Wold (2002): the removed scores are orthogonal to
            % every response, so X'Y is unchanged. Up to 1.2.0 the filter was
            % orthogonal to the first direction of X'Y only (correlation 0.24
            % on these data).
            [X, Y] = severalResponses();
            fitted = fit(patworks.preprocessing.OPLSFilter(NumComponents=3), X, Y);
            Yc = Y - mean(Y, 1);
            correlation = (fitted.XScoresOrth.' * Yc) ./ ...
                (vecnorm(fitted.XScoresOrth).' * vecnorm(Yc));
            testCase.verifyEqual(correlation, zeros(3), AbsTol=1e-10);
            before = (X - mean(X, 1)).' * Yc;
            after = (transform(fitted, X) - mean(X, 1)).' * Yc;
            testCase.verifyEqual(after, before, AbsTol=1e-10 * norm(before));
            testCase.verifyGreaterThan(fitted.RemovedVarianceRatio, 0.01);
        end

        function oplsStaysOrthogonalWhenLittleOfTheLoadingIsLeft(testCase)
            % Six overlapping bands and 1e-4 noise: from the fourth component
            % less than 1e-5 of the loading is orthogonal to the responses.
            % Projecting it once leaves a correlation of 4e-5; twice, 2e-12.
            stream = RandStream('mt19937ar', 'Seed', 8);
            bands = exp(-((1:60) - linspace(1, 60, 6).').^2 / 72);
            amounts = rand(stream, 40, 6);
            X = amounts*bands + 1e-4*(rand(stream, 40, 60) - 0.5);
            Y = amounts(:, 1:3) + 0.05*(rand(stream, 40, 3) - 0.5);
            fitted = fit(patworks.preprocessing.OPLSFilter(NumComponents=5), X, Y);
            Yc = Y - mean(Y, 1);
            correlation = (fitted.XScoresOrth.' * Yc) ./ ...
                (vecnorm(fitted.XScoresOrth).' * vecnorm(Yc));
            testCase.verifyEqual(correlation, zeros(5, 3), AbsTol=1e-9);
            before = (X - mean(X, 1)).' * Yc;
            after = (transform(fitted, X) - mean(X, 1)).' * Yc;
            testCase.verifyEqual(after, before, AbsTol=1e-10 * norm(before));
        end

        function oplsTreatsNearlyCollinearResponsesAsOne(testCase)
            % A second response that is a multiple of the first adds no
            % weight direction above the published limit (1e-10 of the sum of
            % squares), so the one-response result is the reference. A
            % numerical-rank rule would follow the 1e-7 noise instead.
            [X, Y, noise] = severalResponses();
            y = Y(:, 1);
            noise = noise * norm(y - mean(y)) / norm(noise);
            template = patworks.preprocessing.OPLSFilter(NumComponents=2);
            single = fitTransform(template, X, y);
            scale = max(abs(X - mean(X, 1)), [], 'all');
            testCase.verifyEqual(fitTransform(template, X, [y, 2*y]), single, ...
                AbsTol=1e-10 * scale);
            testCase.verifyEqual(fitTransform(template, X, [y, 2*y + 1e-7*noise]), ...
                single, AbsTol=1e-5 * scale);
            distinct = fitTransform(template, X, [y, 2*y + 1e-2*noise]);
            testCase.verifyGreaterThan(max(abs(distinct - single), [], 'all'), 0.1 * scale);
        end

        function oplsIgnoresConstantResponsesAndResponseUnits(testCase)
            % A constant response has no weight, whatever rounding centring
            % leaves (0.1 is not exact in binary). A response in units a
            % million times smaller must still count.
            [X, Y] = severalResponses();
            template = patworks.preprocessing.OPLSFilter(NumComponents=2);
            scale = max(abs(X - mean(X, 1)), [], 'all');
            single = fitTransform(template, X, Y(:, 1));
            withConstant = fitTransform(template, X, [Y(:, 1), 0.1*ones(size(Y, 1), 1)]);
            testCase.verifyEqual(withConstant, single, AbsTol=1e-10 * scale);

            fitted = fit(template, X, Y(:, 1:2) .* [1 1e6]);
            Yc = Y(:, 1:2) - mean(Y(:, 1:2), 1);
            correlation = (fitted.XScoresOrth.' * Yc) ./ ...
                (vecnorm(fitted.XScoresOrth).' * vecnorm(Yc));
            testCase.verifyEqual(correlation, zeros(2), AbsTol=1e-10);
        end

        function oplsRejectsVariationSpannedByTheResponses(testCase)
            % Two variables and two responses that determine them: every
            % direction of X belongs to a response.
            X = [1 0; 0 1; -1 0; 0 -1; 2 1];
            testCase.verifyError(@() fit(patworks.preprocessing.OPLSFilter(), ...
                X, X*[1 2; 3 -1]), 'patworks:preprocessing:ZeroNorm');
        end

        function oscRejectsZeroNormScores(testCase, oscMethod)
            template = patworks.preprocessing.OSC( ...
                NumComponents=1, Method=oscMethod);

            testCase.verifyError(@() template.fit(zeros(6, 4), (1:6).'), ...
                'patworks:preprocessing:ZeroNorm');
        end

        function iterativeOscWarnsWhenIterationCapIsReached(testCase, iterativeMethod)
            [X, Y] = calibrationData();
            template = patworks.preprocessing.OSC( ...
                NumComponents=1, Method=iterativeMethod, ...
                MaxIterations=1, Tolerance=0);

            testCase.verifyWarning(@() template.fit(X, Y(:, 1)), ...
                'patworks:preprocessing:Convergence');
        end

        function fearnRecordsOneStepForEachComponent(testCase)
            [X, Y] = calibrationData();
            template = patworks.preprocessing.OSC( ...
                NumComponents=2, Method="fearn");

            fitted = template.fit(X, Y);

            testCase.verifyEqual(fitted.NumIterations, [1 1]);
        end

        function oscTransformRepeatsTheFitDeflation(testCase, oscMethod)
            % transform(fit(X,y),X) must apply the correction the fit
            % made: X - T*P' plus the mean. Up to 0.20 Method="wold"
            % deflated with t* in fit but removed X*w in transform.
            for data = ["narrow", "wide"]
                [X, Y] = oscData(data);
                fitted = fit(patworks.preprocessing.OSC(NumComponents=2, ...
                    Method=oscMethod, Tolerance=1e-12, MaxIterations=5000), X, Y);
                Xc = X - mean(X, 1);
                deflated = Xc - fitted.Scores * fitted.Loadings.' + mean(X, 1);
                testCase.verifyEqual(transform(fitted, X), deflated, ...
                    AbsTol=1e-10 * max(abs(X), [], 'all'));
                testCase.verifyEqual(Xc * fitted.Weights(:, 1), fitted.Scores(:, 1), ...
                    AbsTol=1e-10 * norm(fitted.Scores(:, 1)));
            end
        end

        function woldOscKeepsTheCovarianceWithY(testCase)
            % With p > n the generalised inverse reproduces t* exactly, so
            % the removed scores are orthogonal to y and X'y is unchanged
            % by transform (Wold et al. 1998). Up to 0.20 transform lost a
            % large part of X'y.
            [X, y] = oscData("wide");
            fitted = fit(patworks.preprocessing.OSC(NumComponents=2, ...
                Tolerance=1e-12, MaxIterations=5000), X, y);
            yc = y - mean(y);
            before = (X - mean(X, 1)).' * yc;
            after = (transform(fitted, X) - mean(X, 1)).' * yc;
            testCase.verifyEqual(after, before, AbsTol=1e-9 * norm(before));
            testCase.verifyEqual(fitted.Scores.' * yc, [0; 0], ...
                AbsTol=1e-9 * norm(fitted.Scores) * norm(yc));
        end

        function woldOscFirstComponentMatchesClosedForm(testCase)
            % Wold et al. (1998) with p > n: X*w = t* exactly, so one pass
            % removes u = Q*t1/||Q*t1||, t1 the first principal component
            % score and Q the projector orthogonal to y (Fearn 2000). The
            % corrected calibration is (I - u*u')*Xc. Independent of the
            % OSC code.
            [X, y] = oscData("wide");
            Xc = X - mean(X, 1);
            yc = y - mean(y);
            Q = eye(numel(y)) - yc * yc.' / (yc.' * yc);
            [~, ~, V] = svd(Xc, 'econ');
            u = Q * (Xc * V(:, 1));
            u = u / norm(u);
            expected = (eye(numel(y)) - u * u.') * Xc + mean(X, 1);
            fitted = fit(patworks.preprocessing.OSC(NumComponents=1), X, y);
            testCase.verifyEqual(transform(fitted, X), expected, ...
                AbsTol=1e-10 * max(abs(Xc), [], 'all'));
            testCase.verifyEqual(fitted.NumIterations, 2);
        end

        function epoWithoutExternalDataIsIdentity(testCase)
            template = patworks.preprocessing.EPO();
            fitted = template.fit([1 2 3]);

            actual = fitted.transform([4 5 6]);

            testCase.verifyEqual(actual, [4 5 6], AbsTol=1e-12);
            testCase.verifySize(fitted.VExternal, [3 0]);
        end

        function epoUsesWithinGroupVariationAndDropsSingletons(testCase)
            X = [1 2 3; 3 4 5; 5 6 7];
            external = [0 0 0; 2 0 0; 0 10 0; -2 10 0; 999 999 999];
            metadata = struct('XExternal', external, 'SampleIDs', [1 1 2 2 3]);
            template = patworks.preprocessing.EPO( ...
                NumComponents=1);

            fitted = template.fit(X, Metadata=metadata);
            actual = fitted.transform([10 20 30]);

            testCase.verifyEqual(actual, [3 20 30], AbsTol=1e-12);
            testCase.verifyEqual(metadata.XExternal, external, AbsTol=1e-12);
            testCase.verifyEqual(metadata.SampleIDs, [1 1 2 2 3]);
        end

        function epoAllSingletonsGiveIdentity(testCase)
            metadata = struct('XExternal', [1 2 3; 2 1 4; 3 4 1; 2 5 3], ...
                'SampleIDs', ["a" "b" "c" "d"]);
            template = patworks.preprocessing.EPO();

            fitted = template.fit([1 2 3; 3 4 5], Metadata=metadata);
            actual = fitted.transform([8 9 10]);

            testCase.verifyEqual(actual, [8 9 10], AbsTol=1e-12);
            testCase.verifySize(fitted.VExternal, [3 0]);
        end

        function epoCoalescesNanSampleIDsLikeNumpy(testCase)
            metadata = struct('XExternal', [0 0 0; 2 0 0; 999 999 999], ...
                'SampleIDs', [NaN NaN 1]);
            template = patworks.preprocessing.EPO( ...
                NumComponents=1);

            fitted = template.fit([1 2 3; 3 4 5], Metadata=metadata);
            actual = fitted.transform([8 9 10]);

            testCase.verifyEqual(actual, [2 9 10], AbsTol=1e-12);
        end

        function epoKeepsNoDirectionWithoutExternalVariation(testCase)
            % Was epoTruncatesComponentsWithoutRankFiltering (expecting two
            % directions): external spectra without variation support none,
            % and EPO must then leave the spectra alone.
            metadata = struct('XExternal', zeros(2, 3));
            template = patworks.preprocessing.EPO( ...
                NumComponents=99);

            fitted = template.fit([1 2 3; 3 4 5], Metadata=metadata);

            testCase.verifySize(fitted.VExternal, [3 0]);
            testCase.verifyEqual(fitted.transform([8 9 10]), [8 9 10]);
        end

        function epoIgnoresSampleIDsOfTheFittedSpectra(testCase)
            % SpectralData puts the IDs of the fitted rows in Metadata.SampleIDs;
            % they must not be read as group labels of the external rows.
            X = [1 2 3; 3 4 5; 5 6 7];
            external = [0 0 0; 2 0 0; 0 10 0; -2 10 0];
            plain = patworks.preprocessing.EPO(NumComponents=1).fit(X, ...
                Metadata=struct('XExternal', external));
            withRowIDs = patworks.preprocessing.EPO(NumComponents=1).fit(X, ...
                Metadata=struct('XExternal', external, 'SampleIDs', ["a" "b" "c"]));
            testCase.verifyEqual(withRowIDs.VExternal, plain.VExternal, AbsTol=1e-12);
            explicit = patworks.preprocessing.EPO(NumComponents=1).fit(X, ...
                Metadata=struct('XExternal', external, 'SampleIDs', ["a" "b" "c"], ...
                'ExternalSampleIDs', [1 1 2 2]));
            legacy = patworks.preprocessing.EPO(NumComponents=1).fit(X, ...
                Metadata=struct('XExternal', external, 'SampleIDs', [1 1 2 2]));
            testCase.verifyEqual(explicit.VExternal, legacy.VExternal, AbsTol=1e-12);
        end

        function epoRejectsMisalignedSampleIDs(testCase)
            metadata = struct('XExternal', ones(4, 3), 'SampleIDs', [1 1]);
            template = patworks.preprocessing.EPO();

            testCase.verifyError(@() template.fit([1 2 3], Metadata=metadata), ...
                'patworks:preprocessing:SampleIDsSize');
        end

        function epoRejectsIncompatibleExternalWidth(testCase)
            metadata = struct('XExternal', ones(4, 2));
            template = patworks.preprocessing.EPO();

            testCase.verifyError(@() template.fit([1 2 3], Metadata=metadata), ...
                'patworks:preprocessing:ExternalWidth');
        end

        function pipelineForwardsCalibrationResponses(testCase)
            [X, Y] = calibrationData();
            pipeline = patworks.Pipeline({ ...
                patworks.preprocessing.StandardScaler(WithStd=false), ...
                patworks.preprocessing.DirectOrthogonalization()});
            direct = patworks.preprocessing.DirectOrthogonalization();

            actual = pipeline.fitTransform(X, Y);
            expected = direct.fitTransform(X - mean(X, 1), Y);

            testCase.verifyEqual(actual, expected, AbsTol=1e-10);
        end
    end
end

function transformer = makeProjection(kind)
    switch kind
        case "do"
            transformer = patworks.preprocessing.DirectOrthogonalization();
        case "opls"
            transformer = patworks.preprocessing.OPLSFilter();
        case "epo"
            transformer = patworks.preprocessing.EPO( ...
                NumComponents=1);
        otherwise
            transformer = patworks.preprocessing.OSC( ...
                NumComponents=1, Method=kind);
    end
end

function fitted = fitProjection(kind, X, Y)
    template = makeProjection(kind);
    if kind == "epo"
        metadata = struct('XExternal', X + 0.1*sin((1:size(X, 1)).'*(1:size(X, 2))));
        fitted = template.fit(X, Metadata=metadata);
    else
        fitted = template.fit(X, Y);
    end
end

function [X, Y, noise] = severalResponses()
    % 40 spectra of 60 independent uniform variables and three correlated
    % responses with noise; NOISE is one more independent column.
    stream = RandStream('mt19937ar', 'Seed', 8);
    X = rand(stream, 40, 60) - 0.5;
    mixing = 3*(rand(stream, 3, 3) - 0.5);
    Y = X(:, 1:3)*mixing + 0.2*(rand(stream, 40, 3) - 0.5);
    noise = rand(stream, 40, 1) - 0.5;
end

function [X, y] = oscData(shape)
    % Collinear spectra with a response in the first variables: "wide" has
    % more variables than samples (n = 14, p = 40), "narrow" fewer (p = 8).
    n = 14;
    sample = (1:n).';
    if shape == "wide"
        p = 40;
    else
        p = 8;
    end
    grid = linspace(0, 1, p);
    X = (1 + 0.5*sin(0.9*sample)) .* exp(-((grid - 0.3)/0.15).^2) + ...
        (0.8 + 0.4*cos(1.3*sample)) .* exp(-((grid - 0.7)/0.2).^2) + ...
        0.2*sin(0.7*sample) .* grid + 0.05*cos(2.1*sample*(1:p)/p) + ...
        0.02*sin(3.7*sample + (1:p));
    y = sum(X(:, 1:min(5, p)), 2) + 0.05*cos(2.9*sample);
end

function [X, Y, Xtest] = calibrationData()
    grid = linspace(-1, 1, 7);
    sample = (1:13).';
    data = 2 + 0.1*sample + ...
        (0.8 + 0.2*sin(0.3*sample)).*exp(-((grid + 0.3)/0.2).^2) + ...
        (0.6 + 0.15*cos(0.2*sample)).*exp(-((grid - 0.4)/0.3).^2) + ...
        0.03*sample.*grid + 0.08*sin(1.7*sample.*grid) + ...
        0.06*cos(2.3*sample.*(grid + 0.2));
    sample = (1:9).';
    Y = [0.4*sin(0.37*sample) + 0.03*sample + 0.01*cos(0.8*sample), ...
        0.6*cos(0.29*sample) + 0.02*sample.^2];
    X = data(1:9, :);
    Xtest = data(10:13, :);
end
