function result = demoGeometricBaselines(options)
    %demoGeometricBaselines - Compare anchors, references and clipping
    %   RESULT = demoGeometricBaselines illustrates six baseline estimators
    %   and a separate nonnegative postprocessing step on held-out spectra.
    %
    %   RESULT = demoGeometricBaselines(Visible="off") hides the figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoAirPls, patworks.preprocessing.PolynomialBaseline
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Compare anchors, references and clipping", ...
        "Compare the observed scan with its known clean counterpart. Which wavelengths could serve as baseline anchors without cutting through a band?");
    % @demo 1
    d = demoSupport.makeSpectra();
    scan = wavelengthData(d.Axis,[d.Test.Baseline(1,:); d.Test.Clean(1,:)]);
    inputPlot = patworks.plot.spectra(scan, ColorBy=["Observed" "Clean truth"], ...
        Title="Where can a baseline be anchored between bands?", ...
        Subtitle="Held-out scan 1 and its simulated clean spectrum", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,inputPlot.Figure);

    width = numel(d.Axis);
    % Known peak-free regions of this controlled synthetic spectrum.
    [~,anchors] = min(abs(d.Axis(:)-[900 980 1230 1640 1700]),[],1);
    anchors = unique(anchors);
    referenceBlank = mean(d.Cal.BaselineTerm,1);
    templates = {patworks.preprocessing.ConstantBaseline( ...
            Start=1,End=round(0.08*width)), ...
        patworks.preprocessing.LinearBaseline(), ...
        patworks.preprocessing.PolynomialBaseline(Order=2,Indices=anchors), ...
        patworks.preprocessing.SplineBaseline(Indices=anchors), ...
        patworks.preprocessing.RubberbandBaseline(), ...
        patworks.preprocessing.ReferenceBaseline(Reference=referenceBlank)};
    names = ["Constant","Linear","Polynomial","Spline","Rubberband","Reference"];
    errors = zeros(1,6);
    fitted = cell(1,8);
    demoSupport.reviewStep(mode,2,"Apply each baseline assumption", ...
        "Compare the corrected bands under the same known background. Then inspect what clipping does to negative values.");
    % Six assumptions on the same scan: side by side is the comparison.
    f = demoSupport.newFigure('Baseline assumptions on one held-out spectrum', ...
        Visible=options.Visible);
    tiles = tiledlayout(f,2,3,'TileSpacing','compact','Padding','compact');
    for k = 1:6
        % @demo 2
        [~,fitted{k}] = templates{k}.fitTransform(d.Cal.Baseline);
        output = fitted{k}.transform(d.Test.Baseline);
        errors(k) = sqrt(mean((output-d.Test.Clean).^2,'all'));
        % @end
        comparison = wavelengthData(d.Axis,[d.Test.Baseline(1,:); d.Test.Clean(1,:); output(1,:)]);
        tile = patworks.plot.spectra(comparison, ColorBy=["Observed" "Clean truth" "Corrected"], ...
            Title=names(k), Subtitle=sprintf("RMSE %.3g",errors(k)), Parent=nexttile(tiles));
        if k > 1
            tileLegend = tile.Graphics.Legend;   % one legend serves all six tiles
            tileLegend.Visible = 'off';
        end
    end
    demoSupport.observe(mode,f);

    % Clipping is a separate operation and does not estimate a baseline.
    demoSupport.reviewStep(mode,3,"Compare clipping with taking the absolute value", ...
        "What happens to negative excursions after column centering?");
    % @demo 3
    centeredCal = d.Cal.Noisy-mean(d.Cal.Noisy,1);
    centeredTest = d.Test.Noisy-mean(d.Cal.Noisy,1);
    clipTemplate = patworks.preprocessing.NonNegativeClip(Mode='zero');
    absoluteTemplate = patworks.preprocessing.NonNegativeClip(Mode='abs');
    [~,fitted{7}] = clipTemplate.fitTransform(centeredCal);
    [~,fitted{8}] = absoluteTemplate.fitTransform(centeredCal);
    clipped = fitted{7}.transform(centeredTest);
    absolute = fitted{8}.transform(centeredTest);
    % @end
    clipping = wavelengthData(d.Axis,[centeredTest(1,:); clipped(1,:); absolute(1,:)]);
    clipPlot = patworks.plot.spectra(clipping, ColorBy=["Signed input" "Clip negatives" "Absolute value"], ...
        YLabel="Centered absorbance", Title="NonNegativeClip changes signed information", ...
        Subtitle="Column-centered held-out scan 1", Visible=options.Visible);
    metrics = struct('Methods',names,'HeldOutRMSE',errors, ...
        'NegativeFractionBefore',mean(centeredTest<0,'all'), ...
        'NegativeFractionAfterClipping',mean(clipped<0,'all'));
    note = "Anchors are fixed illustrative regions; poor anchors can " + ...
        "remove chemical peaks. A mean calibration blank cannot track " + ...
        "every test baseline. NonNegative clips information, not baselines.";
    fprintf('Baseline-family held-out RMSE: %s\n',mat2str(errors,4));
    result = demoSupport.result(mfilename,[inputPlot.Figure f clipPlot.Figure],metrics,note);
    result.Fitted = fitted;
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
