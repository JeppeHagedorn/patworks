function result = demoScaling(options)
    %demoScaling - Separate column scaling from row normalization
    %   RESULT = demoScaling compares six scaling methods, retaining the
    %   fitted calibration statistics when applying them to held-out rows.
    %
    %   RESULT = demoScaling(Visible="off") creates a hidden figure.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoSNV, patworks.preprocessing.StandardScaler
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Separate column scaling from row normalization", ...
        "Look at the raw scans near 1120 nm. What would scaling each scan at that point preserve, and how would that differ from standardizing a wavelength across samples?");
    % @demo 1
    d = demoSupport.makeSpectra();
    inputFigure = demoSupport.plotInput(d.Axis,d.Test.Scatter(1:4,:), ...
        "Magnitudes before row and column scaling","Wavelength (nm)","Intensity (a.u.)",options.Visible);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    templates = {patworks.preprocessing.StandardScaler(), ...
        patworks.preprocessing.ParetoScaler(P=0.5), ...
        patworks.preprocessing.VectorNormalizer(LNorm=2), ...
        patworks.preprocessing.RangeNormalizer(), ...
        patworks.preprocessing.PeakNormalizer(Point=1120,XAxis=d.Axis), ...
        patworks.preprocessing.BandNormalizer(Start=1080,End=1180, ...
            XAxis=d.Axis,Aggregation='area')};
    names = ["Standard: columns","Pareto: columns","L2: rows", ...
        "Min-max: rows","Point 1120 nm","Band area 1080-1180 nm"];
    fitted = cell(1,6);
    meanMagnitude = zeros(1,6);
    rowNorm = zeros(1,6);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Inspect the stages in their own units", ...
        "Compare width and shape changes without assuming the same quantitative scale across transformations.");
    f = demoSupport.newFigure('Scaling changes different data properties', ...
        Visible=options.Visible);
    tiles = tiledlayout(f,2,3,'TileSpacing','compact');
    for k = 1:6
        % @demo 2
        [calibration,fitted{k}] = templates{k}.fitTransform(d.Cal.Scatter);
        heldOut = fitted{k}.transform(d.Test.Scatter);
        meanMagnitude(k) = mean(abs(mean(calibration,1)));
        rowNorm(k) = median(sqrt(sum(heldOut.^2,2)));
        % @end
        ax = nexttile(tiles);
        plot(ax,d.Axis,heldOut(1:4,:).');
        title(ax,names(k));
        xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Method-specific units');
    end
    metrics = struct('Methods',names, ...
        'CalibrationColumnMeanMagnitude',meanMagnitude, ...
        'HeldOutMedianL2RowNorm',rowNorm);
    note = "Standard/Pareto learn column statistics; the other methods " + ...
        "normalize each row. Magnitudes across panels are not quality " + ...
        "scores. Point/band normalization can discard concentration signal.";
    fprintf('Calibration column-mean magnitude: %s\n',mat2str(meanMagnitude,4));
    result = demoSupport.result(mfilename,f,metrics,note);
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.Fitted = fitted;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
