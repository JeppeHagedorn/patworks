function model = fitNetAnalyteSignal(reference,background,options)
    %fitNetAnalyteSignal - Fit a net analyte direction from reference and blanks
    %   M = patworks.detection.fitNetAnalyteSignal(R,B) projects the mean
    %   analyte-bearing reference spectrum away from the uncentered span
    %   of the background spectra. Rows are spectra, columns are channels.
    %   The mean reference has unit response on the resulting signal scale.
    %
    %   EvaluationBlanks=E estimates the NAS-SE denominator from spectra
    %   reserved independently of B. NumBackgroundComponents=K truncates
    %   the fitted SVD to K directions. The default uses numerical rank.
    %   Metadata describes the common wavelength grid of all three inputs.
    %
    %   See also patworks.detection.applyNetAnalyteSignal
    arguments
        reference
        background
        options.EvaluationBlanks = []
        options.NumBackgroundComponents double {mustBeInteger,mustBeNonnegative,mustBeFinite} = []
        options.Metadata (1,1) struct = struct()
    end
    reference = patworks.internal.matrix(reference);
    background = patworks.internal.matrix(background);
    width = size(reference,2);
    if size(background,2)~=width
        error('patworks:detection:NASWidth','Reference and background spectra must share a spectral grid.');
    end
    schema = [];
    if any(isfield(options.Metadata,{'XAxis','FeatureNames'}))
        schema = fit(patworks.io.FeatureSchema(),reference,Metadata=options.Metadata);
    end
    [~,singular,basis] = svd(background,'econ','vector');
    numericalRank = nnz(singular > max(size(background))*eps(max(singular)));
    count = options.NumBackgroundComponents;
    if isempty(count)
        count = numericalRank;
    elseif ~isscalar(count) || count>numericalRank
        error('patworks:detection:NASRank','Choose a scalar background rank between zero and %d.',numericalRank);
    end
    basis = basis(:,1:count);
    target = mean(reference,1);
    net = target-(target*basis)*basis.';
    % Reorthogonalize before normalizing a weak target in a strong background.
    net = net-(net*basis)*basis.';
    netNorm = norm(net);
    if netNorm<=max(size(background))*eps(norm(target)) || ~isfinite(netNorm)
        error('patworks:detection:UnresolvedNAS','The reference has no distinguishable net analyte direction.');
    end
    coefficient = (net/netNorm).'/netNorm;
    if any(~isfinite(coefficient))
        error('patworks:detection:UnresolvedNAS','The signal scale exceeds numeric range. Rescale the spectra.');
    end
    blankScores = zeros(0,1);
    blankRMS = NaN;
    status = "no evaluation blanks";
    if ~isempty(options.EvaluationBlanks)
        blanks = patworks.internal.matrix(options.EvaluationBlanks);
        if size(blanks,2)~=width
            error('patworks:detection:NASWidth','Evaluation blanks must have the same channels as the reference.');
        end
        blankScores = blanks*coefficient;
        blankRMS = norm(blankScores)/sqrt(size(blanks,1));
        rmsInputNorm = norm(blanks,'fro')/sqrt(size(blanks,1));
        roundoff = width*eps*rmsInputNorm*norm(coefficient);
        if ~isfinite(blankRMS) || ~isfinite(roundoff)
            error('patworks:detection:NASRange','Blank scores exceed numeric range. Rescale the spectra.');
        elseif blankRMS<=roundoff
            status = "blank error unresolved";
        else
            status = "available";
        end
    end
    model = struct('Kind',"NetAnalyteSignal",'Version',1,'NumFeatures',width, ...
        'FeatureSchema',schema,'BackgroundBasis',basis,'BackgroundRank',count, ...
        'BackgroundNumericalRank',numericalRank,'ReferenceSpectrum',target, ...
        'NetReferenceSpectrum',net,'Coefficients',coefficient, ...
        'ReferenceNetFraction',netNorm/norm(target),'EvaluationBlankScores',blankScores, ...
        'BlankRMS',blankRMS,'SignalToErrorStatus',status);
end
