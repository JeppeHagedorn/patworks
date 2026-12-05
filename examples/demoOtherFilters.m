function result = demoOtherFilters(options)
    %demoOtherFilters - Match a filter to smooth noise or isolated spikes
    %   RESULT = demoOtherFilters compares mean, median and modified-sinc
    %   smoothing, then illustrates the Norris-Williams derivative gain.
    %
    %   RESULT = demoOtherFilters(Visible="off") creates hidden figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoSavGolSmoothing, patworks.preprocessing.NorrisWilliamsDerivative
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Match a filter to smooth noise or isolated spikes", ...
        "Find a channel where the two curves separate sharply. Would a moving mean or a median reject that isolated spike while preserving its surroundings?");
    % @demo 1
    d = demoSupport.makeSpectra();
    scan = wavelengthData(d.Axis,[d.Test.Noisy(1,:); d.Test.Spikes(1,:)]);
    inputPlot = patworks.plot.spectra(scan, ColorBy=["Noise" "Noise plus spikes"], ...
        Title="The same scan with noise and with added spikes", Subtitle="Held-out scan 1", ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(mode,inputPlot.Figure);

    templates = {patworks.preprocessing.MeanFilter(Window=11), ...
        patworks.preprocessing.MedianFilter(Window=11), ...
        patworks.preprocessing.ModifiedSincFilter(Window=21,N=6)};
    names = ["Mean 11","Median 11","Modified sinc 21"];
    conditions = {'Noisy','Spikes'};
    headings = ["Smoothing random noise","Removing isolated spikes"];
    errors = zeros(2,3);
    fitted = cell(2,3);
    filterFigures = gobjects(1,2);
    demoSupport.reviewStep(mode,2,"Apply the same candidate filters to both cases", ...
        "Compare spike and noise error before inspecting derivative gain under the original kernel convention.");
    for condition = 1:2
        Xcal = d.Cal.(conditions{condition});
        Xtest = d.Test.(conditions{condition});
        curves = [Xtest(1,:); d.Test.Clean(1,:); zeros(3,numel(d.Axis))];
        for k = 1:3
            % @demo 2
            [~,fitted{condition,k}] = templates{k}.fitTransform(Xcal);
            output = fitted{condition,k}.transform(Xtest);
            errors(condition,k) = sqrt(mean((output-d.Test.Clean).^2,'all'));
            % @end
            curves(k+2,:) = output(1,:);
        end
        filterPlot = patworks.plot.spectra(wavelengthData(d.Axis,curves), ...
            ColorBy=["Observed" "Clean truth" names], Title=headings(condition), ...
            Subtitle="Held-out scan 1  ·  RMSE to clean truth over all test scans: " + ...
            strjoin(names+" "+compose("%.3g",errors(condition,:)),", "), Visible=options.Visible);
        filterFigures(condition) = filterPlot.Figure;
    end
    demoSupport.observe(mode,filterFigures(2));
    demoSupport.reviewStep(mode,3,"Convert a gap derivative into physical units", ...
        "Inspect the source kernel gain on the same scan before comparing it with the analytical first derivative.");

    % @demo 3
    % Upstream's gap kernel has gain (G-1)/G for a linear first derivative.
    gap = 5;
    derivative = patworks.preprocessing.NorrisWilliamsDerivative( ...
        Window=7,GapSize=gap,Derivative=1);
    [~,derivative] = derivative.fitTransform(d.Cal.Noisy);
    rawDerivative = derivative.transform(d.Test.Noisy)/d.DeltaX;
    gain = (gap-1)/gap;
    physicalDerivative = rawDerivative/gain;
    % @end
    interior = 12:numel(d.Axis)-11;
    derivativeError = sqrt(mean((physicalDerivative(:,interior)- ...
        d.Test.FirstDerivative(:,interior)).^2,'all'));
    derivatives = wavelengthData(d.Axis, ...
        [d.Test.FirstDerivative(1,:); rawDerivative(1,:); physicalDerivative(1,:)]);
    derivativePlot = patworks.plot.spectra(derivatives, ...
        ColorBy=["Analytical truth" "Source kernel / spacing" "Additional gain normalization"], ...
        YLabel="Absorbance / nm", Title=sprintf("Norris-Williams gap %d; first-derivative gain %.3g",gap,gain), ...
        Subtitle=sprintf("Held-out scan 1  ·  interior RMSE after gain normalization %.3g",derivativeError), ...
        Visible=options.Visible);
    metrics = struct('Methods',names,'Conditions',string(conditions), ...
        'HeldOutRMSE',errors,'NorrisWilliamsGapGain',gain, ...
        'NorrisWilliamsInteriorRMSE',derivativeError);
    note = "Filter settings illustrate different distortions. Norris-" + ...
        "Williams retains upstream kernel scaling; the extra gain " + ...
        "normalization shown here belongs to the demo, not the library.";
    fprintf('Filter RMSE rows (noise, spikes): %s\n',mat2str(errors,4));
    result = demoSupport.result(mfilename,[inputPlot.Figure filterFigures derivativePlot.Figure],metrics,note);
    result.Fitted = fitted;
    result.Derivative = derivative;
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
