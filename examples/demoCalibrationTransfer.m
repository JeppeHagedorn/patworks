function result = demoCalibrationTransfer(options)
    %demoCalibrationTransfer - Learn instrument transfer from paired standards
    %   RESULT = demoCalibrationTransfer maps secondary spectra toward primary
    %   spectra using DS, local PDS and a shared latent spectral space.
    %
    %   RESULT = demoCalibrationTransfer(Visible="off") hides figures.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoResamplingMetadata,
    %       patworks.adaptation.DirectStandardization
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Learn instrument transfer from paired standards", ...
        "The two curves are the same held-out specimen on different simulated instruments. Is the mismatch constant across wavelengths?");
    % @demo 1
    d = demoSupport.makeSpectra();
    % @end
    %% Pair only calibration standards; reserve new pairs for assessment
    metadata = struct('XSource',d.Cal.Primary);
    methods = {patworks.adaptation.DirectStandardization(), ...
        patworks.adaptation.PiecewiseDirectStandardization( ...
            WindowLength=3,NumComponents=2,Storage='band'), ...
        patworks.adaptation.SpectralSpaceTransform(NumComponents=2)};
    names = ["DS","PDS: half-window 3","Spectral space transform"];
    errors = zeros(1,3);
    f = demoSupport.newFigure('Instrument transfer',Visible=options.Visible);
    f.Position(4) = 7;
    layout = tiledlayout(f,2,2,'TileSpacing','compact');
    % @demo 1
    ax = nexttile(layout); plot(ax,d.Axis,d.Test.Secondary(1,:),'Color',[.7 .7 .7]);
    hold(ax,'on'); plot(ax,d.Axis,d.Test.Primary(1,:),'k');
    % @end
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Intensity'); title(ax,'New paired sample');
    legend(ax,{'Secondary instrument','Primary instrument'},'Location','best');
    demoSupport.observe(options.PauseBetweenSteps,f);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Transfer a new secondary-instrument spectrum", ...
        "Compare DS, PDS and a spectral-space transform against the measured primary on the same pair.");
    for k=1:numel(methods)
        % @demo 2
        [~,fitted] = methods{k}.fitTransform(d.Cal.Secondary,Metadata=metadata);
        transferred = fitted.transform(d.Test.Secondary);
        errors(k) = sqrt(mean((transferred-d.Test.Primary).^2,'all'));
        % @end
        ax = nexttile(layout); plot(ax,d.Axis,d.Test.Primary(1,:),'k--'); hold(ax,'on');
        plot(ax,d.Axis,transferred(1,:),'LineWidth',1.1);
        xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Intensity'); title(ax,names(k));
        legend(ax,{'Primary','Transferred secondary'},'Location','best');
    end
    metrics = struct('UncorrectedRMSE',sqrt(mean( ...
        (d.Test.Secondary-d.Test.Primary).^2,'all')));
    metrics.Methods = names; metrics.TransferredRMSE = errors;
    result = demoSupport.result(mfilename,f,metrics, ...
        'PDS WindowLength is a half-width; boundary windows shorten and the full output width is preserved. Performance depends on representative paired standards.');
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
