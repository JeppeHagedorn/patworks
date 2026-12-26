function cases = exportCases()
    %exportCases - Fitted models covering every class patworks.io.exportBundle supports
    %   CASES = testSupport.exportCases() returns a struct array with Name
    %   (a folder name), Model (a fitted model or pipeline), Probes (rows
    %   for the verifiers), Options (a cell of exportBundle name-value
    %   arguments) and Classes (the class of the model and of every
    %   pipeline step). Every exportable class appears at least once:
    %   every fitted preprocessing class, the variable selectors, PLS, PCR,
    %   MLR and PCA with and without calibration diagnostics (T2, Q and
    %   leverage, both limit rules), SVR, nu-SVR, LS-SVM and SVM-DA, a
    %   FeatureSchema with the reorder and strict policies, full
    %   raw-spectrum pipelines and a FeatureSchema-then-FittedImputer
    %   pipeline with NaN in its probes.
    %
    %   The data are synthetic or the public beer data set. The
    %   configurations follow the transfer study of the export review; a
    %   few option variants exercise other branches of the generated code
    %   (padding modes, band areas, log transforms, reference scaling).
    %
    %   See also PortableExportRuntimeTest, ExportCoverageTest
    cases = struct('Name', {}, 'Model', {}, 'Probes', {}, 'Options', {}, 'Classes', {});
    cases = preprocessingCatalogue(cases);
    cases = adaptiveCorrections(cases);
    cases = rawSpectrumPipelines(cases);
    cases = latentModels(cases);
    cases = limitRules(cases);
    cases = supportVectorMachines(cases);
    cases = scaledExactZeros(cases);
    cases = variableSelectors(cases);
    for k = 1:numel(cases)
        model = cases(k).Model;
        classes = string(class(model));
        if isa(model, 'patworks.Pipeline')
            classes = [classes, string(cellfun(@class, model.Steps, 'UniformOutput', false))]; %#ok<AGROW>
        end
        cases(k).Classes = unique(classes);
    end
end

function cases = add(cases, name, model, probes, varargin)
    cases(end + 1) = struct('Name', string(name), 'Model', model, 'Probes', probes, ...
        'Options', {varargin}, 'Classes', strings(1, 0));
end

