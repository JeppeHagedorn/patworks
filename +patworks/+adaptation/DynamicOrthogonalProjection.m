classdef DynamicOrthogonalProjection < patworks.Transformer
    %DynamicOrthogonalProjection - Remove instrument effects estimated without paired standards (DOP)
    %   OBJ = patworks.adaptation.DynamicOrthogonalProjection(NumComponents=K)
    %   creates a dynamic orthogonal projection (DOP) step. FITTED =
    %   fit(OBJ,XNEW,YNEW,Metadata=struct('XSource',XCAL,'YSource',YCAL)) takes a
    %   few samples measured under the new conditions (secondary instrument)
    %   with reference values, XNEW and YNEW, and the original calibration
    %   spectra and responses, XCAL and YCAL. For each new sample it estimates
    %   the spectrum it would have given on the primary instrument (a virtual
    %   standard, by kernel regression of XCAL on YCAL) and learns the K main
    %   directions of the new-minus-virtual differences. transform(FITTED,X)
    %   removes those directions from any spectrum: refit the model on the
    %   transformed calibration spectra and transform every spectrum you
    %   predict. Use it when no sample was measured on both instruments; use
    %   TransferOrthogonalProjection when you have paired standards.
    %
    %   Options:
    %       NumComponents - directions removed (default 2; at most the number of
    %                       new samples)
    %       KernelScale   - Gaussian kernel scale in response units (default []:
    %                       Silverman's rule 1.06*std(YCAL)*m^(-1/5) for m
    %                       calibration samples; 1 when YCAL is constant)
    %
    %   Properties:
    %       EffectiveKernelScale - kernel scale used
    %       VirtualStandards     - estimated primary-instrument spectra of the new samples
    %       XLoadings             - p-by-K orthonormal removed directions P;
    %                              transform returns X*(I - P*P')
    %       SingularValues       - singular values of the difference matrix
    %       SourceProvided       - false when fit had no Metadata.XSource (identity)
    %
    %   Notes:
    %       The new-minus-virtual differences are not centred, so their mean
    %       (a systematic offset between the conditions) is removed too.
    %       One response only. A wide kernel blurs the response into the
    %       differences, and DOP then removes analyte signal; keep KernelScale
    %       small relative to the response range. Refit as new reference values
    %       arrive. A SpectralData XNEW supplies YNEW; XNEW and XCAL may have
    %       different numbers of rows. Without Metadata.XSource, fit warns
    %       and the step returns spectra unchanged; without YSource it errors.
    %       Zeaiter, Roger and Bellon-Maurel (2006), Chemom. Intell. Lab. Syst.
    %       80, 227-235. Guide: docs/CALIBRATION_TRANSFER.md.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       cal = d.role("calibration");                       % instrument 1
    %       new = d.role("transfer").where("Instrument", 2);   % 40 assayed tablets
    %       dop = patworks.adaptation.DynamicOrthogonalProjection(NumComponents=2);
    %       dop = fit(dop, new, Metadata=struct('XSource', cal.X, 'YSource', cal.Y));
    %       model = fit(patworks.regression.PLS(NumComponents=4), transform(dop, cal));
    %       test2 = d.role("test").where("Instrument", 2);
    %       rmsep = patworks.metrics.rmse(test2.Y, predict(model, transform(dop, test2)))
    %
    %   See also TransferOrthogonalProjection, patworks.preprocessing.EPO,
    %   patworks.regression.DomainInvariantPLS

    properties (SetAccess = private)
        NumComponents = 2 % Maximum number of projected directions
        KernelScale = [] % Requested kernel scale, empty for automatic
        EffectiveKernelScale = [] % Kernel width used in the fit
        VirtualStandards = [] % Estimated calibration-condition spectra
        XLoadings = [] % Orthonormal p-by-K projected directions
        SingularValues = [] % Singular values of the difference matrix
        SourceProvided = false % Whether calibration spectra were supplied
    end

    methods
        function obj = DynamicOrthogonalProjection(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.KernelScale = []
            end
            width = options.KernelScale;
            if ~isempty(width) && ~(isnumeric(width) && isscalar(width) && ...
                    isreal(width) && isfinite(width) && width > 0)
                error('patworks:adaptation:InvalidKernelWidth', ...
                    'KernelScale must be empty or a positive finite scalar.');
            end
            obj.NumComponents = double(options.NumComponents);
            obj.KernelScale = double(width);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, y, metadata)
            obj.XLoadings = zeros(size(X, 2), 0);
            obj.SingularValues = zeros(0, 1);
            obj.VirtualStandards = [];
            obj.EffectiveKernelScale = [];
            obj.SourceProvided = isfield(metadata, 'XSource') && ...
                ~isempty(metadata.XSource);
            if ~obj.SourceProvided
                warning('patworks:adaptation:MissingSource', ...
                    'XSource is absent; the transformer will act as identity.');
                return
            end
            source = patworks.internal.matrix(metadata.XSource);
            if size(source, 2) ~= size(X, 2)
                error('patworks:adaptation:SourceWidth', ...
                    'Metadata.XSource must have the spectral width of X.');
            end
            y = responseVector(y, size(X, 1), 'MissingResponses', ...
                'Responses for the new-condition spectra');
            if ~isfield(metadata, 'YSource')
                error('patworks:adaptation:MissingSourceResponses', ...
                    'Metadata.YSource must hold one response per XSource row.');
            end
            sourceY = responseVector(metadata.YSource, size(source, 1), ...
                'MissingSourceResponses', 'Metadata.YSource');
            if obj.NumComponents > size(X, 1)
                error('patworks:adaptation:TooManyComponents', ...
                    'NumComponents cannot exceed the number of new-condition samples.');
            end
            width = obj.KernelScale;
            if isempty(width)
                width = 1.06*std(sourceY)*numel(sourceY)^(-1/5);
                if ~(width > 0)
                    width = 1;
                end
            end
            obj.EffectiveKernelScale = width;
            logWeights = -(y - sourceY.').^2 / (2*width^2);
            weights = exp(logWeights - max(logWeights, [], 2));
            weights = weights ./ sum(weights, 2);
            obj.VirtualStandards = weights*source;
            [obj.XLoadings, obj.SingularValues] = ...
                patworks.adaptation.internal.differenceBasis( ...
                X - obj.VirtualStandards, obj.NumComponents);
        end

        function Y = transformCore(obj, X)
            Y = X - (X*obj.XLoadings)*obj.XLoadings.';
        end
    end
end

function y = responseVector(y, count, reason, label)
    if isempty(y)
        error(['patworks:adaptation:' reason], ...
            '%s must be supplied.', label);
    end
    if ~(isnumeric(y) || islogical(y)) || ~isreal(y) || ...
            ~(isvector(y) || isempty(y)) || numel(y) ~= count || any(~isfinite(y))
        error('patworks:adaptation:InvalidResponses', ...
            '%s must be a finite real vector with one value per spectrum.', label);
    end
    y = double(y(:));
end
