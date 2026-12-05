function result = demoOrthogonalCorrection(options)
    %demoOrthogonalCorrection - Remove supervised or external nuisance axes
    %   RESULT = demoOrthogonalCorrection compares four fitted corrections.
    %   Held-out responses are never used to learn the correction.
    %
    %   RESULT = demoOrthogonalCorrection(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoPLSValidation, patworks.preprocessing.OPLSFilter
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Remove supervised or external nuisance axes", ...
        "Compare the external nuisance spectrum with the observed and clean curves. Which region should change most if the nuisance direction is removed?");
    % @demo 1
    d = demoSupport.makeSpectra();
    % @end
    corrections = {patworks.preprocessing.DirectOrthogonalization(NumComponents=1), ...
        patworks.preprocessing.OPLSFilter(NumComponents=1), ...
        patworks.preprocessing.OSC(NumComponents=1,Method='fearn'), ...
        patworks.preprocessing.EPO(NumComponents=1)};
    names = ["Direct orthogonalization","OPLS","OSC: Fearn","EPO"];
    % Independent external spectra describe a nuisance direction for EPO.
    external = [-1;-.5;0;.5;1]*d.InterferenceSpectrum;
    metadata = struct('XExternal',external);
    % @demo 1
    curves = wavelengthData(d.Axis,[d.Test.Observed(1,:); d.Test.Clean(1,:); external(end,:)]);
    inputPlot = patworks.plot.spectra(curves, ColorBy=["Observed" "Clean truth" "External nuisance"], ...
        Title="Observed chemistry and the external nuisance direction", Subtitle="Held-out scan 1", ...
        Visible=options.Visible);
    % @end
    demoSupport.observe(mode,inputPlot.Figure);

    demoSupport.reviewStep(mode,2,"Apply trained nuisance projections", ...
        "Compare the corrected held-out spectrum with known chemistry and inspect which structure each method keeps.");
    % Four corrections of the same scan: side by side is the comparison.
    f = demoSupport.newFigure('Orthogonal correction',Visible=options.Visible);
    f.Position(4) = 7;
    layout = tiledlayout(f,2,2,'TileSpacing','compact','Padding','compact');
    title(layout,'Only fitted directions are removed; clean chemistry is a reference');
    errors = zeros(1,4);
    for k = 1:numel(corrections)
        % @demo 2
        if k==4
            fitted = corrections{k}.fit(d.Cal.Observed,Metadata=metadata);
        else
            fitted = corrections{k}.fit(d.Cal.Observed,d.Cal.y);
        end
        corrected = fitted.transform(d.Test.Observed);
        errors(k) = sqrt(mean((corrected-d.Test.Clean).^2,'all'));
        % @end
        comparison = wavelengthData(d.Axis,[d.Test.Observed(1,:); d.Test.Clean(1,:); corrected(1,:)]);
        tile = patworks.plot.spectra(comparison, ColorBy=["Observed" "Chemical reference" "Corrected"], ...
            Title=names(k), Subtitle=sprintf("RMSE to clean chemistry %.3g",errors(k)), ...
            Parent=nexttile(layout));
        if k > 1
            tileLegend = tile.Graphics.Legend;   % one legend serves all four tiles
            tileLegend.Visible = 'off';
        end
    end
    metrics = struct; metrics.Methods = names; metrics.TestRMSEToClean = errors;
    result = demoSupport.result(mfilename,[inputPlot.Figure f],metrics, ...
        'DO/OPLS/OSC use calibration responses; EPO uses independent external references. Corrections retain the training mean and are not universal baseline/scatter removal. RMSE to clean chemistry is descriptive; assess prediction inside validation folds.');
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