function cases = preprocessingCatalogue(cases)
    % One fitted step per class, plus option variants, on 65 channels.
    i = (1:36)';
    j = 1:65;
    spectra = .48 + .09*cos(j/6) + .1*sin(i/4).*exp(-((j - 20)/5).^2) + ...
        .08*cos(i/6).*exp(-((j - 46)/7).^2) + .003*cos(i*j/3) + .01*sin(i/9);
    x = spectra(1:30, :);
    probes = spectra(31:end, :);
    probes(end, 20) = .95;
    y = 2 + sin(i(1:30)/4);
    metadata = struct('XExternal', x + .001*sin(i(1:30)*j), ...
        'SampleIDs', repelem((1:10)', 3), 'GroupIDs', repelem((1:10)', 3));
    p = "patworks.preprocessing.";
    steps = {
        "ConstantBaseline",        feval(p + "ConstantBaseline")
        "LinearBaseline",          feval(p + "LinearBaseline")
        "NonNegativeClip",         feval(p + "NonNegativeClip")
        "ClipAbs",                 patworks.preprocessing.NonNegativeClip(Mode="abs")
        "MinMaxScaler",            feval(p + "MinMaxScaler")
        "MinClip",                 patworks.preprocessing.MinMaxScaler(Clip=true)
        "RangeNormalizer",         feval(p + "RangeNormalizer")
        "RangeOffset",             patworks.preprocessing.RangeNormalizer(UseMin=true)
        "VectorNormalizer",        feval(p + "VectorNormalizer")
        "PoissonScaler",           feval(p + "PoissonScaler")
        "PoissonRow",              patworks.preprocessing.PoissonScaler(Dimension="samples")
        "SubsetSNV",               patworks.preprocessing.SubsetSNV(Variables=10:30)
        "CenteredVectorNormalizer", patworks.preprocessing.CenteredVectorNormalizer(Variables=10:30)
        "PQN",                     feval(p + "PQN")
        "RNV",                     patworks.preprocessing.RNV(NJobs=1)
        "PeakNormalizer",          patworks.preprocessing.PeakNormalizer(Point=19)
        "BandNormalizer",          patworks.preprocessing.BandNormalizer(Start=15, End=28)
        "BandArea",                patworks.preprocessing.BandNormalizer(Start=15, End=28, ...
                                       Axis=j, PositionUnits="axis", Aggregation="area", BaselineCorrection=true)
        "OPLEC",                   feval(p + "OPLEC")
        "ReferenceBaseline",       patworks.preprocessing.ReferenceBaseline(Reference=x(1, :))
        "ReferenceScaled",         patworks.preprocessing.ReferenceBaseline(Reference=x(1, :), ScaleReference=true)
        "IntensityConverter",      feval(p + "IntensityConverter")
        "Absorbance",              patworks.preprocessing.IntensityConverter(InputUnit="transmittance", OutputUnit="absorbance")
        "KubelkaMunk",             patworks.preprocessing.IntensityConverter(InputUnit="reflectance", OutputUnit="kubelka_munk")
        "Reflectance",             patworks.preprocessing.IntensityConverter(InputUnit="kubelka_munk", OutputUnit="reflectance")
        "MedianFilter",            patworks.preprocessing.MedianFilter(Window=5, PaddingMode="reflect", NJobs=1)
        "HampelFilter",            feval(p + "HampelFilter")
        "TopHatBaseline",          feval(p + "TopHatBaseline")
        "SoftTopHat",              patworks.preprocessing.TopHatBaseline(SmoothBaseline=true)
        "SNIPBaseline",            feval(p + "SNIPBaseline")
        "SNIPLog",                 patworks.preprocessing.SNIPBaseline(Transform="lls", Decreasing=true)
        "RubberbandBaseline",      patworks.preprocessing.RubberbandBaseline(NJobs=1)
        "EPO",                     feval(p + "EPO")
        "DirectOrthogonalization", feval(p + "DirectOrthogonalization")
        "OPLSFilter",              feval(p + "OPLSFilter")
        "OSC",                     patworks.preprocessing.OSC(NumComponents=1, Method="fearn")
        "GLSW",                    feval(p + "GLSW")
        "VSN",                     patworks.preprocessing.VSN(NumCouples=50, NumIterations=50, NJobs=1)
        "ModifiedSincFilter",      feval(p + "ModifiedSincFilter")
        "HighPassSinc",            patworks.preprocessing.ModifiedSincFilter(PaddingMode="mirror")
        "GaussianSmoother",        feval(p + "GaussianSmoother")
        "LOWESSSmoother",          feval(p + "LOWESSSmoother")
        "SplineBaseline",          patworks.preprocessing.SplineBaseline(Indices=[1 10 31 52 65])
        "PolynomialBaseline",      patworks.preprocessing.PolynomialBaseline(Order=3)
        "WhittakerFilter",         feval(p + "WhittakerFilter")
        "PSplineSmoother",         patworks.preprocessing.PSplineSmoother(NumKnots=15, Lambda=5)
        "BlockScaler",             patworks.preprocessing.BlockScaler(VariableGroups=ceil(j/13))
        "MeanCenter",              feval(p + "MeanCenter")
        "StandardScaler",          feval(p + "StandardScaler")
        "GroupCenter",             patworks.preprocessing.GroupCenter(Mode="centroid", MetadataField="GroupIDs")
        "FeatureModeScaler",       patworks.preprocessing.FeatureModeScaler(FeatureShape=[5 13], Mode=1)
        "FittedImputer",           feval(p + "FittedImputer")};
    shifted = ["ClipAbs" "NonNegativeClip" "ConstantBaseline" "LinearBaseline"];
    for k = 1:size(steps, 1)
        name = steps{k, 1};
        fitted = fit(steps{k, 2}, x, y, Metadata=metadata);
        rows = probes;
        if any(name == shifted)
            rows = probes - .45;   % rows with negative values for the clipping and baselines
        end
        cases = add(cases, name, fitted, rows, 'ModelID', "catalogue-" + name);
    end
end

