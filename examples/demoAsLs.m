function result = demoAsLs(options)
    %demoAsLs - Show the asymmetry control in baseline correction
    %   RESULT = demoAsLs compares two asymmetric least-squares penalties
    %   with fixed regularization on a known synthetic baseline.
    %
    %   RESULT = demoAsLs(Visible="off") creates a hidden figure.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoAirPls, demoArPls, patworks.preprocessing.AsLS
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Show the asymmetry control in baseline correction", ...
        "Follow the baseline on each side of the central band. What would happen if the fitter gave points above the baseline more weight?");
    % @demo 1
    d = demoSupport.makeSpectra();
    % @end
    f = demoSupport.newFigure('AsLs: positive residual weighting', ...
        Visible=options.Visible);
    tiles = tiledlayout(f,1,3,'TileSpacing','compact');
    % @demo 1
    ax = nexttile(tiles);
    plot(ax,d.Axis,d.Test.Baseline(1,:),d.Axis,d.Test.Clean(1,:),'k--');
    % @end
    title(ax,'Held-out spectrum'); legend(ax,{'Observed','Clean truth'});
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Absorbance');
    demoSupport.observe(options.PauseBetweenSteps,f);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Change the positive-residual weight", ...
        "Inspect how the asymmetry setting changes both the estimated background and peak retention.");
    % @demo 2
    penalties = [0.001 0.05];
    % @end
    outputs = cell(1,2);
    fitted = cell(1,2);
    errors = zeros(1,2);
    % @demo 2
    for k = 1:2
        template = patworks.preprocessing.AsLS(Lambda=1e4, ...
            Penalty=penalties(k),MaxIterations=40,MaxIterAfterWarmstart=20);
        [~,fitted{k}] = template.fitTransform(d.Cal.Baseline);
        outputs{k} = fitted{k}.transform(d.Test.Baseline);
        errors(k) = sqrt(mean((outputs{k}-d.Test.Clean).^2,'all'));
    end
    % @end

    ax = nexttile(tiles);
    plot(ax,d.Axis,d.Test.BaselineTerm(1,:),'k--'); hold(ax,'on');
    for k = 1:2
        plot(ax,d.Axis,d.Test.Baseline(1,:)-outputs{k}(1,:));
    end
    title(ax,'Baseline estimate');
    legend(ax,{'Known baseline','Penalty 0.001','Penalty 0.05'}, ...
        'Location','southoutside');
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Baseline absorbance');
    demoSupport.observe(options.PauseBetweenSteps,f);
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Subtract the fitted background", ...
        "Inspect the narrow peak and its shoulders. Which setting best preserves the known peak shape?");
    ax = nexttile(tiles);
    % @demo 3
    plot(ax,d.Axis,d.Test.Clean(1,:),'k--'); hold(ax,'on');
    for k = 1:2
        plot(ax,d.Axis,outputs{k}(1,:));
    end
    % @end
    title(ax,'Peak retention');
    legend(ax,{'Clean truth','Penalty 0.001','Penalty 0.05'});
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Absorbance');
    metrics = struct('Penalty',penalties,'Lambda',1e4,'HeldOutRMSE',errors);
    note = "Penalty changes the relative influence of positive and " + ...
        "negative residuals. A flatter result can remove true broad peaks.";
    fprintf('AsLs held-out RMSE: %.4g and %.4g absorbance units\n',errors);
    result = demoSupport.result(mfilename,f,metrics,note);
    result.Fitted = fitted;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
