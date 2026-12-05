function result = demoSavGolSmoothing(options)
    %demoSavGolSmoothing - Compare smoothing windows and peak preservation
    %   RESULT = demoSavGolSmoothing compares two windows with clean truth.
    %
    %   RESULT = demoSavGolSmoothing(Visible='off') hides the figure.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoSavGolDerivative, demoWhittaker
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare smoothing windows and peak preservation", ...
        "Zoom in on the narrow band near 1530 nm. Compare the noisy apex and shoulders with the clean trace before choosing a smoothing window.");
    % @demo 1
    d = demoSupport.makeSpectra();
    inputFigure = demoSupport.plotInput(d.Axis,[d.Test.Noisy(1,:);d.Test.Clean(1,:)], ...
        "The noisy scan and its simulated clean counterpart","Wavelength (nm)","Intensity (a.u.)",options.Visible,["Observed","Clean truth"]);
    % @end
    xlim(inputFigure.CurrentAxes,[1470 1590]);
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    windows = [7 21];
    errors = zeros(1,2);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Smooth the narrow band with seven channels", ...
        "At 1530 nm, compare the smoothed apex and shoulders with the clean reference. Look for residual high-frequency noise.");
    fig = demoSupport.newFigure('SavGol smoothing: noise versus peak shape',Visible=options.Visible);
    patworks.plotting.internal.lightFigure(fig);
    layout = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
    for index=1:2
        if index==2
            demoSupport.observe(options.PauseBetweenSteps,fig);
            demoSupport.reviewStep(options.PauseBetweenSteps,3,"Widen the window to 21 channels", ...
                "Compare the same peak with the seven-channel result. What happened to the noise, height and width?");
        end
        % @demo 2 3
        step = patworks.preprocessing.SavGol( ...
            Window=windows(index),PolyOrder=2,Axis=2,PaddingMode='interp');
        [~,fitted] = step.fitTransform(d.Cal.Noisy);
        corrected = fitted.transform(d.Test.Noisy);
        errors(index) = sqrt(mean((corrected-d.Test.Clean).^2,'all'));
        % @end
        ax = nexttile(layout); patworks.plotting.internal.styleAxes(ax,Mode="spectral");
        plot(ax,d.Axis,[d.Test.Noisy(1,:);d.Test.Clean(1,:);corrected(1,:)].');
        xlim(ax,[1470 1590]); xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Intensity');
        title(ax,sprintf('Narrow peak: window %d, degree 2',windows(index)));
        patworks.plotting.internal.enableInteractiveLegend(legend(ax,'Noisy','Clean truth','Smoothed','Location','best'));
    end
    metrics = struct('WindowLengths',windows,'HeldOutRMSE',errors, ...
        'UnsmoothedRMSE',sqrt(mean((d.Test.Noisy-d.Test.Clean).^2,'all')));
    result = demoSupport.result(mfilename,fig,metrics, ...
        'A larger window reduces noise but can distort narrow peaks; settings depend on the spectral grid.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
