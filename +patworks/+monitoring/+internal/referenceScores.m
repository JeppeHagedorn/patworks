function [scans,scores,model,grid] = referenceScores(X,scans,ref,S,opts)
    %referenceScores - Apply a calibration intensity reference and library
    p = size(X,2); width = size(S,2);
    vars = opts.LibraryVariables;
    if isempty(vars), vars = 1:p; end
    validateattributes(vars,{'numeric'},{'real','finite','vector','integer','>=',1,'<=',p});
    vars = reshape(double(vars),1,[]);
    if numel(vars)~=width || any(diff(vars)<=0)
        error('patworks:monitoring:RunGrid','Map each library channel to an ordered, distinct input column.');
    end
    axis = opts.ScanAxis; libAxis = opts.LibraryAxis;
    if xor(isempty(axis),isempty(libAxis))
        error('patworks:monitoring:RunGrid','Supply both physical axes or use channel indices.');
    end
    basis = "channel indices only";
    if ~isempty(axis)
        validateattributes(axis,{'numeric'},{'real','finite','vector','numel',p});
        validateattributes(libAxis,{'numeric'},{'real','finite','vector','numel',width});
        axis = reshape(double(axis),1,[]); libAxis = reshape(double(libAxis),1,[]);
        if ~(all(diff(axis)>0) || all(diff(axis)<0)) || ~isequal(axis(vars),libAxis)
            error('patworks:monitoring:RunGrid','Physical axis coordinates or orientation disagree. Align the library first.');
        end
        basis = "verified coordinates";
    end
    grid = struct('LibraryVariables',vars,'ScanAxis',axis,'LibraryAxis',libAxis, ...
        'Basis',basis,'SpectralMethod',opts.SpectralMethod,'SpectralWindow',opts.SpectralWindow);
    if opts.SpectralWindow>p || (opts.SpectralMethod=="direct" && opts.SpectralWindow~=1) || ...
            (opts.SpectralMethod=="centered-gradient" && width<2)
        error('patworks:monitoring:RunPreprocessing','Check the spectral method, smoothing window and library width.');
    end
    if opts.SpectralMethod=="centered-gradient"
        % Library and scans go through one operator on the library support
        % (the LibraryVariables channels, at their channel positions):
        % centre, LOESS, gradient, LOESS, re-centre. Nothing outside the
        % library channels enters, so the two paths are identical.
        S = centeredGradient(S,vars,opts.SpectralWindow);
    end
    model = fit(patworks.regression.CLS(Algorithm="ls",PureSpectra=S,NJobs=1),S);
    used = vars;
    invalid = ~isfinite(X(:,used)) | X(:,used)<=0;
    if any(invalid(ref,:))
        error('patworks:monitoring:RunReference','Reference %s has unusable intensity at channel(s) %s.', ...
            scans.ScanID(ref),mat2str(used(invalid(ref,:))));
    end
    n = height(scans);
    scans.InvalidChannels = cell(n,1);
    bad = find(any(invalid,2));
    for k = reshape(bad,1,[])
        scans.InvalidChannels{k} = used(invalid(k,:));
    end
    scans.Status = repmat("scored",n,1);
    scans.Status(bad) = "invalid intensity";
    before = (1:n).'<ref;
    scans.Status(before) = "awaiting reference";
    scans.ReferenceScanID = repmat(scans.ScanID(ref),n,1);
    scans.ReferenceScanID(before) = missing;
    scans.ReferenceTime = repmat(scans.ScanTime(ref),n,1);
    scans.ReferenceTime(before) = missing;
    keep = scans.Status=="scored";
    X = X(:,used);
    reference = X(ref,:);
    ratio = X(keep,:)./reference;
    change = -log10(ratio);
    % Preserve finite log differences when a positive ratio over/underflows.
    [badr,badc] = find(~isfinite(change));
    if ~isempty(badr)
        source = find(keep);
        positions = sub2ind(size(change),badr,badc);
        change(positions) = reshape(log10(reference(badc)),[],1) ...
            -log10(X(sub2ind(size(X),source(badr),badc)));
    end
    Z = change;
    if opts.SpectralMethod=="centered-gradient"
        Z = centeredGradient(change,vars,opts.SpectralWindow);
    end
    scores = nan(n,size(S,1));
    scores(keep,:) = model.predict(Z);
    badScore = keep & any(~isfinite(scores),2);
    scans.Status(badScore) = "unresolved component score";
    scores(badScore,:) = NaN;
end

function D = centeredGradient(D,positions,window)
    % Centre each row, LOESS-smooth (window > 1, in channels), differentiate
    % with respect to the channel positions (central differences with the
    % true spacing, so non-contiguous channels are handled), smooth again
    % and re-centre.
    if isempty(D)
        return
    end
    D = D-mean(D,2);
    if window>1
        D = smoothdata(D,2,'loess',window,'SamplePoints',positions);
    end
    if size(D,1)==1
        D = gradient(D,positions);
    else
        [D,~] = gradient(D,positions,1);
    end
    if window>1
        D = smoothdata(D,2,'loess',window,'SamplePoints',positions);
    end
    D = D-mean(D,2);
end
