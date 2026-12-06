classdef SpectralDataEstimatorsTest < matlab.unittest.TestCase
    %SpectralDataEstimatorsTest - Every spectral estimator accepts SpectralData
    %   Each case fits, predicts and scores once from a patworks.SpectralData
    %   (responses taken from the data) and once from the plain matrix with
    %   explicit responses, and requires identical numbers.

    properties (TestParameter)
        estimator = cellstr(["PLS" "PCR" "MLR" "HuberPLS" "RobustPLS" ...
            "PredictorEnvelope" "SBC" "CLS" "DomainInvariantPLS" "SPORT" ...
            "SplitConformalRegressor" "PredictionEnsemble" ...
            "BiasCorrectedRegressor" "ConsistencyRegressor" "CooksDistance" ...
            "QResiduals" "StudentizedResiduals" "PLSDA" "SVMDA" "SIMCA" ...
            "RobustPCA" "RotatedPCA" "SparsePCA" "RotatedPredictor" "MCR" ...
            "MLPCA" "NPLS" "BatchMonitor" "FittedImputer" ...
            "MetadataFunctionTransformer" "VSN"])
    end

    methods (TestClassSetup)
        function addProject(testCase)
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fileparts(fileparts(mfilename('fullpath')))));
        end
    end

    methods (Test)
        function spectralDataMatchesMatrixCall(testCase, estimator)
            [actual, expected] = runCase(estimator);
            testCase.verifyEqual(numel(actual), numel(expected));
            for k = 1:numel(expected)
                message = sprintf('%s output %d differs.', estimator, k);
                if isnumeric(expected{k})
                    testCase.verifyEqual(actual{k}, expected{k}, message, AbsTol=1e-12);
                else
                    testCase.verifyEqual(actual{k}, expected{k}, message);
                end
            end
        end

        function matlabEstimatorMatchesMatrixCall(testCase)
            testCase.assumeTrue(patworks.compose.MatlabEstimator.isAvailable(), ...
                'Statistics and Machine Learning Toolbox is not available.');
            previous = rng;
            testCase.addTeardown(@() rng(previous));
            d = regressionData();
            template = patworks.compose.MatlabEstimator(Task="regression", Method="svm", Seed=5);
            fromData = template.fit(d);
            fromMatrix = template.fit(d.X, d.Y);
            testCase.verifyEqual(fromData.predict(d), fromMatrix.predict(d.X), AbsTol=1e-12);
            testCase.verifyEqual(fromData.score(d), fromMatrix.score(d.X, d.Y), AbsTol=1e-12);
        end

        function scoreWithoutResponsesIsAnError(testCase)
            d = regressionData();
            bare = patworks.SpectralData(d.X, Axis=d.Axis);
            pcr = patworks.regression.PCR(NumComponents=2).fit(d);
            testCase.verifyError(@() pcr.score(bare), 'patworks:estimator:MissingResponses');
            plsda = patworks.classification.PLSDA(NumComponents=2).fit(classData());
            testCase.verifyError(@() plsda.score(bare), 'patworks:data:NoClassLabels');
        end

        function imputedSpectraKeepTheirAxis(testCase)
            d = missingData();
            out = patworks.preprocessing.FittedImputer().fitTransform(d);
            testCase.verifyClass(out, 'patworks.SpectralData');
            testCase.verifyEqual(out.Axis, d.Axis);
            testCase.verifyFalse(any(isnan(out.X), 'all'));
        end

        function unsupervisedFitsIgnoreStoredResponses(testCase)
            d = mixtureData();
            fromData = patworks.decomposition.MCR(NumComponents=2).fit(d);
            fromMatrix = patworks.decomposition.MCR(NumComponents=2).fit(d.X);
            testCase.verifyEqual(fromData.predict(d), fromMatrix.predict(d.X), AbsTol=1e-12);
            testCase.verifyError(@() patworks.decomposition.MCR(NumComponents=2).fit(d, d.Y), ...
                'patworks:decomposition:UnexpectedResponses');
        end
    end
end

