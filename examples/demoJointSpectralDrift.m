function result = demoJointSpectralDrift(options)
    %demoJointSpectralDrift - Detect a change in how two bands covary
    %   R = demoJointSpectralDrift generates two groups of independent
    %   specimens with two scans each. Each band has the same population
    %   mean and variance in both groups. Their correlation reverses.
    %   The figure shows the specimen means and the permutation test.
    %
    %   Demos pause between steps interactively and narrate in batch.
    %   Set PauseBetweenSteps=false to skip narration and pauses.
    %   See also patworks.monitoring.kernelTwoSampleTest, demoFutureBatchMonitoring
    arguments
        options.Visible (1,1) string {mustBeMember(options.Visible,["on","off"])} = demoSupport.defaultVisibility()
        options.PauseBetweenSteps = demoSupport.defaultStepMode()
    end
    demoSupport.reviewStep(options.PauseBetweenSteps,1,"Detect a change in how two bands covary", ...
        "Inspect the reference and incoming clouds in the two-band plot. Could either band on its own reveal the change in their relationship?");
    % @demo 1
    stream = RandStream('mt19937ar','Seed',41);
    n = 40;
    [reference,refMeans,refIDs] = makeSpecimens(stream,n,.95,"ref-");
    [incoming,newMeans,newIDs] = makeSpecimens(stream,n,-.95,"new-");
    % @end
    colors = patworks.plotting.internal.colorMap('tab10');
    fig = demoSupport.newFigure("Joint spectral drift",Visible=options.Visible);
    layout = tiledlayout(fig,1,2,'TileSpacing','compact','Padding','compact');
    ax = nexttile(layout);
    % @demo 1
    scatter(ax,refMeans(:,1),refMeans(:,2),30,colors(1,:),'o','filled', ...
        'DisplayName','Reference');
    hold(ax,'on');
    scatter(ax,newMeans(:,1),newMeans(:,2),32,colors(2,:),'d', ...
        'LineWidth',1.1,'DisplayName','Incoming');
    % @end
    xlabel(ax,'Band 1 absorbance (AU)');
    ylabel(ax,'Band 2 absorbance (AU)');
    title(ax,'Band relationships by specimen');
    legend(ax,'Location','northwest');
    grid(ax,'on');
    limits = paddedLimits([refMeans(:);newMeans(:)]);
    xlim(ax,limits);
    ylim(ax,limits);
    axis(ax,'square');

    demoSupport.observe(options.PauseBetweenSteps,fig);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Read the joint drift statistic", ...
        "Inspect the two band measurements and the reference distribution from reassigning complete specimens.");
    % @demo 2
    comparison = patworks.monitoring.kernelTwoSampleTest(reference,incoming, ...
        ReferenceSpecimenIDs=refIDs,NewSpecimenIDs=newIDs,NumPermutations=399,Seed=223);
    % @end

    ax = nexttile(layout);
    histogram(ax,comparison.NullStatistics,22,'FaceColor',colors(1,:), ...
        'EdgeColor','white','DisplayName','Permuted labels');
    hold(ax,'on');
    xline(ax,comparison.MMD2,'-','Color',colors(2,:),'LineWidth',2,'DisplayName','Observed');
    xlabel(ax,'Squared maximum mean discrepancy');
    ylabel(ax,'Number of permutations');
    xlim(ax,paddedLimits([comparison.NullStatistics;comparison.MMD2]));
    title(ax,sprintf('Whole-specimen permutation test (p = %.4g)',comparison.PValue));
    legend(ax,'Location','northeast');
    grid(ax,'on');

    metrics = struct('SpecimensPerGroup',n,'ScansPerSpecimen',2, ...
        'ReferenceCorrelation',corrcoefValue(refMeans),'IncomingCorrelation',corrcoefValue(newMeans), ...
        'MMD2',comparison.MMD2,'Bandwidth',comparison.Bandwidth,'PValue',comparison.PValue, ...
        'NumPermutations',comparison.NumPermutations);
    result = demoSupport.result(mfilename,fig,metrics, ...
        'Two generated absorbance bands have matching marginal distributions and different correlations. Each point is the mean of two scans, and each permutation moves complete specimens.');
    result.Comparison = comparison;
    if demoSupport.showSteps(options.PauseBetweenSteps)
        disp(result.Metrics);
    end
end

function [scans,centroids,ids] = makeSpecimens(stream,n,rho,prefix)
    z = randn(stream,n,2);
    simulated = 1+.2*[z(:,1),rho*z(:,1)+sqrt(1-rho^2)*z(:,2)];
    scans = repelem(simulated,2,1)+.01*randn(stream,2*n,2);
    ids = repelem(prefix+(1:n)',2);
    centroids = .5*(scans(1:2:end,:)+scans(2:2:end,:));
end

function r = corrcoefValue(x)
    values = corrcoef(x);
    r = values(1,2);
end

function limits = paddedLimits(values)
    limits = [min(values) max(values)];
    limits = limits+[-1 1]*.06*diff(limits);
end