function cases = adaptiveCorrections(cases)
    % Adaptive baselines, EISC, wavelets, polynomial and background fits,
    % optional-solver BEADS and physical band features on 71 channels.
    i = (1:12)';
    t = linspace(-1, 1, 71);
    x = 1 + t/20 + .07*sin(3*i).*cos(5*t) + .002*cos(i*(1:71)) ...
        + .7*exp(-95*(t - .3).^2) + .9*exp(-47*(t + .5).^2);
    z = x(6:12, :) + .015;
    band = exp(-95*(t - .3).^2);
    steps = {
        "AsLS",            patworks.preprocessing.AsLS(NJobs=1)
        "AirPLS",          patworks.preprocessing.AirPLS(NJobs=1)
        "ArPLS",           patworks.preprocessing.ArPLS(NJobs=1)
        "EISC",            patworks.preprocessing.EISC(ConstituentSpectra=band)
        "WaveletDenoiser", patworks.preprocessing.WaveletDenoiser()
        "WaveletPeriodic", patworks.preprocessing.WaveletDenoiser(Wavelet="db4", Extension="periodic", ...
                               Level=3, ThresholdRule="hard", Threshold="visu", NoiseEstimate="level")
        "IModPoly",        patworks.preprocessing.IModPolyBaseline()
        "BackgroundFit",   patworks.preprocessing.BackgroundFit(Background=band)
        "BackgroundOnly",  patworks.preprocessing.BackgroundFit(Background=band, Baseline="none", NonNegativeScale=false)
        "BEADSpcg",        patworks.preprocessing.BEADS(Solver="pcg", FilterOrder=2, Cutoff=.045, ...
                               MaxIterations=10, Padding=5, Output="denoised")};
    for k = 1:size(steps, 1)
        cases = add(cases, steps{k, 1}, fit(steps{k, 2}, x), z, 'ModelID', steps{k, 1});
    end
    % Spectra in counts: several solves of every row miss the 1e-9 relative
    % limit and pass at the rounding level of the system. Rounding then
    % separates the languages by about 1e-5 (up to 2e4 counts), so AbsTol is
    % 1e-8 times the largest value, as the help of BEADS advises.
    counts = 1e4;
    beads = patworks.preprocessing.BEADS(Solver="pcg", FilterOrder=2, Cutoff=.045, ...
        MaxIterations=10, Padding=5, Output="denoised", Lambdas=counts*[.04 .4 .32]);
    cases = add(cases, "BEADScounts", fit(beads, counts*x), counts*z, ...
        'ModelID', "BEADScounts", 'AbsTol', 1e-8*max(abs(counts*z), [], 'all'));
    m = struct("XAxis", 970:-1:900, "XAxisUnits", "nm");
    bands = fit(patworks.Pipeline({patworks.io.FeatureSchema(Alignment="reorder"), ...
        patworks.preprocessing.SpectralBandFeatures(Bands=[913.5 934.1; 939.5 963])}), x, [], Metadata=m);
    cases = add(cases, "BandFeatures", bands, z, 'Metadata', m, 'ModelID', "bands");
end