function [actual, expected] = runCase(name)
    switch string(name)
        case "PLS"
            d = regressionData(); X = d.X; y = d.Y;
            template = patworks.regression.PLS(NumComponents=2);
            a = template.fit(d); b = template.fit(X, y);
            [Ta, ~, Ua] = template.fitTransform(d);
            [Tb, ~, Ub] = template.fitTransform(X, y);
            da = a.diagnostics(d); db = b.diagnostics(X, y);
            actual = {a.transform(d), Ta, Ua, da.Predictions, da.Residuals, da.QResiduals};
            expected = {b.transform(X), Tb, Ub, db.Predictions, db.Residuals, db.QResiduals};
        case "PCR"
            d = regressionData(); X = d.X; y = d.Y;
            template = patworks.regression.PCR(NumComponents=2);
            a = template.fit(d); b = template.fit(X, y);
            da = a.diagnostics(d); db = b.diagnostics(X, y);
            actual = {a.predict(d), a.transform(d), template.fitTransform(d), a.score(d), ...
                da.Predictions, da.Residuals};
            expected = {b.predict(X), b.transform(X), template.fitTransform(X, y), b.score(X, y), ...
                db.Predictions, db.Residuals};
        case "MLR"
            d = regressionData(); X = d.X; y = d.Y;
            a = patworks.regression.MLR().fit(d); b = patworks.regression.MLR().fit(X, y);
            actual = {a.predict(d), a.score(d), a.diagnostics(d).Residuals};
            expected = {b.predict(X), b.score(X, y), b.diagnostics(X, y).Residuals};
        case "HuberPLS"
            d = regressionData(); X = d.X; y = d.Y;
            template = patworks.regression.HuberPLS(NumComponents=2);
            a = template.fit(d); b = template.fit(X, y);
            actual = {a.predict(d), a.score(d), a.diagnostics(d).Residuals};
            expected = {b.predict(X), b.score(X, y), b.diagnostics(X, y).Residuals};
        case "RobustPLS"
            d = regressionData(); X = d.X; y = d.Y;
            template = patworks.regression.RobustPLS(NumComponents=2);
            a = template.fit(d); b = template.fit(X, y);
            da = a.diagnostics(d); db = b.diagnostics(X, y);
            actual = {a.predict(d), a.score(d), da.Predictions, da.OrthogonalDistance};
            expected = {b.predict(X), b.score(X, y), db.Predictions, db.OrthogonalDistance};
        case "PredictorEnvelope"
            d = regressionData(); X = d.X; y = d.Y;
            template = patworks.regression.PredictorEnvelope(Dimension=1);
            actual = {template.fit(d).predict(d)};
            expected = {template.fit(X, y).predict(X)};
        case "SBC"
            d = regressionData(); X = d.X; y = d.Y; p = d.NumVariables;
            t = (1:10).';
            noise = patworks.SpectralData(0.02 * sin(0.37 * t * (1:p) + t), Axis=d.Axis, ...
                AxisUnits=d.AxisUnits);
            template = patworks.regression.SBC(AnalyteSpectrum=exp(-((1:p) - 4).^2 / 4), ...
                Regularization=1e-2, NJobs=1);
            a = template.fit(noise); b = template.fit(noise.X);
            actual = {a.predict(d), a.score(d), a.diagnostics(d).Residuals};
            expected = {b.predict(X), b.score(X, y), b.diagnostics(X, y).Residuals};
        case "CLS"
            d = mixtureData(); X = d.X; C = d.Y;
            a = patworks.regression.CLS().fit(d); b = patworks.regression.CLS().fit(X, C);
            actual = {a.predict(d), a.score(d), a.diagnostics(d).ConcentrationResiduals};
            expected = {b.predict(X), b.score(X, C), b.diagnostics(X, C).ConcentrationResiduals};
        case "DomainInvariantPLS"
            d = regressionData(); X = d.X; y = d.Y;
            Xt = 1.05 * X + 0.1;
            target = patworks.SpectralData(Xt, Axis=d.Axis, AxisUnits=d.AxisUnits);
            template = patworks.regression.DomainInvariantPLS(NumComponents=2);
            a = template.fit(d, [], target); b = template.fit(X, y, Xt);
            actual = {a.predict(target), a.predict(d, Domain="source"), ...
                a.diagnostics(d, Domain="source").Residuals};
            expected = {b.predict(Xt), b.predict(X, Domain="source"), ...
                b.diagnostics(X, y, Domain="source").Residuals};
        case "SPORT"
            d = regressionData(); X = d.X; y = d.Y;
            template = patworks.regression.SPORT({[]}, NumComponents=2);
            a = template.fit(d); b = template.fit(X, y);
            actual = {a.predict(d), a.score(d), a.diagnostics(d).Residuals};
            expected = {b.predict(X), b.score(X, y), b.diagnostics(X, y).Residuals};
        case "SplitConformalRegressor"
            d = regressionData(); X = d.X; y = d.Y;
            template = patworks.regression.SplitConformalRegressor( ...
                patworks.regression.PLS(NumComponents=2), Coverage=0.8, Seed=33);
            a = template.fit(d); b = template.fit(X, y);
            [la, ua] = a.predictInterval(d); [lb, ub] = b.predictInterval(X);
            actual = {a.predict(d), la, ua, a.score(d)};
            expected = {b.predict(X), lb, ub, b.score(X, y)};
        case "PredictionEnsemble"
            d = regressionData(); X = d.X; y = d.Y;
            template = patworks.regression.PredictionEnsemble({ ...
                patworks.regression.PLS(NumComponents=1), patworks.regression.PLS(NumComponents=2)});
            a = template.fit(d); b = template.fit(X, y);
            actual = {a.predict(d), a.predictMembers(d), a.score(d)};
            expected = {b.predict(X), b.predictMembers(X), b.score(X, y)};
        case "BiasCorrectedRegressor"
            d = regressionData(); X = d.X; y = d.Y;
            base = patworks.regression.PLS(NumComponents=2).fit(X(1:12, :), y(1:12));
            template = patworks.regression.BiasCorrectedRegressor(base);
            reference = d.rows(13:20);
            a = template.fit(reference); b = template.fit(reference.X, reference.Y);
            actual = {a.predict(d), a.score(d), a.diagnostics(d).Residuals};
            expected = {b.predict(X), b.score(X, y), b.diagnostics(X, y).Residuals};
        case "ConsistencyRegressor"
            d = regressionData(); X = d.X; y = d.Y;
            fitted = patworks.regression.ConsistencyRegressor(Regularization=0.001, ...
                ConsistencyWeight=0).fitPaired(X, X, y);
            actual = {fitted.predict(d)};
            expected = {fitted.predict(X)};
        case "CooksDistance"
            d = regressionData(); X = d.X; y = d.Y;
            base = patworks.regression.PLS(NumComponents=2).fit(X, y);
            template = patworks.outliers.CooksDistance(base, NJobs=1);
            a = template.fit(d); b = template.fit(X, y);
            actual = {a.Statistics.CooksDistance, a.predict(d), a.predictResiduals(d), ...
                template.fitPredict(d)};
            expected = {b.Statistics.CooksDistance, b.predict(X, y), b.predictResiduals(X, y), ...
                template.fitPredict(X, y)};
        case "QResiduals"
            d = regressionData(); X = d.X;
            pca = patworks.decomposition.PCA(NumComponents=2).fit(X);
            template = patworks.outliers.QResiduals(pca);
            a = template.fit(d); b = template.fit(X);
            actual = {a.predict(d), a.predictResiduals(d), template.fitPredict(d)};
            expected = {b.predict(X), b.predictResiduals(X), template.fitPredict(X)};
        case "StudentizedResiduals"
            d = regressionData(); X = d.X; y = d.Y;
            base = patworks.regression.PLS(NumComponents=2).fit(X, y);
            template = patworks.outliers.StudentizedResiduals(base);
            a = template.fit(d); b = template.fit(X, y);
            actual = {a.predict(d), a.predictResiduals(d)};
            expected = {b.predict(X, y), b.predictResiduals(X, y)};
        case "PLSDA"
            d = classData(); X = d.X; labels = d.classLabels();
            template = patworks.classification.PLSDA(NumComponents=2);
            a = template.fit(d); b = template.fit(X, labels);
            actual = {a.predict(d), a.predictProba(d), a.decisionFunction(d), a.score(d), ...
                a.transform(d), template.fitTransform(d), a.predictClassPath(d)};
            expected = {b.predict(X), b.predictProba(X), b.decisionFunction(X), b.score(X, labels), ...
                b.transform(X), template.fitTransform(X, labels), b.predictClassPath(X)};
        case "SVMDA"
            d = classData(); X = d.X; labels = d.classLabels();
            template = patworks.classification.SVMDA(NJobs=1);
            a = template.fit(d); b = template.fit(X, labels);
            actual = {a.predict(d), a.decisionFunction(d), a.score(d), a.diagnostics(d).Scores};
            expected = {b.predict(X), b.decisionFunction(X), b.score(X, labels), b.diagnostics(X).Scores};
        case "SIMCA"
            d = classData(); X = d.X; labels = d.classLabels();
            template = patworks.classification.SIMCA(NumComponents=2, ...
                PredictionRule="mostprobable", NJobs=1);
            a = template.fit(d); b = template.fit(X, labels);
            actual = {a.predict(d), a.score(d), a.diagnostics(d).QResiduals};
            expected = {b.predict(X), b.score(X, labels), b.diagnostics(X).QResiduals};
        case "RobustPCA"
            d = regressionData(); X = d.X;
            template = patworks.decomposition.RobustPCA(NumComponents=2);
            da = template.fit(d).diagnostics(d); db = template.fit(X).diagnostics(X);
            actual = {da.Scores, da.ScoreDistance, da.OrthogonalDistance};
            expected = {db.Scores, db.ScoreDistance, db.OrthogonalDistance};
        case "RotatedPCA"
            d = regressionData(); X = d.X;
            template = patworks.decomposition.RotatedPCA(NumComponents=2);
            da = template.fit(d).diagnostics(d); db = template.fit(X).diagnostics(X);
            actual = {da.Scores, da.QResiduals, da.HotellingT2};
            expected = {db.Scores, db.QResiduals, db.HotellingT2};
        case "SparsePCA"
            d = regressionData(); X = d.X;
            template = patworks.decomposition.SparsePCA(NumComponents=2);
            da = template.fit(d).diagnostics(d); db = template.fit(X).diagnostics(X);
            actual = {da.Scores, da.QResiduals, da.HotellingT2};
            expected = {db.Scores, db.QResiduals, db.HotellingT2};
        case "RotatedPredictor"
            d = regressionData(); X = d.X; y = d.Y;
            base = patworks.regression.PLS(NumComponents=2).fit(X, y);
            angle = 0.3;
            rotated = patworks.decomposition.RotatedPredictor(base, ...
                [cos(angle) -sin(angle); sin(angle) cos(angle)]);
            [Ta, Ua] = rotated.transform(d); [Tb, Ub] = rotated.transform(X, y);
            actual = {rotated.predict(d), rotated.score(d), Ta, Ua, rotated.diagnostics(d).Scores};
            expected = {rotated.predict(X), rotated.score(X, y), Tb, Ub, rotated.diagnostics(X).Scores};
        case "MCR"
            d = mixtureData(); X = d.X; C = d.Y;
            template = patworks.decomposition.MCR(NumComponents=2);
            a = template.fit(d); b = template.fit(X);
            actual = {a.predict(d), a.score(d)};
            expected = {b.predict(X), b.score(X, C)};
        case "MLPCA"
            d = regressionData(); X = d.X;
            S = 0.05 + 0.01 * abs(X);   % entrywise standard deviations
            template = patworks.multiway.MLPCA(NumComponents=2, NJobs=1);
            a = template.fit(d, StandardDeviations=S); b = template.fit(X, StandardDeviations=S);
            da = a.diagnostics(d, StandardDeviations=S); db = b.diagnostics(X, StandardDeviations=S);
            actual = {a.transform(d, StandardDeviations=S), ...
                template.fitTransform(d, StandardDeviations=S), da.Scores, da.WeightedResiduals};
            expected = {b.transform(X, StandardDeviations=S), ...
                template.fitTransform(X, StandardDeviations=S), db.Scores, db.WeightedResiduals};
        case "NPLS"
            d = regressionData(); X = d.X; y = d.Y;
            template = patworks.multiway.NPLS(NumComponents=2, FeatureShape=[2 4],SampleMode=3);
            a = template.fit(d); b = template.fit(X, y);
            actual = {a.predict(d), a.transform(d), template.fitTransform(d), a.score(d), ...
                a.diagnostics(d).Residuals};
            expected = {b.predict(X), b.transform(X), template.fitTransform(X, y), b.score(X, y), ...
                b.diagnostics(X, y).Residuals};
        case "BatchMonitor"
            d = regressionData(); X = d.X;
            template = patworks.monitoring.BatchMonitor(NumComponents=2);
            ca = template.fit(d).compare(d); cb = template.fit(X).compare(X);
            actual = {ca.Q, ca.T2, ca.PSI, ca.StandardizedMeanShift};
            expected = {cb.Q, cb.T2, cb.PSI, cb.StandardizedMeanShift};
        case "FittedImputer"
            d = missingData(); X = d.X;
            a = patworks.preprocessing.FittedImputer().fit(d);
            b = patworks.preprocessing.FittedImputer().fit(X);
            actual = {a.transform(d).X, patworks.preprocessing.FittedImputer().fitTransform(d).X};
            expected = {b.transform(X), patworks.preprocessing.FittedImputer().fitTransform(X)};
        case "MetadataFunctionTransformer"
            d = regressionData(); X = d.X;
            template = patworks.adaptation.MetadataFunctionTransformer( ...
                Func="addOffset", MetadataFields="offset", Validate=false);
            offset = struct('offset', 2);
            a = template.fit(d); b = template.fit(X);
            actual = {a.transform(d, Metadata=offset).X};
            expected = {b.transform(X, Metadata=offset)};
        case "VSN"
            axis = linspace(-1, 1, 30);
            shape = 1 + 0.8 * exp(-((axis + 0.3) / 0.21).^2) + 0.3 * cos(4 * axis);
            X = (0.8 + 0.05 * (1:8).') * shape;
            d = patworks.SpectralData(X, Axis=axis);
            template = patworks.preprocessing.VSN(NumParameters=1, ResidualTolerance=1e-7, ...
                NumCouples=6, NumIterations=24, Seed=9, NJobs=1);
            actual = {template.fit(d).diagnostics(d)};
            expected = {template.fit(X).diagnostics(X)};
        otherwise
            error('SpectralDataEstimatorsTest:UnknownCase', 'No case named %s.', name);
    end
end

function d = regressionData()
    n = 20; p = 8;
    t = (1:n).'; v = 1:p;
    X = sin(0.37 * t * v / p + 0.2 * v) + 0.3 * cos(0.9 * t + 0.5 * v) + 0.05 * t / n;
    y = X * linspace(1, -0.5, p).' + 0.02 * sin(2.3 * t);
    d = patworks.SpectralData(X, Axis=1100 + 25 * (0:p-1), AxisName="Wavelength", ...
        AxisUnits="nm", Y=y, ResponseNames="API");
end

function d = mixtureData()
    n = 15; p = 8;
    t = (1:n).'; v = 1:p;
    C = [0.2 + 0.6 * t / n, 0.9 - 0.5 * t / n + 0.1 * sin(t)];
    S = [exp(-((v - 3) / 1.5).^2) + 0.05; exp(-((v - 6) / 1.2).^2) + 0.05];
    X = C * S + 0.001 * (1 + cos(t * v));
    d = patworks.SpectralData(X, Axis=1100 + 25 * (0:p-1), AxisUnits="nm", Y=C);
end

function d = classData()
    base = regressionData();
    labels = [ones(10, 1); 2 * ones(10, 1)];
    X = base.X + 0.8 * (labels == 2) * linspace(0, 1, base.NumVariables);
    d = patworks.SpectralData(X, Axis=base.Axis, AxisUnits=base.AxisUnits, ...
        Samples=table(labels, 'VariableNames', {'Class'}), ClassColumn="Class");   % numeric labels: named explicitly
end

function d = missingData()
    base = regressionData();
    X = base.X;
    X(3, 2) = NaN;
    X(7, 5) = NaN;
    d = patworks.SpectralData(X, Axis=base.Axis, AxisUnits=base.AxisUnits);
end
