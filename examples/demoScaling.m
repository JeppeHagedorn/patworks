function result = demoScaling(options)
    %demoScaling - Separate column scaling from row normalization
    %   RESULT = demoScaling compares six scaling methods, retaining the
    %   fitted calibration statistics when applying them to held-out rows.
    %
    %   RESULT = demoScaling(Visible="off") creates hidden figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoSNV, patworks.preprocessing.StandardScaler
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Separate column scaling from row normalization", ...
        "Look at the raw scans near 1120 nm. What would scaling each scan at that point preserve, and how would that differ from standardizing a wavelength across samples?");
    % @demo 1
    d = demoSupport.makeSpectra();
    cal = wavelengthData(d.Axis,d.Cal.Scatter);
    test = wavelengthData(d.Axis,d.Test.Scatter);
    rawPlot = patworks.plot.spectra(test.rows(1:4), Title="Magnitudes before row and column scaling", ...
        Subtitle="First four test scans", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,rawPlot.Figure);

    templates = {patworks.preprocessing.StandardScaler(), ...
        patworks.preprocessing.ParetoScaler(P=0.5), ...
        patworks.preprocessing.VectorNormalizer(LNorm=2), ...
        patworks.preprocessing.RangeNormalizer(), ...
        patworks.preprocessing.PeakNormalizer(Point=1120), ...
        patworks.preprocessing.BandNormalizer(Start=1080,End=1180, ...
            Aggregation='area')};   % positions in nm: the axis comes from cal
    names = ["Standard: columns","Pareto: columns","L2: rows", ...
        "Min-max: rows","Point 1120 nm","Band area 1080-1180 nm"];
    fitted = cell(1,6);
    meanMagnitude = zeros(1,6);
    rowNorm = zeros(1,6);
    demoSupport.reviewStep(mode,2,"Inspect the stages in their own units", ...
        "Compare width and shape changes without assuming the same quantitative scale across transformations.");
    % Six methods, six units: side by side keeps the shapes comparable.
    f = demoSupport.newFigure('Scaling changes different data properties', ...
        Visible=options.Visible);
    tiles = tiledlayout(f,2,3,'TileSpacing','compact','Padding','compact');
    for k = 1:6
        % @demo 2
        [calibration,fitted{k}] = templates{k}.fitTransform(cal);
        heldOut = fitted{k}.transform(test);
        meanMagnitude(k) = mean(abs(mean(calibration.X,1)));
        rowNorm(k) = median(sqrt(sum(heldOut.X.^2,2)));
        % @end
        patworks.plot.spectra(heldOut.rows(1:4), YLabel="Method-specific units", Title=names(k), ...
            Subtitle="", Parent=nexttile(tiles));
    end
    metrics = struct('Methods',names, ...
        'CalibrationColumnMeanMagnitude',meanMagnitude, ...
        'HeldOutMedianL2RowNorm',rowNorm);
    note = "Standard/Pareto learn column statistics; the other methods " + ...
        "normalize each row. Magnitudes across panels are not quality " + ...
        "scores. Point/band normalization can discard concentration signal.";
    fprintf('Calibration column-mean magnitude: %s\n',mat2str(meanMagnitude,4));
    result = demoSupport.result(mfilename,[rawPlot.Figure f],metrics,note);
    result.Fitted = fitted;
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