function cases = rawSpectrumPipelines(cases)
    % Raw spectra through identity checks, scatter correction, filters,
    % selection and a latent model, with calibration diagnostics.
    i = (1:60)';
    t = linspace(-1, 1, 71);
    X = 2 + cos(5*t) + sin(i/6).*exp(-10*(t - .3).^2) + cos(i/4).*exp(-12*(t + .5).^2) ...
        + 0.01*cos(i*(1:71));
    Y = [sin(i/6), cos(i/4)];
    cal = X(1:50, :);
    y = Y(1:50, :);
    test = X(51:end, :);
    test(9, 8) = test(9, 8) + 1;                           % a local spike (Q)
    test(10, :) = 2 + cos(5*t) + 6*exp(-10*(t - .3).^2);   % an extrapolation (T2, leverage)
    meta = struct('XAxis', 900:970, 'XAxisUnits', "nm", 'FeatureNames', "nm_" + (900:970));
    identify = patworks.io.FeatureSchema(Alignment="reorder");
    pls = patworks.regression.PLS(NumComponents=2, Scale=true);
    sg = patworks.preprocessing.SavGol(Window=9, PolyOrder=3, Derivative=1, PaddingMode="interp");
    select = patworks.preprocessing.RangeSelector(Ranges=[900 927; 940 970]);
    fitPipe = @(steps) fit(patworks.Pipeline(steps), cal, y, Metadata=meta);
    diagnostics = {'Metadata', meta, 'CalibrationX', cal, 'CalibrationMetadata', meta};

    raw = fitPipe({identify, patworks.preprocessing.MSC(), sg, select, pls});
    cases = add(cases, "RawPLS", raw, test, diagnostics{:}, 'ModelID', "raw");
    flipped = meta;
    flipped.FeatureNames = fliplr(meta.FeatureNames);
    flipped.XAxis = fliplr(meta.XAxis);
    cases = add(cases, "RawPLSReversedInput", raw, fliplr(test), 'Metadata', flipped, ...
        'CalibrationX', cal, 'CalibrationMetadata', meta, 'ModelID', "raw-reversed");

    w = linspace(.3, 1, 71);
    w(4:6) = 0;
    msc = patworks.preprocessing.MSC(Method="median", Weights=w);
    emsc = patworks.preprocessing.EMSC(Order=2, Weights=w);
    idx = patworks.preprocessing.IndexSelector(Features=[1:3:65, 67:71]);
    m = fitPipe({identify, idx, patworks.preprocessing.SNV(), ...
        patworks.preprocessing.NorrisWilliamsDerivative(Window=5, GapSize=5, Derivative=2), ...
        patworks.regression.PCR(NumComponents=3)});
    cases = add(cases, "SelectedPCR", m, test, diagnostics{:}, 'ModelID', "selected-pcr");
    m = fitPipe({identify, emsc, patworks.preprocessing.SavGol(Window=8, PolyOrder=3, Derivative=2), ...
        patworks.preprocessing.StandardScaler(), pls});
    cases = add(cases, "ExtendedPLS", m, test, diagnostics{:}, 'ModelID', "extended");
    m = fitPipe({identify, msc, patworks.preprocessing.MeanFilter(Window=4), ...
        patworks.preprocessing.SIMCADerivative(Window=9), pls});
    cases = add(cases, "CroppedPLS", m, test, diagnostics{:}, 'ModelID', "cropped");

    variants = {"WeightedMSC", msc; "WeightedEMSC", emsc; "IndexSelector", idx; ...
        "SIMCADerivative", patworks.preprocessing.SIMCADerivative(Window=6); ...
        "ParetoScaler", patworks.preprocessing.ParetoScaler(); ...
        "VastScaler", patworks.preprocessing.VastScaler(); ...
        "SNV", patworks.preprocessing.SNV()};
    for k = 1:size(variants, 1)
        fitted = fit(variants{k, 2}, cal);
        cases = add(cases, variants{k, 1}, fitted, test, 'ModelID', "stage-" + variants{k, 1});
    end

    % Channel-edge impulses expose reversed kernels and wrong padding.
    impulses = [eye(71); ones(1, 71); t; t.^2; test(1:2, :)];
    filters = {"SavGolNearest", patworks.preprocessing.SavGol(Window=9, PolyOrder=3, PaddingMode="nearest"); ...
        "SavGolWrap2", patworks.preprocessing.SavGol(Window=9, PolyOrder=3, Derivative=2, PaddingMode="wrap"); ...
        "NorrisWilliamsMirror", patworks.preprocessing.NorrisWilliamsDerivative(Window=4, GapSize=5, ...
            Derivative=1, PaddingMode="mirror"); ...
        "MeanFilterConstant", patworks.preprocessing.MeanFilter(Window=4, PaddingMode="constant")};
    for k = 1:size(filters, 1)
        cases = add(cases, filters{k, 1}, fit(filters{k, 2}, cal), impulses, 'ModelID', filters{k, 1});
    end

    % Gaps in the training rows and in the probes: the imputer after the
    % schema fills them, so the generated input guard admits NaN only here.
    gappedCal = cal;
    gappedCal([7 63 140 333 1210 2004 3020]) = NaN;
    gappedTest = test;
    gappedTest(1, 5) = NaN;
    gappedTest(3, [20 21 22]) = NaN;
    gappedTest(10, 71) = NaN;
    imputed = fit(patworks.Pipeline({identify, ...
        patworks.preprocessing.FittedImputer(Strategy="median"), patworks.preprocessing.SNV(), pls}), ...
        gappedCal, y, Metadata=meta);
    cases = add(cases, "GappedImputerPLS", imputed, gappedTest, 'Metadata', meta, ...
        'CalibrationX', gappedCal, 'CalibrationMetadata', meta, 'ModelID', "gapped-imputer");

    scores = fit(patworks.Pipeline({sg, patworks.decomposition.PCA(NumComponents=3, Whiten=true)}), cal);
    cases = add(cases, "ScoresPCA", scores, test, 'CalibrationX', cal, 'ModelID', "raw-pca");
    zero = fit(patworks.regression.PCR(NumComponents=3, FitIntercept=false), cal, y);
    cases = add(cases, "PCRZeroIntercept", zero, test, 'CalibrationX', cal, ...
        'LimitMethod', "percentile", 'ModelID', "zero-origin");   % no parametric limits without an intercept
