function [aligned,info]=joinSpectra(plan,runIDs,X,options)
    %joinSpectra - Match measured spectra to planned runs by run ID
    %   [ALIGNED, INFO] = patworks.doe.joinSpectra(PLAN, RUNIDS, X) matches
    %   each measured spectrum (row of X, labelled by RUNIDS) to its planned
    %   run and returns the spectra in the standard order of PLAN.PhysicalRuns,
    %   ready for fitResponseSurface or asca. Use it instead of relying on row
    %   positions.
    %
    %   Inputs:
    %       PLAN   - struct from patworks.doe.design
    %       RUNIDS - run ID of each measured spectrum (text)
    %       X      - measured spectra, one row per RUNIDS entry
    %
    %   Options:
    %       Replicates - "error" (default; a run ID measured twice is an error)
    %                    or "mean" (average repeated measurements of a run)
    %
    %   Result:
    %       ALIGNED - one spectrum per planned run, in standard order
    %       INFO    - RunIDs, ReplicateCounts, ObservedRows (rows of X used
    %                 for each run), ReplicatePolicy
    %
    %   Notes:
    %       Missing or unplanned run IDs are errors.
    %
    %   Example:
    %       factors = patworks.doe.FactorSchema(["Temperature","pH"], Bounds=[20 80; 4 8]);
    %       plan = patworks.doe.design(factors, Replicates=2);
    %       sheet = patworks.doe.planRunSheet(plan);
    %       measured = rand(height(sheet), 50);   % spectra recorded in run order
    %       [X, info] = patworks.doe.joinSpectra(plan, sheet.RunID, measured);
    %       size(X)
    %
    %   See also design, planRunSheet, asca
    arguments
        plan (1,1) struct
        runIDs
        X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        options.Replicates {mustBeTextScalar,mustBeMember(options.Replicates,["error","mean"])} = "error"
    end
    if ~(isstring(runIDs) || iscellstr(runIDs) || ischar(runIDs))
        error('patworks:doe:RunIdentity','Measured run IDs must be explicit text labels.');
    end
    runIDs=reshape(string(runIDs),[],1); planned=plan.RunIDs;
    if ~ismatrix(X) || numel(runIDs)~=size(X,1) || any(ismissing(runIDs) | strlength(runIDs)==0)
        error('patworks:doe:RunIdentity','Each spectrum needs one nonempty measured run ID.');
    end
    if numel(unique(planned))~=numel(planned)
        error('patworks:doe:RunIdentity','Planned run IDs must be unique.');
    end
    [known,indices]=ismember(runIDs,planned);
    if any(~known)
        error('patworks:doe:ExtraRunID','Measured run IDs contain unplanned experiments.');
    end
    counts=accumarray(indices,1,[numel(planned),1]);
    if any(counts==0)
        error('patworks:doe:MissingRunID','Measured spectra are missing planned experiments.');
    end
    if any(counts>1) && string(options.Replicates)=="error"
        error('patworks:doe:DuplicateRunID','Choose an explicit measurement replicate policy for duplicate IDs.');
    end
    aligned=zeros(numel(planned),size(X,2)); rows=cell(numel(planned),1);
    for run=1:numel(planned)
        rows{run}=find(indices==run);
        aligned(run,:)=mean(double(X(rows{run},:)),1);
    end
    info=struct('RunIDs',planned,'ReplicateCounts',counts, ...
        'ObservedRows',{rows},'ReplicatePolicy',string(options.Replicates), ...
        'Order',"StandardOrder");
end
