function ctx = optionContractContext()
    %optionContractContext - Small fitted inputs for the generated option checks
    %   CTX = testSupport.optionContractContext() returns a struct of tiny
    %   data sets, fitted models and results. The positional arguments in
    %   tests/fixtures/minimal_calls.json are MATLAB expressions in CTX
    %   (for example "ctx.pls", "ctx.X"). Uses a local random stream; the
    %   global stream is untouched. OptionContractTest adds two open windows,
    %   ctx.experiment and ctx.surface, for the methods of the DOE windows.
    %
    %   See also OptionContractTest, testSupport.optionContractCases
    stream = RandStream('mt19937ar', 'Seed', 4021);
    n = 24;
    p = 40;
    wavenumbers = linspace(1000, 1390, p);
    bands = [exp(-((wavenumbers - 1100) / 40).^2); exp(-((wavenumbers - 1250) / 60).^2); ...
        exp(-((wavenumbers - 1330) / 30).^2)];
    concentrations = 0.2 + rand(stream, n, 3);
    X = concentrations * bands + 0.01 * randn(stream, n, p);
    y = concentrations(:, 1);

    ctx = struct();
    ctx.X = X;
    ctx.y = y;
    ctx.Axis = wavenumbers;
    ctx.pure = bands;
    ctx.mixtures = concentrations(1:6, :) ./ sum(concentrations(1:6, :), 2) * bands;
    ctx.plsTemplate = patworks.regression.PLS(NumComponents=2);
    ctx.pcaTemplate = patworks.decomposition.PCA(NumComponents=2);
    ctx.pls = fit(ctx.plsTemplate, X, y);
    ctx.pca = fit(ctx.pcaTemplate, X);
    ctx.yhat = predict(ctx.pls, X);
    ctx.scores = transform(ctx.pca, X);
    ctx.snvPipe = fit(patworks.Pipeline({patworks.preprocessing.SNV()}), X);
    ctx.plsPipe = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.regression.PLS(NumComponents=2)}), X, y);
    ctx.cal = patworks.SpectralData(X, Axis=wavenumbers, Y=y);
    ctx.splits = patworks.modelSelection.makeSplits(n, NumFolds=4);
    ctx.plsFactory = @(candidate) patworks.regression.PLS(NumComponents=candidate.N);
    ctx.candidates = struct('N', {1, 2});
    ctx.grid = patworks.modelSelection.gridSearch(ctx.plsFactory, ctx.candidates, X, y, ...
        Splits=ctx.splits, NJobs=1);
    ctx.path = patworks.modelSelection.plsPathSearch(@(~) [], struct('ID', 1), [1 2], X, y, ...
        Splits=ctx.splits, NJobs=1);
    ctx.screen = patworks.modelSelection.screenPLS({{[], patworks.preprocessing.SNV()}}, ...
        [1 2], X, y, Splits=ctx.splits, NJobs=1);
    ctx.cvA = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=1), X, y, ...
        Splits=ctx.splits, NJobs=1);
    ctx.cvB = patworks.modelSelection.crossValidate(patworks.regression.PLS(NumComponents=2), X, y, ...
        Splits=ctx.splits, NJobs=1);
    ctx.gp = fit(patworks.regression.GaussianProcess(Optimize=false), ctx.scores, y);
    ctx.boot = patworks.modelSelection.bootstrapPLS(ctx.plsTemplate, X, y, ...
        NumBootstraps=50, NJobs=1, Seed=3);
    ctx.pdp = patworks.explain.partialDependence(@(Z) sum(Z, 2), X, Feature=1);

    iris = patworks.datasets.load("iris");
    ctx.iris = rows(iris, 1:3:150);
    samples = ctx.iris.Samples;
    ctx.irisClasses = samples.Class;
    ctx.plsda = fit(patworks.classification.PLSDA(NumComponents=2), ctx.iris.X, ctx.irisClasses);
    ctx.svmProba = fit(patworks.classification.SVMDA(Probability=true), ctx.iris.X, ctx.irisClasses);
end
