function result = demoWhittaker(options)
    %demoWhittaker - Inspect the smoothing penalty and peak distortion
    %   RESULT = demoWhittaker compares three penalties on held-out spectra.
    %
    %   RESULT = demoWhittaker(Visible='off') hides the figure.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoSavGolSmoothing
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Inspect the smoothing penalty and peak distortion", ...
        "Inspect the narrow band near 1530 nm and the noise on either side. How much smoothing can it tolerate before the apex moves or flattens?");
    % @demo 1
    d = demoSupport.makeSpectra();
    % @end
    lambdas = [1e2 1e4 1e6];
    errors = zeros(size(lambdas));
    fig = demoSupport.newFigure('Whittaker: smoothing versus distortion',Visible=options.Visible);
    patworks.plotting.internal.lightFigure(fig);
    layout = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
    axRef = nexttile(layout); patworks.plotting.internal.styleAxes(axRef,Mode="spectral");
    % @demo 1
    plot(axRef,d.Axis,[d.Test.Noisy(1,:);d.Test.Clean(1,:)].');
    % @end
    xlabel(axRef,'Wavelength (nm)'); ylabel(axRef,'Intensity'); title(axRef,'Observed spectrum and clean truth');
    patworks.plotting.internal.enableInteractiveLegend(legend(axRef,'Noisy','Clean truth','Location','best'));
    demoSupport.observe(options.PauseBetweenSteps,fig);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Compare penalties on a held-out spectrum", ...
        "Inspect how stronger smoothing reduces noise and changes the narrow band.");
    ax = nexttile(layout); patworks.plotting.internal.styleAxes(ax,Mode="spectral"); hold(ax,'on');
    for index=1:3
        % @demo 2
        step = patworks.preprocessing.WhittakerFilter(Lambda=lambdas(index));
        [~,fitted] = step.fitTransform(d.Cal.Noisy);
        corrected = fitted.transform(d.Test.Noisy);
        errors(index) = sqrt(mean((corrected-d.Test.Clean).^2,'all'));
        plot(ax,d.Axis,corrected(1,:),'DisplayName',sprintf('Lambda = %g',lambdas(index)));
        % @end
    end
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Smoothed intensity');
    title(ax,'A fixed spectral grid');
    patworks.plotting.internal.enableInteractiveLegend(legend(ax,'show','Location','best'));
    result = demoSupport.result(mfilename,fig,struct('Lambda',lambdas,'HeldOutRMSE',errors), ...
        'The best illustrative penalty here is not a universal choice; variable spacing and peak widths matter.');
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
