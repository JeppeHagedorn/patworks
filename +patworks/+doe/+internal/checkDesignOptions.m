function [hard,structured]=checkDesignOptions(family,schema,options)
    %checkDesignOptions - Whether the options of design go together
    %   [HARD,STRUCTURED] = checkDesignOptions(FAMILY,SCHEMA,OPTIONS) checks the
    %   options of patworks.doe.design that depend on each other or on the
    %   family. HARD is a string row with the hard-to-change factors.
    %   STRUCTURED says whether whole plots or block effects belong to the plan.
    %
    %   Errors: patworks:doe:FamilyOption, patworks:doe:HardToChange,
    %   patworks:doe:WholePlots, patworks:doe:Blocks,
    %   patworks:doe:AvoidDuplicates, patworks:doe:FactorNames and
    %   patworks:doe:PotentialTerms.
    %
    %   See also patworks.doe.design, structuredLayout
    optimal=any(family==["d-optimal","i-optimal"]);
    checkFamilyOptions(family,schema,options);
    hard=hardFactors(schema,options.HardToChange);
    structured=checkStructure(family,optimal,schema,hard,options);
    checkPotential(structured,options);
end

function checkFamilyOptions(family,schema,options)
    % An option that would change nothing is refused, not ignored.
    if options.FoldOver && family~="plackett-burman"
        error('patworks:doe:FamilyOption','FoldOver applies to Family="plackett-burman" only.');
    end
    if ~isempty(options.FakeFactors) && family~="definitive-screening"
        error('patworks:doe:FamilyOption','FakeFactors applies to Family="definitive-screening" only.');
    end
    if options.HypercubeCriterion=="maximin" && family~="latin-hypercube"
        error('patworks:doe:FamilyOption', ...
            'HypercubeCriterion="maximin" applies to Family="latin-hypercube" only.');
    end
    if ~isempty(options.PotentialTerms) && family=="i-optimal"
        error('patworks:doe:FamilyOption', ...
            ['PotentialTerms applies to Family="d-optimal" only: the i-optimal criterion is ' ...
            'the prediction variance of the stated model, whatever other terms are possible.']);
    elseif ~isempty(options.PotentialTerms) && family~="d-optimal"
        error('patworks:doe:FamilyOption','PotentialTerms applies to Family="d-optimal" only.');
    end
    if options.MixturePoints~="auto" && (~any(family==["mixture","d-optimal","i-optimal"]) || ...
            ~any(schema.Types=="mixture") || ~isempty(options.Candidates))
        error('patworks:doe:FamilyOption', ...
            ['MixturePoints applies to "mixture", "d-optimal" and "i-optimal" designs with ' ...
            'mixture factors and without Candidates.']);
    end
end

function hard=hardFactors(schema,hard)
    if ~(isstring(hard) || ischar(hard) || iscellstr(hard) || iscategorical(hard) || ...
            isnumeric(hard) && isempty(hard))
        error('patworks:doe:HardToChange','HardToChange must be a list of factor names.');
    end
    hard=reshape(string(hard),1,[]);
    if any(ismissing(hard)) || ~all(ismember(hard,schema.Names)) || numel(unique(hard))~=numel(hard)
        error('patworks:doe:HardToChange','Declare unique known hard-to-change factor names.');
    end
end

function structured=checkStructure(family,optimal,schema,hard,options)
    % Whether whole plots or block effects belong to the plan, and whether the
    % options that describe them go together.
    numbered=~isempty(options.NumWholePlots); hasPlots=numbered || ~isempty(options.WholePlots);
    hasEffects=options.BlockEffects~="none";
    structured=hasPlots || hasEffects;
    if hasPlots && family=="latin-hypercube"
        error('patworks:doe:WholePlots', ...
            ['A Latin hypercube gives every run its own setting of every factor, so runs ' ...
            'cannot share a whole plot. Use a d-optimal or i-optimal design with NumWholePlots.']);
    end
    if numbered && ~isempty(options.WholePlots)
        error('patworks:doe:WholePlots','Give NumWholePlots or WholePlots, not both.');
    end
    if hasPlots && isempty(hard)
        error('patworks:doe:WholePlots', ...
            ['Whole plots need HardToChange: the factors that keep one setting in each ' ...
            'whole plot.']);
    end
    if numbered && ~optimal
        error('patworks:doe:WholePlots', ...
            ['NumWholePlots needs a d-optimal or i-optimal design. Give WholePlots labels for ' ...
            'Family="%s".'],family);
    end
    if hasEffects && ~hasPlots && ~isempty(hard)
        if optimal
            remedy="Give NumWholePlots, or WholePlots labels.";
        elseif family=="latin-hypercube"
            remedy="Leave HardToChange out: a Latin hypercube has no whole plots.";
        else
            remedy="Give WholePlots labels.";
        end
        error('patworks:doe:WholePlots', ...
            'The plan would be made for blocks only, although %s is hard to change. %s', ...
            strjoin(hard,", "),remedy);
    end
    if ~hasPlots && options.WholePlotVarianceRatio~=1
        error('patworks:doe:WholePlots', ...
            'WholePlotVarianceRatio needs NumWholePlots or WholePlots.');
    end
    if hasEffects && isempty(options.Blocks)
        error('patworks:doe:Blocks','BlockEffects needs Blocks, one label per run.');
    end
    if options.BlockEffects~="random" && options.BlockVarianceRatio~=1
        error('patworks:doe:Blocks','BlockVarianceRatio needs BlockEffects="random".');
    end
    if structured && optimal && options.Replicates>1
        error('patworks:doe:WholePlots', ...
            ['With whole plots or block effects the search chooses repeats itself; raise ' ...
            'NumRuns or NumWholePlots instead of Replicates.']);
    end
    if structured && optimal && isequal(options.AvoidDuplicates,true)
        error('patworks:doe:AvoidDuplicates', ...
            ['With whole plots or block effects the search needs repeated runs; leave ' ...
            'AvoidDuplicates out.']);
    end
    if hasPlots && any(schema.Names=="WholePlot")
        error('patworks:doe:FactorNames', ...
            'A factor of a plan with whole plots cannot be named WholePlot, a run-sheet column.');
    end
end

function checkPotential(structured,options)
    % Terms that are only possible, next to the other options.
    if isempty(options.PotentialTerms)
        if options.PriorSD~=1
            error('patworks:doe:PotentialTerms','PriorSD needs PotentialTerms.');
        end
    elseif structured
        error('patworks:doe:PotentialTerms', ...
            ['PotentialTerms cannot be combined with whole plots or BlockEffects. Leave these ' ...
            'options out, or put the terms into the stated model. Blocks and HardToChange ' ...
            'alone are allowed; they restrict only the execution order.']);
    end
end
