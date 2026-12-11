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
        % The library goes through the same operator as the scans: embedded
        % in the full channel grid, centred, smoothed, differentiated,
        % smoothed, cropped to the library channels and re-centred.
        S = centeredGradient(embedLibrary(S,vars,p,axis),opts.SpectralWindow);
        S = S(:,vars);
        S = S-mean(S,2);
    end
    model = fit(patworks.regression.CLS(Algorithm="ls",PureSpectra=S,NJobs=1),S);
    used = 1:p;
    if opts.SpectralMethod=="direct", used=vars; end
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
    if opts.SpectralMethod=="centered-gradient"
        change = centeredGradient(change,opts.SpectralWindow);
    end
    Z = change;
    if opts.SpectralMethod=="centered-gradient"
        Z = change(:,vars);
        Z = Z-mean(Z,2);
    end
    scores = nan(n,size(S,1));
    scores(keep,:) = model.predict(Z);
    badScore = keep & any(~isfinite(scores),2);
    scans.Status(badScore) = "unresolved component score";
    scores(badScore,:) = NaN;
end

function D = centeredGradient(D,window)
    % Centre each row, LOESS-smooth (window > 1), differentiate along the
    % channels (unit spacing) and smooth again.
    D = D-mean(D,2);
    if window>1
        D = smoothdata(D,2,'loess',window);
    end
    D = gradient(D);
    if window>1
        D = smoothdata(D,2,'loess',window);
    end
end

function F = embedLibrary(S,vars,p,axis)
    % Place the library columns on the full channel grid: linear
    % interpolation between library channels (on the physical axis when
    % given, else on channel indices) and the end values held constant
    % outside the library range.
    if numel(vars)==p
        F = S;
        return
    end
    if isempty(axis)
        x = 1:p;
    else
        x = axis;
    end
    F = interp1(x(vars),S.',x,'linear').';
    if size(F,1)~=size(S,1)
        F = reshape(F,size(S,1),p);
    end
    F(:,1:vars(1)-1) = repmat(S(:,1),1,vars(1)-1);
    F(:,vars(end)+1:p) = repmat(S(:,end),1,p-vars(end));
end
