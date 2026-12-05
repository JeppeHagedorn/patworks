function result = demoArPls(options)
    %demoArPls - Show adaptive reweighting of a curved spectral baseline
    %   RESULT = demoArPls compares two smoothing penalties while learning
    %   the initial residual weights from calibration spectra only.
    %
    %   RESULT = demoArPls(Visible="off") creates a hidden figure.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also demoAirPls, demoAsLs, patworks.preprocessing.ArPLS
    arguments
        options.Visible {mustBeTextScalar,mustBeMember(options.Visible,{'on','off'})} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Show adaptive reweighting of a curved spectral baseline", ...
        "Inspect the broad background under the narrow band near 1530 nm. Where would a flexible baseline start taking signal out of the peak?");
    % @demo 1
    d = demoSupport.makeSpectra();
    % @end
    f = demoSupport.newFigure('ArPls: adaptive residual weighting', ...
        Visible=options.Visible);
    tiles = tiledlayout(f,1,3,'TileSpacing','compact');
    % @demo 1
    ax = nexttile(tiles);
    plot(ax,d.Axis,d.Test.Baseline(1,:),d.Axis,d.Test.Clean(1,:),'k--');
    % @end
    title(ax,'Held-out spectrum'); legend(ax,{'Observed','Clean truth'});
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Absorbance');
    demoSupport.observe(options.PauseBetweenSteps,f);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Compare stiff and flexible fits", ...
        "Inspect where the fitted baseline follows the background or enters the analytical peaks.");
    % @demo 2
    lambdas = [1e3 1e5];
    % @end
    outputs = cell(1,2);
    fitted = cell(1,2);
    errors = zeros(1,2);
    % @demo 2
    for k = 1:2
        template = patworks.preprocessing.ArPLS(Lambda=lambdas(k),Ratio=0.01, ...
            MaxIterations=60,MaxIterAfterWarmstart=25);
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
    legend(ax,{'Known baseline','Lambda 1e3','Lambda 1e5'}, ...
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
    title(ax,'Corrected held-out spectrum');
    legend(ax,{'Clean truth','Lambda 1e3','Lambda 1e5'});
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Absorbance');
    metrics = struct('Lambda',lambdas,'Ratio',0.01,'HeldOutRMSE',errors);
    note = "ArPls reweights residuals iteratively. Its initial weights " + ...
        "come from the first calibration spectrum; convergence is capped.";
    fprintf('ArPls held-out RMSE: %.4g and %.4g absorbance units\n',errors);
    result = demoSupport.result(mfilename,f,metrics,note);
    result.Fitted = fitted;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
