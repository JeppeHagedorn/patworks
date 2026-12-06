function result = demoExplainAndEmbed(options)
    %demoExplainAndEmbed - Recover a known active band with Shapley values and ALE
    %   RESULT = demoExplainAndEmbed simulates spectra in which only the
    %   band at 1320 nm carries the response, fits a PLS model, and checks
    %   whether group Shapley values and accumulated local effects (ALE)
    %   point at that band rather than at two unrelated bands. A last step
    %   maps three synthetic classes with UMAP and scores the map by its
    %   neighbourhood purity.
    %
    %   RESULT = demoExplainAndEmbed(Visible="off") hides the figures.
    %   All data are generated from a local seeded stream; the caller's
    %   global random stream is not used.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.explain.permutationShapley, patworks.plot.shapley,
    %       patworks.plot.effects, patworks.plot.embedding
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    pace = options.PauseBetweenSteps;
    stream = RandStream('mt19937ar', 'Seed', 4100);

    % Three Gaussian bands; only the amount behind the 1320 nm band sets y.
    wavelength = 1000:5:1495;
    bands = exp(-((wavelength - [1120; 1320; 1420]) / 25).^2);
    amounts = 0.2 + rand(stream, 60, 3);
    X = amounts * bands + 0.01 * randn(stream, 60, numel(wavelength));
    y = 2 + 3 * amounts(:, 2) + 0.03 * randn(stream, 60, 1);
    roles = [repmat("calibration", 40, 1); repmat("test", 20, 1)];
    spectra = patworks.SpectralData(X, Axis=wavelength, AxisName="Wavelength", AxisUnits="nm", ...
        Y=y, ResponseNames="Analyte", ResponseUnits="g/L", ...
        Samples=table(roles, 'VariableNames', {'Role'}), Name="synthetic");

    demoSupport.reviewStep(pace, 1, "Do Shapley values find the band that carries the response?", ...
        "The response was generated from the band at 1320 nm only; the bands at 1120 and 1420 nm vary independently of it. Which of the ten 50 nm windows should get the largest mean |Shapley value|?");
    % @demo 1
    cal = spectra.role("calibration");
    test = spectra.role("test");
    model = fit(patworks.regression.PLS(NumComponents=3, Scale=false), cal);
    windows = cell(1, 10);
    names = strings(10, 1);
    for k = 1:10
        windows{k} = 10 * (k - 1) + (1:10);
        names(k) = sprintf("%d-%d nm", wavelength(windows{k}(1)), wavelength(windows{k}(end)));
    end
    shap = patworks.explain.permutationShapley(model, test.X, cal.X, VariableGroups=windows, ...
        VariableGroupNames=names, NumPermutations=8, Seed=7);
    summaryPlot = patworks.plot.shapley(shap, test, Visible=options.Visible);
    % @end
    [~, order] = sort(summaryPlot.Data.Value, 'descend');
    ranking = table(names(order(1:3)), summaryPlot.Data.Value(order(1:3)), ...
        'VariableNames', ["Window", "MeanAbsShapley"]);
    demoSupport.observe(pace, ranking);
    if demoSupport.showSteps(pace)
        fprintf('The generating band is centred at 1320 nm (window 1300-1345 nm); the top window is %s.\n', ...
            names(order(1)));
    end
    demoSupport.observe(pace, summaryPlot.Figure);

    demoSupport.reviewStep(pace, 2, "Compare the local effect inside and outside the band", ...
        "ALE moves one channel within its observed range. Which curve should be flat: the channel at the top of the active band or the one at the top of an unrelated band?");
    % @demo 2
    inside = find(wavelength == 1320);
    outside = find(wavelength == 1120);
    aleInside = patworks.explain.accumulatedLocalEffects(model, cal.X, Feature=inside, NumBins=8);
    aleOutside = patworks.explain.accumulatedLocalEffects(model, cal.X, Feature=outside, NumBins=8);
    effectsPlot = patworks.plot.effects({aleInside, aleOutside}, cal, ...
        Title="Accumulated local effects inside and outside the active band", Visible=options.Visible);
    % @end
    demoSupport.observe(pace, table(["1320 nm (active band)"; "1120 nm (unrelated band)"], ...
        effectsPlot.Info.Ranges(:), 'VariableNames', ["Channel", "EffectRange"]));
    demoSupport.observe(pace, effectsPlot.Figure);

    demoSupport.reviewStep(pace, 3, "Map three spectral classes with UMAP", ...
        "Each class has a different mix of the same three bands. Do the classes form separate neighbourhoods, and how far above chance is the purity?");
    % @demo 3
    labels = repelem(["A"; "B"; "C"], 15);
    mixes = [0.9 0.3 0.3; 0.3 0.9 0.3; 0.3 0.3 0.9];
    mixture = repelem(mixes, 15, 1) + 0.12 * randn(stream, 45, 3);
    classes = patworks.SpectralData(mixture * bands + 0.01 * randn(stream, 45, numel(wavelength)), ...
        Axis=wavelength, AxisName="Wavelength", AxisUnits="nm", ...
        Samples=table(labels, 'VariableNames', {'Class'}), Name="synthetic classes");
    umap = fit(patworks.decomposition.UMAP(NumNeighbors=10, RandomState=3, NJobs=1), classes);
    mapPlot = patworks.plot.embedding(umap, classes, ColorBy="Class", Visible=options.Visible);
    % @end
    demoSupport.observe(pace, mapPlot.Figure);

    accounting = max(abs(shap.BaseValue + sum(shap.Values, 2) - shap.Prediction));
    metrics = struct('CalibrationRows', cal.NumSamples, 'TestRows', test.NumSamples, ...
        'Windows', numel(windows), 'TopWindow', names(order(1)), ...
        'ActiveWindowFound', order(1) == 7, 'AccountingError', accounting, ...
        'InsideEffectRange', effectsPlot.Info.Ranges(1), ...
        'OutsideEffectRange', effectsPlot.Info.Ranges(2), ...
        'ClassPurity', mapPlot.Info.Purity, 'ChancePurity', mapPlot.Info.ChancePurity);
    figures = [summaryPlot.Figure, effectsPlot.Figure, mapPlot.Figure];
    result = demoSupport.result(mfilename, figures, metrics, ...
        ['Synthetic spectra with one known active band. Group Shapley values are empirical interventional ' ...
        'values of the fitted PLS (base + sum = prediction), not causal effects; for a linear model they equal ' ...
        'the coefficients times each sample''s deviation from the background mean. ALE moves one channel alone. ' ...
        'UMAP distances between classes are not meaningful; purity scores neighbourhoods only.']);
    result.Model = model;
    result.Shapley = shap;
    result.Groups = windows;
    result.ALE = {aleInside, aleOutside};
    result.Embedding = umap;
end