end

function cases = latentModels(cases)
    % Closed-form latent geometry, the public beer data, MLR and a strict
    % schema whose header checks expect rejections.
    a = [3 0 0; -3 0 0; 0 2 0; 0 -2 0; 0 0 .25; 0 0 -.25; 1 0 0; -1 0 0];
    query = [0 0 0; 10 0 0; 0 0 5; 10 0 5];
    m = fit(patworks.decomposition.PCA(NumComponents=2, Whiten=true), a);
    cases = add(cases, "AxesPCA", m, query, 'CalibrationX', a, 'ModelID', "analytical");

    selected = fit(patworks.Pipeline({patworks.preprocessing.RangeSelector(Start=1, End=2), ...
        patworks.regression.PLS(NumComponents=1)}), a, a(:, 1));
    cases = add(cases, "SelectedPLS", selected, query, 'ModelID', "selected");   % selection, no other raw step

    d = patworks.datasets.load("beer");
    train = d.role("calibration");
    holdout = d.role("test");
    beer = fit(patworks.Pipeline({patworks.preprocessing.MSC(), ...
        patworks.preprocessing.SavGol(Window=11, PolyOrder=3, Derivative=1, PaddingMode="mirror"), ...
        patworks.regression.PLS(NumComponents=3)}), train.X, train.Y);
    cases = add(cases, "BeerPLS", beer, holdout.X, 'CalibrationX', train.X, 'ModelID', "beer");

    k = (1:24)';
    x = sin(k*(1:4)/5) + cos(k/7);
    mlr = fit(patworks.regression.MLR(), x, [k/13, sin(k/5)]);
    cases = add(cases, "MLR", mlr, x(1:3, :) + .1, 'ModelID', "mlr");
    meta = struct('XAxis', 1:4);
    strict = fit(patworks.Pipeline({patworks.io.FeatureSchema(Alignment="strict"), ...
        patworks.regression.PLS(NumComponents=2)}), x, [k/13, sin(k/5)], Metadata=meta);
    cases = add(cases, "StrictSchemaPLS", strict, x(1:3, :) - .2, 'Metadata', meta, 'ModelID', "strict");
end

function cases = limitRules(cases)
    % Each latent model with both T2 and Q limit rules. The first two
    % probes lie between the limits of the rules, which judge them
    % differently (PortableExportRuntimeTest, ExportLimitTest).
    for kind = ["pls" "pcr" "pca"]
        [model, X, ~, probes] = testSupport.limitRuleExample(kind);
        for method = ["percentile" "parametric"]
            cases = add(cases, "Limits_" + kind + "_" + method, model, probes, ...
                'CalibrationX', X, 'LimitMethod', method, 'ModelID', "limits-" + kind);
        end
    end

    % Parametric limits behind an identity check, an imputer and SNV.
    d = patworks.datasets.load("beer");
    train = d.role("calibration");
    X = train.X;
    X(1:6:end, 101:108) = NaN;
    probes = d.role("test").X;
    probes(1, 101:108) = NaN;
    meta = struct('XAxis', train.Axis, 'XAxisUnits', train.AxisUnits);
    model = fit(patworks.Pipeline({patworks.io.FeatureSchema(), ...
        patworks.preprocessing.FittedImputer(Strategy="mean"), patworks.preprocessing.SNV(), ...
        patworks.regression.PLS(NumComponents=3)}), X, train.Y, Metadata=meta);
    cases = add(cases, "LimitsGappedPLS", model, probes, 'Metadata', meta, 'CalibrationX', X, ...
        'CalibrationMetadata', meta, 'LimitMethod', "parametric", 'ModelID', "limits-gapped");
end

