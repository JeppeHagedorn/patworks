function model = fitNetAnalyteSignal(reference,background,options)
    %fitNetAnalyteSignal - Fit a net analyte signal (NAS) detector from references and blanks
    %   M = patworks.detection.fitNetAnalyteSignal(R, B) removes from the mean
    %   reference spectrum R everything that the blank (background) spectra B
    %   can explain, and keeps the remaining net analyte direction. Its scale
    %   is set so that the mean reference gives a signal of 1. Score new
    %   spectra with applyNetAnalyteSignal. Use it when you have spectra of
    %   the analyte and of analyte-free backgrounds but no concentration
    %   series; use PLS when you have a calibration set with reference values.
    %
    %   Inputs:
    %       R - spectra containing the analyte (rows = spectra)
    %       B - background (blank) spectra on the same variables; their
    %           uncentered span is projected out
    %
    %   Options:
    %       EvaluationBlanks        - blank spectra kept apart from B, used to
    %                                 estimate the signal noise (BlankRMS) and
    %                                 hence SignalToError ([] = not available)
    %       NumBackgroundComponents - number of background directions K
    %                                 ([] = the numerical rank of B)
    %       Metadata                - struct with XAxis or FeatureNames; records
    %                                 the variable identities, checked when
    %                                 applying (struct())
    %
    %   Result (struct M):
    %       Coefficients         - P-by-1 vector; signal = X*Coefficients
    %       NetReferenceSpectrum - the net analyte part of the mean reference
    %       ReferenceNetFraction - norm of that part relative to the reference
    %                              (small = analyte hidden by the background)
    %       BackgroundBasis, BackgroundRank, BackgroundNumericalRank
    %       BlankRMS, EvaluationBlankScores, SignalToErrorStatus
    %       ReferenceSpectrum, NumFeatures, FeatureSchema, Kind, Version
    %
    %   Notes:
    %       The background is not centred: an offset common to all blanks is
    %       part of the background. Guide: docs/TARGET_DETECTION.md.
    %
    %   References:
    %       Lorber, A. (1986). Error propagation and figures of merit for
    %         quantification by solving matrix equations. Anal. Chem. 58,
    %         1167-1172.
    %       Lorber, A., Faber, K. and Kowalski, B.R. (1997). Net analyte signal
    %         calculation in multivariate calibration. Anal. Chem. 69, 1620-1626.
    %       The background is the span of blank spectra rather than of the other
    %       analytes' pure spectra.
    %
    %   Example:
    %       rng(1); x = linspace(0, 1, 50);
    %       background = [ones(1, 50); x; x.^2];
    %       analyte = exp(-((x - 0.5)/0.08).^2);
    %       blanks = rand(20, 3)*background;
    %       references = analyte + rand(5, 3)*background;
    %       holdout = rand(10, 3)*background + 1e-3*randn(10, 50);
    %       M = patworks.detection.fitNetAnalyteSignal(references, blanks, EvaluationBlanks=holdout);
    %       R = patworks.detection.applyNetAnalyteSignal(M, 0.2*analyte + rand(4, 3)*background);
    %       disp([R.Signal R.SignalToError])
    %
    %   See also patworks.detection.applyNetAnalyteSignal,
    %   patworks.detection.spectralSimilarity, patworks.regression.PLS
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
