function result = demoSavGolDerivative(options)
    %demoSavGolDerivative - Compare spectral derivatives with analytical truth
    %   RESULT = demoSavGolDerivative shows first and second derivatives.
    %   Index-space derivatives are divided by physical spacing to the
    %   derivative order on this uniformly spaced wavelength axis.
    %
    %   RESULT = demoSavGolDerivative(Visible='off') hides the figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoSavGolSmoothing
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    mode = options.PauseBetweenSteps;
    demoSupport.reviewStep(mode,1,"Compare spectral derivatives with analytical truth", ...
        "Locate the maximum and shoulders of a raw band. Predict where its first derivative will cross zero and where its second derivative will have an extremum.");
    % @demo 1
    d = demoSupport.makeSpectra();
    scan = wavelengthData(d.Axis,[d.Test.Noisy(1,:); d.Test.Clean(1,:)]);
    inputPlot = patworks.plot.spectra(scan, ColorBy=["Observed" "Clean truth"], ...
        Title="Peak centres and slopes before differentiation", ...
        Subtitle="Held-out scan 1 and its simulated clean spectrum", Visible=options.Visible);
    % @end
    demoSupport.observe(mode,inputPlot.Figure);

    truth = {d.Test.FirstDerivative,d.Test.SecondDerivative};
    units = ["Absorbance / nm","Absorbance / nm²"];
    errors = zeros(1,2);
    figures = gobjects(1,2);
    demoSupport.reviewStep(mode,2,"Take the first derivative", ...
        "Locate rising and falling slopes and the zero crossing near a peak maximum. The ordinate now has units of intensity per nm.");
    for order = 1:2
        if order==2
            demoSupport.observe(mode,figures(1));
            demoSupport.reviewStep(mode,3,"Take the second derivative", ...
                "Look at curvature at the same peak centre. Where has differentiation amplified the noise?");
        end
        % @demo 2 3
        step = patworks.preprocessing.SavGol( ...
            Window=21,PolyOrder=3,Derivative=order,PaddingMode='interp');
        [~,fitted] = step.fitTransform(d.Cal.Noisy);
        derivative = fitted.transform(d.Test.Noisy)/d.DeltaX^order;
        interior = 11:numel(d.Axis)-10;
        errors(order) = sqrt(mean((derivative(:,interior)-truth{order}(:,interior)).^2,'all'));
        % @end
        comparison = wavelengthData(d.Axis,[truth{order}(1,:); derivative(1,:)]);
        derivativePlot = patworks.plot.spectra(comparison, ...
            ColorBy=["Analytical clean derivative" "Noisy SavGol derivative"], YLabel=units(order), ...
            Title=sprintf("Derivative order %d (window 21, degree 3)",order), ...
            Subtitle=sprintf("Held-out scan 1  ·  interior RMSE over all test scans %.3g",errors(order)), ...
            Visible=options.Visible);
        figures(order) = derivativePlot.Figure;
    end
    result = demoSupport.result(mfilename,[inputPlot.Figure figures],struct('InteriorRMSE',errors), ...
        'Derivative units require spacing conversion; reported errors exclude the window boundaries.');
    if demoSupport.showSteps(mode)
        disp(result.Metrics);
    end
end

function data = wavelengthData(wavelength,X)
    %wavelengthData - Synthetic spectra (one per row) on their wavelength axis
    data = patworks.SpectralData(X,Axis=wavelength,AxisName="Wavelength",AxisUnits="nm",Name="synthetic");
end
