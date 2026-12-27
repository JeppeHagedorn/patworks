function plots = assignWholePlots(numPlots, blocks, fixedRuns, hardCodes)
    %assignWholePlots - Divide the runs of a plan over a given number of whole plots
    %   PLOTS = assignWholePlots(NUMPLOTS, BLOCKS, FIXEDRUNS, HARDCODES) returns
    %   the number 1..NUMPLOTS of the whole plot of every run, as a column.
    %   BLOCKS holds the block number 1, 2, ... of every run. No whole plot is
    %   empty and none crosses a block. NUMPLOTS lies between the number of
    %   blocks and the number of runs.
    %
    %   FIXEDRUNS lists the runs that are already decided and HARDCODES their
    %   coded hard-to-change settings, one row per run. Runs of one whole plot
    %   share these settings.
    %
    %   Whole plots per block: one each, then every further one goes to the
    %   block with the most runs per whole plot (ties: the first). Runs per
    %   whole plot: as equal as possible, the larger ones first. The decided
    %   runs are placed first, each in the first whole plot of its block that
    %   has its setting and room, else in the first empty one; the other runs
    %   fill what is left in order.
    %
    %   Error: patworks:doe:WholePlots when the decided runs do not fit.
    %
    %   See also runLabels, structuredCandidates, patworks.doe.design
    numBlocks = max(blocks);
    sizes = accumarray(blocks, 1);
    share = ones(numBlocks, 1);
    for extra = 1:numPlots - numBlocks
        [~, b] = max(sizes./share);
        share(b) = share(b) + 1;
    end
    plots = zeros(numel(blocks), 1);
    before = 0;
    for b = 1:numBlocks
        number = (1:share(b)).';
        room = floor(sizes(b)/share(b)) + double(number <= mod(sizes(b), share(b)));
        setting = NaN(share(b), size(hardCodes, 2));         % NaN: still empty
        for k = reshape(find(blocks(fixedRuns) == b), 1, [])
            same = all(abs(setting - hardCodes(k, :)) <= 1e-9, 2);
            w = find(same & room > 0, 1);
            if isempty(w), w = find(isnan(setting(:, 1)), 1); end
            if isempty(w)
                error('patworks:doe:WholePlots', ...
                    ['The forced and center runs do not fit into %d whole plots with one ' ...
                    'hard-to-change setting each; raise NumWholePlots or give WholePlots.'], ...
                    numPlots);
            end
            setting(w, :) = hardCodes(k, :);
            room(w) = room(w) - 1;
            plots(fixedRuns(k)) = before + w;
        end
        free = blocks == b & plots == 0;
        plots(free) = before + repelem(number, room);
        before = before + share(b);
    end
end
