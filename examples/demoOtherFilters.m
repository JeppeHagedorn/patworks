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
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Match a filter to smooth noise or isolated spikes", ...
        "Find a channel where the two curves separate sharply. Would a moving mean or a median reject that isolated spike while preserving its surroundings?");
    % @demo 1
    d = demoSupport.makeSpectra();
    inputFigure = demoSupport.plotInput(d.Axis,[d.Test.Noisy(1,:);d.Test.Spikes(1,:)], ...
        "The same scan with noise and with added spikes","Wavelength (nm)","Intensity (a.u.)",options.Visible,["Noise","Noise plus spikes"]);
    % @end
    demoSupport.observe(options.PauseBetweenSteps,inputFigure);
    templates = {patworks.preprocessing.MeanFilter(Window=11), ...
        patworks.preprocessing.MedianFilter(Window=11), ...
        patworks.preprocessing.ModifiedSincFilter(Window=21,N=6)};
    names = ["Mean 11","Median 11","Modified sinc 21"];
    conditions = {'Noisy','Spikes'};
    errors = zeros(2,3);
    fitted = cell(2,3);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Apply the same candidate filters to both cases", ...
        "Compare spike and noise error before inspecting derivative gain under the original kernel convention.");
    f = demoSupport.newFigure('Smooth noise and spike removal differ', ...
        Visible=options.Visible);
    tiles = tiledlayout(f,1,2,'TileSpacing','compact');
    for condition = 1:2
        Xcal = d.Cal.(conditions{condition});
        Xtest = d.Test.(conditions{condition});
        ax = nexttile(tiles);
        plot(ax,d.Axis,Xtest(1,:),'Color',[0.75 0.75 0.75]);
        hold(ax,'on'); plot(ax,d.Axis,d.Test.Clean(1,:),'k--');
        for k = 1:3
            % @demo 2
            [~,fitted{condition,k}] = templates{k}.fitTransform(Xcal);
            output = fitted{condition,k}.transform(Xtest);
            errors(condition,k) = sqrt(mean((output-d.Test.Clean).^2,'all'));
            plot(ax,d.Axis,output(1,:));
            % @end
        end
        title(ax,conditions{condition});
        xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Absorbance');
        legend(ax,["Observed","Clean truth",names],'Location','best');
    end
    demoSupport.observe(options.PauseBetweenSteps,f);
    demoSupport.reviewStep(options.PauseBetweenSteps,3,"Convert a gap derivative into physical units", ...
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
    f2 = demoSupport.newFigure('Norris-Williams source-kernel gain', ...
        Visible=options.Visible);
    ax = axes(f2);
    plot(ax,d.Axis,d.Test.FirstDerivative(1,:),'k--', ...
        d.Axis,rawDerivative(1,:),d.Axis,physicalDerivative(1,:));
    title(ax,sprintf('Gap %d; first-derivative gain %.3g',gap,gain));
    xlabel(ax,'Wavelength (nm)'); ylabel(ax,'Absorbance per nm');
    legend(ax,{'Analytical truth','Source kernel / spacing', ...
        'Additional gain normalization'},'Location','best');
    metrics = struct('Methods',names,'Conditions',string(conditions), ...
        'HeldOutRMSE',errors,'NorrisWilliamsGapGain',gain, ...
        'NorrisWilliamsInteriorRMSE',derivativeError);
    note = "Filter settings illustrate different distortions. Norris-" + ...
        "Williams retains upstream kernel scaling; the extra gain " + ...
        "normalization shown here belongs to the demo, not the library.";
    fprintf('Filter RMSE rows (noise, spikes): %s\n',mat2str(errors,4));
    result = demoSupport.result(mfilename,[f f2],metrics,note);
    result.Figures = [result.Figures reshape(inputFigure,1,[])];
    result.Fitted = fitted;
    result.Derivative = derivative;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end
