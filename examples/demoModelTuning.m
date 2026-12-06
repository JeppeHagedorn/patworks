function result = demoModelTuning(options)
    %demoModelTuning - Tune SVM-DA and PLS-DA on synthetic classes and read the landscape
    %   RESULT = demoModelTuning tunes an RBF SVM-DA over kernel scale and box
    %   constraint, tunes PLS-DA preprocessing and latent variables, and
    %   estimates the tuned SVM honestly with nested cross-validation before
    %   one look at a held-out test set. The three classes differ by small
    %   overlapping bands under multiplicative scatter.
    %
    %   RESULT = demoModelTuning(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.modelSelection.gridSearch, patworks.modelSelection.nestedValidate,
    %       patworks.plot.tuning, patworks.plot.candidates, patworks.plot.confusion
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    data = threeClassSpectra();
    cal = data.role("calibration");
    test = data.role("test");
    folds = patworks.modelSelection.makeSplits(cal.NumSamples, Method="stratified", ...
        Labels=cal.Samples.Class, NumFolds=3, Seed=2312);

    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Tune the SVM and read its landscape", ...
        "Every cell is the cross-validated balanced accuracy of one kernel scale and box constraint. Is the chosen cell on a plateau or an isolated peak, and does the best region touch the edge of the grid?");
    % @demo 1
    svmFactory = @(p) patworks.Pipeline({patworks.preprocessing.SNV(), ...
        patworks.classification.SVMDA(Kernel="rbf", KernelScale=p.KernelScale, ...
        BoxConstraint=p.BoxConstraint, NJobs=1)});
    svmGrid = patworks.modelSelection.parameterGrid(struct( ...
        'KernelScale', [1 10 100 1000], 'BoxConstraint', [0.1 1 10 100]));
    svmSearch = patworks.modelSelection.gridSearch(svmFactory, svmGrid, cal.X, cal.Samples.Class, ...
        Splits=folds, Scoring="balancedAccuracy", NJobs=1);
    tuningPlot = patworks.plot.tuning(svmSearch, Title="SVM-DA: kernel scale and box constraint", ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,tuningPlot.Figure);
    tied = nnz(svmSearch.Results.SelectionScore==svmSearch.BestScore);
    demoSupport.observe(options.PauseBetweenSteps, table(svmSearch.BestParameters.KernelScale, ...
        svmSearch.BestParameters.BoxConstraint,svmSearch.BestScore,tied, ...
        'VariableNames',["KernelScale","BoxConstraint","CVBalancedAccuracy","TiedSettings"]));

    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Tune PLS-DA preprocessing and latent variables", ...
        "One curve per preprocessing recipe against the number of latent variables. Higher balanced accuracy is better; the thick curve is the chosen recipe and the ringed point its number of latent variables.");
    % @demo 2
    recipes = struct('Name', {"Mean centre", "SNV", "SG11 d1 + SNV"});
    plsdaSearch = patworks.modelSelection.plsdaPathSearch(@recipeSteps, recipes, 1:6, ...
        cal.X, cal.Samples.Class, Splits=folds, ModelOptions=struct('Scale', false), NJobs=1);
    candidatesPlot = patworks.plot.candidates(plsdaSearch, Labels=[recipes.Name], ...
        Title="PLS-DA: preprocessing and latent variables", Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,candidatesPlot.Figure);

    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Estimate the tuned SVM honestly, then test once", ...
        "The best grid score is the maximum of 16 noisy estimates. Nested cross-validation reruns the whole grid search inside each outer fold; the test set is scored only at the end.");
    % @demo 3
    tuneSVM = @(X, y, inner, ~) patworks.modelSelection.gridSearch(svmFactory, svmGrid, X, y, ...
        Splits=inner, Scoring="balancedAccuracy", NJobs=1);
    nested = patworks.modelSelection.nestedValidate(tuneSVM, cal.X, cal.Samples.Class, ...
        OuterSplits=folds, InnerDesign=struct('Method', "stratified", 'Labels', cal.Samples.Class), ...
        NumInnerFolds=3, Scoring="balancedAccuracy", Seed=2313, NJobs=1);
    confusionPlot = patworks.plot.confusion(svmSearch.BestEstimator, test, ...
        Title="Tuned SVM-DA on the test spectra", Visible=options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,confusionPlot.Figure);
    classes = unique(data.Samples.Class);
    testBalanced = patworks.metrics.balancedAccuracy(test.Samples.Class, ...
        predict(svmSearch.BestEstimator,test.X),ClassOrder=classes);
    metrics = struct('CalibrationRows',cal.NumSamples,'TestRows',test.NumSamples, ...
        'GridCandidates',numel(svmGrid),'TiedSettings',tied, ...
        'KernelScale',svmSearch.BestParameters.KernelScale, ...
        'BoxConstraint',svmSearch.BestParameters.BoxConstraint, ...
        'SVMBestCV',svmSearch.BestScore,'SVMNested',nested.Score,'SVMTest',testBalanced, ...
        'PLSDARecipe',recipes(plsdaSearch.BestPreprocessingIndex).Name, ...
        'PLSDANumComponents',plsdaSearch.BestNumComponents,'PLSDABestCV',plsdaSearch.BestScore);
    demoSupport.observe(options.PauseBetweenSteps, table(svmSearch.BestScore,nested.Score,testBalanced, ...
        'VariableNames',["BestGridCV","NestedCV","Test"]));
    figures = [tuningPlot.Figure candidatesPlot.Figure confusionPlot.Figure];
    result = demoSupport.result(mfilename,figures,metrics, ...
        'Synthetic classes with known bands. The best grid score is optimistic; report the nested estimate, and the test set once.');
    result.SVMSearch = svmSearch;
    result.PLSDASearch = plsdaSearch;
    result.Nested = nested;
