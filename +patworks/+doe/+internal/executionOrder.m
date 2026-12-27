function [order,wholePlots]=executionOrder(codes,blocks,hard,layout,randomize,stream)
    %executionOrder - Order in which the runs of a plan are done
    %   [ORDER,WHOLEPLOTS] = executionOrder(CODES,BLOCKS,HARD,LAYOUT,RANDOMIZE,
    %   STREAM) returns the rows of a plan in the order of execution. CODES is
    %   the table of coded runs, BLOCKS holds one block label per run and HARD
    %   names the hard-to-change factors. LAYOUT comes from structuredLayout,
    %   or is [] for a plan without whole plots and block effects.
    %
    %   Without LAYOUT the runs of one block with the same hard-to-change
    %   setting are done together, in random order, and count as one whole
    %   plot; WHOLEPLOTS numbers them by first appearance. Without randomization
    %   the runs keep the standard order. WHOLEPLOTS is then [], as it is
    %   without hard-to-change factors.
    %
    %   With LAYOUT the whole plots are randomized inside the blocks and the
    %   runs inside the whole plots. Without randomization the runs are sorted
    %   by block, whole plot and standard order.
    %
    %   Only STREAM is used, and only when RANDOMIZE is true.
    %
    %   See also structuredLayout, patworks.doe.design, patworks.doe.planRunSheet
    if ~isempty(layout)
        order=structuredOrder(layout,randomize,stream);
        wholePlots=layout.WholePlots;
        return
    end
    order=(1:height(codes)).'; wholePlots=[];
    if randomize
        order=randomizedOrder(codes,blocks,hard,stream);
        wholePlots=settingPlots(codes,blocks,hard);
    end
end

function order=randomizedOrder(codes,blocks,hard,stream)
    labels=unique(blocks,'stable'); order=zeros(0,1);
    for block=1:numel(labels)
        rows=find(ismember(blocks,labels(block)));
        if isempty(hard)
            order=[order;rows(randperm(stream,numel(rows)))]; %#ok<AGROW>
        else
            settings=codes{rows,cellstr(hard)};
            [~,~,group]=unique(settings,'rows');
            groups=randperm(stream,max(group));
            for unit=groups
                members=rows(group==unit);
                order=[order;members(randperm(stream,numel(members)))]; %#ok<AGROW>
            end
        end
    end
end

function plots=settingPlots(codes,blocks,hard)
    % The groups of runs that randomizedOrder keeps together, by first
    % appearance: one whole plot per hard-to-change setting and block.
    plots=[];
    if isempty(hard), return; end
    [~,~,block]=unique(blocks,'stable');
    [~,~,plots]=unique([double(block),codes{:,cellstr(hard)}],'rows','stable');
end

function order=structuredOrder(layout,randomize,stream)
    n=numel(layout.Blocks); plots=layout.WholePlots;
    if isempty(plots), plots=layout.Blocks; end
    if ~randomize
        [~,order]=sortrows([layout.Blocks,plots,(1:n).']);
        return
    end
    order=zeros(0,1);
    for block=1:max(layout.Blocks)
        units=unique(plots(layout.Blocks==block));
        if numel(units)>1, units=units(randperm(stream,numel(units))); end
        for unit=reshape(units,1,[])
            rows=find(plots==unit);
            order=[order;rows(randperm(stream,numel(rows)))]; %#ok<AGROW>
        end
    end
end
