function layout=structuredLayout(schema,runs,rows,n,hard,options)
    %structuredLayout - Block and whole plot of every run of a structured plan
    %   LAYOUT = structuredLayout(SCHEMA,RUNS,ROWS,N,HARD,OPTIONS) numbers the
    %   blocks and the whole plots of a plan with N runs. RUNS is the table of
    %   the runs that are already known and ROWS their places in the standard
    %   order. HARD names the hard-to-change factors. OPTIONS are the options of
    %   patworks.doe.design; Blocks, BlockEffects, NumWholePlots and WholePlots
    %   are used.
    %
    %   LAYOUT is a scalar struct with
    %       Blocks     - block number 1, 2, ... of every run
    %       WholePlots - whole-plot number of every run; [] for a plan with
    %                    block effects only
    %       FixedRows  - ROWS
    %
    %   Errors: patworks:doe:Blocks and patworks:doe:WholePlots when the labels
    %   do not fit the runs or each other.
    %
    %   See also assignWholePlots, runLabels, executionOrder, optimalRuns
    codes=schema.encode(runs); codes=codes{:,:};
    codes=codes(:,ismember(schema.Names,hard));
    labels=options.Blocks;
    if isempty(labels), labels=ones(n,1); end
    blocks=patworks.doe.internal.runLabels(labels,n,"Blocks");
    layout=struct('Blocks',blocks,'WholePlots',[],'FixedRows',rows);
    if options.BlockEffects~="none" && max(blocks)<2
        error('patworks:doe:Blocks','BlockEffects needs at least two different block labels.');
    end
    if ~isempty(options.NumWholePlots)
        numPlots=double(options.NumWholePlots);
        if numPlots<max(blocks) || numPlots>n
            error('patworks:doe:WholePlots', ...
                ['NumWholePlots is %d, but %d runs in %d blocks need at least one whole plot ' ...
                'per block and at most one per run.'],numPlots,n,max(blocks));
        end
        layout.WholePlots=patworks.doe.internal.assignWholePlots(numPlots,blocks,rows,codes);
    elseif ~isempty(options.WholePlots)
        labels=options.WholePlots;
        if numel(labels)~=n
            error('patworks:doe:WholePlots', ...
                'WholePlots has %d labels for %d runs; give one per run in standard order.', ...
                numel(labels),n);
        end
        plots=patworks.doe.internal.runLabels(labels,n,"WholePlots");
        if max(plots)<2
            error('patworks:doe:WholePlots','WholePlots needs at least two different labels.');
        end
        names=reshape(string(labels),[],1);
        for plot=1:max(plots)
            members=plots==plot; name=names(find(members,1));
            if any(blocks(members)~=blocks(find(members,1)))
                error('patworks:doe:WholePlots', ...
                    ['Whole plot %s has runs in more than one block. Give the whole plots of ' ...
                    'different blocks different labels.'],name);
            end
            settings=codes(plots(rows)==plot,:);
            if any(max(settings,[],1)-min(settings,[],1)>1e-9)
                error('patworks:doe:WholePlots', ...
                    ['The runs of whole plot %s have different settings of %s. WholePlots ' ...
                    'follows the standard order, the row order of PhysicalRuns.'], ...
                    name,strjoin(hard,", "));
            end
        end
        layout.WholePlots=plots;
    end
end
