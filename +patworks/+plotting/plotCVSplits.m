function [fig,view] = plotCVSplits(source,sampleCount,options)
    %plotCVSplits - Show which samples are in training and test in each CV split
    %   Lower-level drawing function used by the inspectors; for a standard
    %   figure use patworks.plot.splits (one design) or patworks.plot.
    %   cvSchemes (several designs). FIG = patworks.plotting.plotCVSplits(
    %   SPLITS, N) draws a grid of the N samples by split, colored training,
    %   test or unused, with the test coverage of every sample below.
    %
    %   Inputs:
    %       SPLITS - struct array from makeSplits, or a crossValidate /
    %                nestedValidate result (its stored splits are used)
    %       N      - number of samples (not needed with a result)
    %
    %   Options:
    %       InnerOf      - show the inner splits of outer split J of a nested
    %                      result (default 0: outer splits)
    %       SplitIndices - splits to draw (default: all, or 80 evenly spaced
    %                      from the first to the last when there are more)
    %       Groups       - group of each sample (default from the result);
    %                      a group is "shared" when it is in both training
    %                      and test of one split
    %       Labels       - class of each sample, drawn as an extra row
    %       SampleIDs    - names along the sample axis
    %       Visible      - "on" (default) or "off"
    %
    %   Result:
    %       FIG  - the figure
    %       VIEW - AssignmentAxes, CoverageAxes, SplitSummary and TestCounts
    %              (all splits), RoleCodes (0 unused, 1 training, 2 test,
    %              3 gap in a time plan)
    %
    %   Example:
    %       d = patworks.datasets.load("beer"); cal = d.role("calibration");
    %       s = patworks.modelSelection.makeSplits(cal.NumSamples, NumFolds=5);
    %       [fig, view] = patworks.plotting.plotCVSplits(s, cal.NumSamples, Visible="off");
    %       view.SplitSummary
    %
    %   See also patworks.plot.splits, patworks.plot.cvSchemes, patworks.modelSelection.makeSplits
    arguments
        source struct
        sampleCount = []
        options.InnerOf (1,1) double {mustBeInteger,mustBeNonnegative,mustBeFinite} = 0
        options.SplitIndices = []
        options.SampleIDs = []
        options.Groups = savedGroups(source)
        options.Labels = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    [splits,n,heading] = readPlan(source,sampleCount,options.InnerOf);
    [splits,testCounts] = patworks.modelSelection.internal.validateSplits(splits,n);
    nSplits = numel(splits);
    selected = selectSplits(options.SplitIndices,nSplits);
    [~,~,ids] = levels(options.SampleIDs,n,"SampleIDs");
    [groupNames,groupCodes] = levels(options.Groups,n,"Groups");
    [classNames,classCodes] = levels(options.Labels,n,"Labels");

    trainCount = reshape(arrayfun(@(s)numel(s.TrainIndices),splits),[],1);
    testCount = reshape(arrayfun(@(s)numel(s.TestIndices),splits),[],1);
    summary = table((1:nSplits)',trainCount,testCount,n-trainCount-testCount, ...
        'VariableNames',{'Split','TrainCount','TestCount','UnusedCount'});
    hasRepeats = all(isfield(splits,{'Repeat','Fold'})) && ...
        all(arrayfun(@(s)positiveIndex(s.Repeat) && positiveIndex(s.Fold),splits));
    if hasRepeats
        summary.Repeat = reshape([splits.Repeat],[],1);
        summary.Fold = reshape([splits.Fold],[],1);
    end
    if ~isempty(groupCodes)
        summary.SharedGroups = reshape(arrayfun(@(s)numel(intersect( ...
            groupCodes(s.TrainIndices),groupCodes(s.TestIndices))),splits),[],1);
    end
    hasGap = isfield(splits,'GapIndices');
    if hasGap
        summary.GapCount = reshape(arrayfun(@(s)numel(s.GapIndices),splits),[],1);
        summary.UnusedCount = summary.UnusedCount-summary.GapCount;
    end
    roles = zeros(numel(selected),n,'uint8');
    for row = 1:numel(selected)
        split = splits(selected(row));
        roles(row,split.TrainIndices) = 1;
        roles(row,split.TestIndices) = 2;
        if hasGap, roles(row,split.GapIndices) = 3; end
    end

    S = patworks.plotting.Style;
    tab = patworks.plotting.internal.colorMap('tab10');
    colors = [0.91 0.92 0.93;tab(1:2,:)];
    roleNames = ["Unused","Training","Test"];
    if hasGap
        roleNames(end+1) = "Gap";
        colors(end+1,:) = tab(5,:);
    end
    extraPanels = ~isempty(groupCodes) + ~isempty(classCodes);
    fig = figure('Name','Cross-validation splits','Visible',options.Visible, ...
        'NumberTitle','off','Color','white','DefaultAxesColorOrder',tab, ...
        'Colormap',patworks.plotting.internal.colorMap('viridis'));
    patworks.plotting.internal.lightFigure(fig);
    fig.Position(3:4) = [1020,490+100*extraPanels];
    layout = tiledlayout(fig,4+extraPanels,1,'TileSpacing','compact','Padding','compact');
    gridAxes = nexttile(layout,[3 1]);
    imagesc(gridAxes,roles);
    patworks.plotting.internal.styleAxes(gridAxes,Mode="image",Compact=true);
    colormap(gridAxes,colors);
    clim(gridAxes,[-0.5 numel(roleNames)-0.5]);
    ylim(gridAxes,[0.5 numel(selected)+0.5]);
    gridAxes.YDir = 'reverse';
    ylabel(gridAxes,'Split','FontName',S.FontName);
    splitTicks = tickIndices(numel(selected),12);
    yticks(gridAxes,splitTicks);
    if hasRepeats
        labeled = selected(splitTicks);
        yticklabels(gridAxes,"R"+summary.Repeat(labeled)+" / F"+summary.Fold(labeled));
        ylabel(gridAxes,'Repeat / fold','FontName',S.FontName);
    else
        yticklabels(gridAxes,string(selected(splitTicks)));
    end
    if numel(selected)~=nSplits
        heading = heading+" ("+numel(selected)+" of "+nSplits+" shown)";
    end
    title(gridAxes,heading,'FontName',S.FontName,'FontWeight','bold');
    hold(gridAxes,'on');
    markers = gobjects(1,numel(roleNames));
    for i = 1:numel(roleNames)
        markers(i) = plot(gridAxes,NaN,NaN,'s','MarkerSize',8.5, ...
            'MarkerEdgeColor',[.35 .37 .38],'MarkerFaceColor',colors(i,:));
    end
    legend(gridAxes,markers,roleNames,'FontName',S.FontName, ...
        'Location','northoutside','Orientation','horizontal','Box','off');
    panels = gridAxes;
    groupAxes = gobjects(0);
    classAxes = gobjects(0);
    if ~isempty(groupCodes)
        groupAxes = annotationPanel(layout,groupNames,groupCodes,"Group",tab(4,:));
        panels(end+1) = groupAxes;
    end
    if ~isempty(classCodes)
        classAxes = annotationPanel(layout,classNames,classCodes,"Class",tab(3,:));
        panels(end+1) = classAxes;
    end
    coverageAxes = nexttile(layout);
    patworks.plotting.internal.styleAxes(coverageAxes,Mode="spectral",Compact=true);
    hCov = plot(coverageAxes,1:n,testCounts,'.-','Color',tab(1,:), ...
        'LineWidth',1.2,'MarkerSize',9);
    tipRows = {'Original row',(1:n).'};
    if ~isempty(ids), tipRows(end+1,:) = {'Sample ID',ids}; end
    patworks.plotting.internal.attachDataTips(hCov,tipRows, ...
        XLabel='Row',YLabel='Test appearances');
    ylabel(coverageAxes,{'Test','appearances'},'FontName',S.FontName);
    limit = max(1,max(testCounts));
    ylim(coverageAxes,[-0.15*limit,1.15*limit]);
    yticks(coverageAxes,unique(round(linspace(0,limit,min(4,limit+1)))));
    panels(end+1) = coverageAxes;
    linkaxes(panels,'x');
    xlim(gridAxes,[0.5 n+0.5]);
    rowTicks = tickIndices(n,12);
    for ax = panels
        xticks(ax,rowTicks);
        ax.TickLabelInterpreter = 'none';
        ax.Box = 'on';
    end
    set(panels(1:end-1),'XTickLabel',[]);
    if isempty(ids)
        xlabel(coverageAxes,'Original sample row');
    else
        xticklabels(coverageAxes,ids(rowTicks));
        xlabel(coverageAxes,'Sample ID in original row order');
    end
    view = struct('AssignmentAxes',gridAxes,'CoverageAxes',coverageAxes, ...
        'GroupAxes',groupAxes,'ClassAxes',classAxes,'SplitIndices',selected, ...
        'RoleCodes',roles,'RoleNames',roleNames, ...
        'TestCounts',testCounts,'SplitSummary',summary,'SampleIDs',ids);
end

function groups = savedGroups(source)
    groups = [];
    if isscalar(source) && isfield(source,'TestCounts') && isfield(source,'Groups')
        groups = source.Groups;
    end
end

function flag = positiveIndex(value)
    flag = isnumeric(value) && isscalar(value) && isreal(value) && ...
        isfinite(value) && value>=1 && value==fix(value);
end

function [splits,n,heading] = readPlan(source,n,innerOf)
    heading = "Cross-validation splits";
    if isscalar(source) && isfield(source,'TestCounts')
        count = numel(source.TestCounts);
        if ~isempty(n) && ~(isnumeric(n) && isscalar(n) && n==count)
            error('patworks:plotting:CVSampleCount','Sample count disagrees with the saved result.');
        end
        n = count;
        if innerOf>0
            if ~isfield(source,'InnerSplitsOriginal') || innerOf>numel(source.InnerSplitsOriginal)
                error('patworks:plotting:CVInnerFold','InnerOf must identify an outer fold in a nested result.');
            end
            splits = source.InnerSplitsOriginal{innerOf};
            heading = "Inner validation within outer split "+innerOf;
        elseif isfield(source,'OuterSplits')
            splits = source.OuterSplits;
            heading = "Outer validation splits";
        elseif isfield(source,'Splits') && ~isempty(source.Splits)
            splits = source.Splits;
        else
            splits = legacyPlan(source);
        end
    else
        if innerOf>0
            error('patworks:plotting:CVInnerFold','InnerOf requires a completed nestedValidate result.');
        end
        if isempty(n)
            error('patworks:plotting:CVSampleCount','Supply the full sample count for explicit split arrays.');
        end
        splits = source;
    end
    validateattributes(n,{'numeric'},{'scalar','real','finite','integer','>=',2});
    n = double(n);
end

function splits = legacyPlan(source)
    splits = patworks.modelSelection.internal.legacyValidationSplits(source,numel(source.TestCounts));
    if isempty(splits)
        error('patworks:plotting:CVUnstoredSplits', ...
            'This result lacks exact split membership. Supply the original split array and sample count.');
    end
end

function selected = selectSplits(request,count)
    if isempty(request)
        selected = tickIndices(count,80);
        return
    end
    validateattributes(request,{'numeric'},{'vector','integer','positive','finite','real','<=',count});
    selected = double(request(:).');
    if numel(unique(selected))~=numel(selected)
        error('patworks:plotting:CVDuplicateSplits','SplitIndices must contain distinct split numbers.');
    end
end

function ticks = tickIndices(n,maxTicks)
    ticks = unique(round(linspace(1,n,min(n,maxTicks))));
end

function [names,codes,labels] = levels(value,n,name)
    codes = patworks.modelSelection.internal.splitLabelCodes(value,n,name);
    labels = string(value(:));
    names = strings(0,1);
    if ~isempty(codes)
        first = accumarray(codes,(1:n)',[],@min);
        names = labels(first);
    end
end

function ax = annotationPanel(layout,names,codes,label,color)
    ax = nexttile(layout);
    patworks.plotting.internal.styleAxes(ax,Mode="spectral",Compact=true);
    h = plot(ax,1:numel(codes),codes,'.','Color',color,'MarkerSize',10);
    patworks.plotting.internal.attachDataTips(h,{char(label),names(codes)}, ...
        XLabel='Original row',YLabel='Code');
    ticks = tickIndices(numel(names),5);
    yticks(ax,ticks);
    yticklabels(ax,names(ticks));
    ylim(ax,[0.5 numel(names)+0.5]);
    ylabel(ax,label,'FontName',patworks.plotting.Style.FontName);
end
