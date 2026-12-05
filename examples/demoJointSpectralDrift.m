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
    limits = paddedLimits([refMeans(:);newMeans(:)]);
    [cloudFigure,ax] = patworks.plotting.setupFigure(FigSize=[6.4 6.0],Visible=options.Visible,Mode="scatter", ...
        XLabel="Band 1 absorbance (AU)",YLabel="Band 2 absorbance (AU)");
    hold(ax,'on');
    % @demo 1
    scatter(ax,refMeans(:,1),refMeans(:,2),30,colors(1,:),'o','filled','DisplayName','Reference');
    scatter(ax,newMeans(:,1),newMeans(:,2),32,colors(2,:),'s','LineWidth',1.1,'DisplayName','Incoming');
    % @end
    xlim(ax,limits);
    ylim(ax,limits);
    axis(ax,'square');
    patworks.plotting.internal.enableInteractiveLegend(ax,'Location','northwest');
    houseTitle(ax,"Band relationships by specimen", ...
        sprintf("Mean of two scans per specimen · %d reference and %d incoming specimens",n,n));

    demoSupport.observe(options.PauseBetweenSteps,cloudFigure);
    demoSupport.reviewStep(options.PauseBetweenSteps,2,"Read the joint drift statistic", ...
        "Inspect the two band measurements and the reference distribution from reassigning complete specimens.");
    % @demo 2
    comparison = patworks.monitoring.kernelTwoSampleTest(reference,incoming, ...
        ReferenceSpecimenIDs=refIDs,NewSpecimenIDs=newIDs,NumPermutations=399,Seed=223);
    % @end

    [testFigure,ax] = patworks.plotting.setupFigure(FigSize=[8.6 5.0],Visible=options.Visible,Mode="bar", ...
        XLabel="Squared maximum mean discrepancy",YLabel="Number of permutations");
    hold(ax,'on');
    histogram(ax,comparison.NullStatistics,22,'FaceColor',colors(1,:), ...
        'EdgeColor','white','DisplayName','Permuted labels');
    xline(ax,comparison.MMD2,'-','Color',colors(2,:),'LineWidth',2,'DisplayName','Observed');
    xlim(ax,paddedLimits([comparison.NullStatistics;comparison.MMD2]));
    patworks.plotting.internal.enableInteractiveLegend(ax,'Location','northeast');
    houseTitle(ax,"Whole-specimen permutation test", ...
        sprintf("MMD² %.3g · p = %.4g · %d permutations",comparison.MMD2,comparison.PValue,comparison.NumPermutations));

    metrics = struct('SpecimensPerGroup',n,'ScansPerSpecimen',2, ...
        'ReferenceCorrelation',corrcoefValue(refMeans),'IncomingCorrelation',corrcoefValue(newMeans), ...
        'MMD2',comparison.MMD2,'Bandwidth',comparison.Bandwidth,'PValue',comparison.PValue, ...
        'NumPermutations',comparison.NumPermutations);
    result = demoSupport.result(mfilename,[cloudFigure testFigure],metrics, ...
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

function houseTitle(ax,heading,detail)
    % Left-aligned bold title with a grey one-line subtitle (house style).
    [~,subtitleText] = title(ax,heading,detail);
    subtitleText.Color = [0.38 0.38 0.38];
    subtitleText.FontWeight = 'normal';
    ax.TitleHorizontalAlignment = 'left';
end

function limits = paddedLimits(values)
    limits = [min(values) max(values)];
    limits = limits+[-1 1]*.06*diff(limits);
end
