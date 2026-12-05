function result = demoSavGolDerivative(options)
    %demoSavGolDerivative - Compare spectral derivatives with analytical truth
    %   RESULT = demoSavGolDerivative shows first and second derivatives.
    %   Index-space derivatives are divided by physical spacing to the
    %   derivative order on this uniformly spaced wavelength axis.
    %
    %   RESULT = demoSavGolDerivative(Visible='off') hides the figure.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoSavGolSmoothing
    arguments
        options.Visible {mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Compare spectral derivatives with analytical truth", ...
        "Locate the maximum and shoulders of a raw band. Predict where its first derivative will cross zero and where its second derivative will have an extremum.");
    % @demo 1
    d = demoSupport.makeSpectra();
    inputFigure = demoSupport.plotInput(d.Axis,[d.Test.Noisy(1,:);d.Test.Clean(1,:)], ...
        "Locate the peak centres and slopes before differentiation","Wavelength (nm)","Intensity (a.u.)",options.Visible,["Observed","Clean truth"]);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    truth = {d.Test.FirstDerivative,d.Test.SecondDerivative};
    errors = zeros(1,2);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Take the first derivative", ...
        "Locate rising and falling slopes and the zero crossing near a peak maximum. The ordinate now has units of intensity per nm.");
    fig = demoSupport.newFigure('SavGol derivatives: units and noise',Visible=options.Visible);
    patworks.plotting.internal.lightFigure(fig);
    layout = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
    for order=1:2
        if order==2
            demoSupport.observe(options.PauseBetweenSteps,fig);
            demoSupport.reviewStep(options.PauseBetweenSteps,3,"Take the second derivative", ...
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
        ax = nexttile(layout); patworks.plotting.internal.styleAxes(ax,Mode="spectral");
        plot(ax,d.Axis,[truth{order}(1,:);derivative(1,:)].');
        limits = [min([truth{order}(1,:) derivative(1,:)]), ...
            max([truth{order}(1,:) derivative(1,:)] )];
        padding = .08*diff(limits);
        ylim(ax,limits+[-padding padding]);
        xlabel(ax,'Wavelength (nm)'); ylabel(ax,sprintf('Intensity / nm^%d',order));
        title(ax,sprintf('Derivative order %d',order));
        patworks.plotting.internal.enableInteractiveLegend( ...
            legend(ax,'Analytical clean derivative','Noisy SavGol derivative','Location','best'));
    end
    result = demoSupport.result(mfilename,fig,struct('InteriorRMSE',errors), ...
        'Derivative units require spacing conversion; reported errors exclude the window boundaries.');
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