end

function steps = recipeSteps(recipe)
    % Preprocessing of one PLS-DA candidate, by name.
    switch recipe.Name
        case "Mean centre"
            steps = patworks.preprocessing.MeanCenter();
        case "SNV"
            steps = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.MeanCenter()});
        otherwise
            steps = patworks.Pipeline({patworks.preprocessing.SNV(), ...
                patworks.preprocessing.SavGol(Window=11, PolyOrder=2, Derivative=1), ...
                patworks.preprocessing.MeanCenter()});
    end
end

function data = threeClassSpectra()
    % 60 synthetic NIR-like spectra in three classes; every fourth spectrum of a class is test.
    stream = RandStream('mt19937ar', 'Seed', 2311);
    wavelength = linspace(1000, 1700, 140);
    band = @(centre, width) exp(-((wavelength - centre) / width).^2);
    background = band(1200, 70) + 0.7 * band(1450, 90);
    signatures = [0.06 * band(1320, 25); 0.06 * band(1345, 25); 0.05 * band(1560, 30)];
    perClass = 20;
    labels = repelem(["A"; "B"; "C"], perClass);
    code = repelem((1:3).', perClass);
    amount = 0.6 + 0.8 * rand(stream, 3 * perClass, 1);
    gain = 0.8 + 0.4 * rand(stream, 3 * perClass, 1);
    offset = 0.05 * randn(stream, 3 * perClass, 1);
    X = gain .* (background + amount .* signatures(code, :)) + offset ...
        + 0.004 * randn(stream, 3 * perClass, numel(wavelength));
    role = repmat("calibration", 3 * perClass, 1);
    role(mod((1:3 * perClass).', 4) == 0) = "test";
    data = patworks.SpectralData(X, Axis=wavelength, AxisName="Wavelength", AxisUnits="nm", ...
        Samples=table(role, labels, 'VariableNames', {'Role', 'Class'}), Name="synthetic classes");
end