function cases = supportVectorMachines(cases)
    % Each machine after a schema and SNV, with the kernels that store
    % training rows (opted in with AllowTrainingData) and linear weights.
    i = (1:42)';
    x = .4 + .1*sin(i/8).*(1:8) + .4*cos(i/3).*(.1:.1:.8) + .07*sin(i*(1:8));
    y = [sin(i/8) cos(i/3)];
    labels = ["alpha", "β", "gamma"];
    group = labels(mod(floor((i - 1)/14), 3) + 1).';
    test = x(3:6:42, :) + .015;
    meta = struct('XAxis', 101:108, 'XAxisUnits', "nm");
    machines = {
        "SVRrbf",          patworks.regression.SVR(Kernel="rbf", KernelScale=4, NJobs=1),                 y
        "NuSVRpolynomial", patworks.regression.SVR(Kernel="polynomial", KernelScale=4, Coef0=.1, ...
                               Degree=2, Type="nu", NJobs=1),                                              y
        "LSSVMsigmoid",    patworks.regression.LSSVM(Kernel="sigmoid", KernelScale=4, Coef0=.1),           y
        "LSSVMlinear",     patworks.regression.LSSVM(Kernel="linear"),                                     y
        "SVMDArbf",        patworks.classification.SVMDA(Kernel="rbf", KernelScale=4, NJobs=1),            group
        "SVMDAlinear",     patworks.classification.SVMDA(Kernel="linear", NJobs=1),                        group};
    for k = 1:size(machines, 1)
        fitted = fit(patworks.Pipeline({patworks.io.FeatureSchema(Alignment="reorder"), ...
            patworks.preprocessing.SNV(), machines{k, 2}}), x, machines{k, 3}, Metadata=meta);
        cases = add(cases, machines{k, 1}, fitted, test, 'Metadata', meta, ...
            'AllowTrainingData', true, 'ModelID', machines{k, 1});
    end
end

function cases = scaledExactZeros(cases)
    % Channels that a derivative or a baseline makes zero for every
    % spectrum, followed by a machine that divides each channel by its SD.
    % Left as rounding noise (SD 1e-17) they became predictors, and
    % MATLAB, Python and Java each amplified their own noise.
    i = (1:60)';
    t = linspace(-1, 1, 71);
    x = 2 + cos(5*t) + sin(i/6).*exp(-10*(t - .3).^2) + cos(i/4).*exp(-12*(t + .5).^2) ...
        + 0.01*cos(i*(1:71));
    y = sin(i(1:50)/6);
    levels = ["low"; "high"];
    group = levels(1 + (y > 0));
    sg = @(mode) patworks.preprocessing.SavGol(Window=9, PolyOrder=3, Derivative=1, PaddingMode=mode);
    pipes = {
        "MirrorDerivativeLSSVM", {sg("mirror"), patworks.regression.LSSVM(Kernel="linear")},               y
        "MirrorGapLSSVMrbf",     {patworks.preprocessing.NorrisWilliamsDerivative(Window=5, GapSize=5, ...
                                     PaddingMode="mirror"), patworks.regression.LSSVM(Kernel="rbf", KernelScale=4)}, y
        "LinearBaselineSVMDA",   {sg("nearest"), patworks.preprocessing.LinearBaseline(), ...
                                     patworks.classification.SVMDA(Kernel="linear", NJobs=1)},              group};
    for k = 1:size(pipes, 1)
        fitted = fit(patworks.Pipeline(pipes{k, 2}), x(1:50, :), pipes{k, 3});
        cases = add(cases, pipes{k, 1}, fitted, x(51:end, :), 'AllowTrainingData', true, 'ModelID', pipes{k, 1});
    end
end

function cases = variableSelectors(cases)
    % Every fitted wavelength selector on the public beer data.
    d = patworks.datasets.load("beer");
    cal = d.role("calibration");
    probes = d.role("test").X(1:3, :);
    model = fit(patworks.regression.PLS(NumComponents=3), cal);
    selectors = {
        "IntervalPLSSelector",  patworks.featureSelection.IntervalPLSSelector(Strategy="forward", ...
                                    Width=100, MaxIntervals=2, Components=1:4)
        "CARSSelector",         patworks.featureSelection.CARSSelector(NumIterations=20)
        "SPASelector",          patworks.featureSelection.SPASelector(NumVariables=8)
        "SRSelector",           patworks.featureSelection.SRSelector(model, Threshold=2)
        "MCUVESelector",        patworks.featureSelection.MCUVESelector(TopK=40, NumResamples=50)
        "FoldPLSSelector",      patworks.featureSelection.FoldPLSSelector( ...
                                    SupportModel=patworks.regression.PLS(NumComponents=3))
        "RecursivePLSSelector", patworks.featureSelection.RecursivePLSSelector(MaxIterations=4)
        "CovSelSelector",       patworks.featureSelection.CovSelSelector(TopK=10)
        "VIPSelector",          patworks.featureSelection.VIPSelector(model)};
    for k = 1:size(selectors, 1)
        cases = add(cases, selectors{k, 1}, fit(selectors{k, 2}, cal), probes, ...
            'ModelID', selectors{k, 1});
    end
end
