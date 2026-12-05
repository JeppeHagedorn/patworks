function [aligned,info]=joinSpectra(plan,runIDs,X,options)
    %joinSpectra - Align measured spectra by explicit experiment identity
    %   ALIGNED = joinSpectra(PLAN,runIDs,X) matches one measured spectrum
    %   per unique planned RunID and returns spectra in standard plan order.
    %   Missing, extra or duplicate IDs are errors; position is not identity.
    %
    %   ALIGNED = joinSpectra(...,Replicates="mean") explicitly averages
    %   repeated measured spectra for each RunID. This measurement policy
    %   differs from separately planned replicate runs with distinct IDs.
    %
    %   [ALIGNED,INFO] = joinSpectra(...) also returns measurement counts
    %   and original measurement row indices for every standard-order run.
    %
    %   See also design, planRunSheet, exportPlan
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
