classdef PiecewiseSpectralRegistration < patworks.Transformer
    %PiecewiseSpectralRegistration - Align spectra on peaks whose shift varies along the axis
    %   OBJ = patworks.adaptation.PiecewiseSpectralRegistration(AnchorWindows=W,MaxShift=S)
    %   creates a registration step anchored on one peak in each window. FITTED
    %   = fit(OBJ,X,Metadata=M) locates the anchor peaks of the mean calibration
    %   spectrum; transform(FITTED,X,Metadata=M) finds the same peaks in each
    %   spectrum (each within +/-S axis units of its reference position),
    %   interpolates the displacement linearly between anchors and resamples the
    %   spectrum so its peaks sit at the reference positions. M must hold XAxis
    %   and XAxisUnits (a SpectralData with axis units supplies them). Use it
    %   when the shift differs across the spectrum; use SpectralRegistration
    %   for one constant shift per spectrum.
    %
    %   Options:
    %       AnchorWindows - N-by-2 [low high] axis ranges, N >= 2, disjoint and in
    %                       increasing order, each with one anchor peak (required)
    %       MaxShift      - largest peak displacement, axis units (default 1); the
    %                       output also drops MaxShift at each end of the axis
    %       Polarity      - "max" (default) for peaks or "min" for dips; scalar or
    %                       one per window
    %       MinProminence - smallest peak prominence, intensity units (default 0);
    %                       scalar or one per window
    %       AnchorNames   - window names (default "Anchor 1", "Anchor 2", ...)
    %       Reference     - reference spectrum, one value per variable (default
    %                       []: the mean calibration spectrum)
    %
    %   Properties:
    %       ReferencePositions - anchor positions on the reference (axis units)
    %       ReferenceSpectrum  - reference used
    %       InputAxis, OutputAxis, AxisUnits - fitted axis, cropped output axis, units
    %
    %   [Z,D] = register(FITTED,X,Metadata=M) returns NaN rows instead of an
    %   error for spectra whose anchors are not found, and D with
    %   ObservedPositions, Displacements, AnchorStatus ("matched", "missing",
    %   "outside-bound" or "ambiguous"), CandidatePositions, ValidRows,
    %   ReferencePositions, AnchorNames, OutputAxis and XAxisUnits.
    %
    %   Notes:
    %       transform raises patworks:adaptation:UnresolvedAnchor when any anchor
    %       is missing or ambiguous in any row; use register to find those rows.
    %       Beyond the outer anchors the displacement stays constant.
    %
    %   Example:
    %       x = 1000:1200;
    %       band = @(c) exp(-(x - c).^2/50);
    %       X = [band(1050) + band(1150); band(1052) + band(1153); band(1048) + band(1149)];
    %       m = struct('XAxis', x, 'XAxisUnits', "nm");
    %       reg = patworks.adaptation.PiecewiseSpectralRegistration(AnchorWindows=[1030 1070; 1130 1170], MaxShift=5);
    %       reg = fit(reg, X, Metadata=m);
    %       [Z, D] = register(reg, X, Metadata=m);
    %       D.Displacements
    %
    %   See also SpectralRegistration, XAxisInterpolator,
    %   patworks.plotting.plotSpectralRegistration

    properties (SetAccess = private)
        AnchorWindows = []
        AnchorNames = strings(1,0)
        Polarity = strings(1,0)
        MinProminence = []
        MaxShift = 1
        Reference = []
        ReferenceSpectrum = []
        ReferencePositions = []
        InputAxis = []
        OutputAxis = []
        AxisUnits = ""
    end
    properties (Access = private)
        Schema
        Support = []
        Order = []
        WindowIndices = {}
    end

    methods
        function obj = PiecewiseSpectralRegistration(options)
            arguments
                options.AnchorWindows (:,2) double {mustBeReal,mustBeFinite} = zeros(0,2)
                options.AnchorNames string = strings(1,0)
                options.MaxShift (1,1) double {mustBeReal,mustBeFinite,mustBePositive} = 1
                options.Polarity string {mustBeMember(options.Polarity,["max","min"])} = "max"
                options.MinProminence double {mustBeReal,mustBeFinite,mustBeNonnegative} = 0
                options.Reference {mustBeNumeric,mustBeReal,mustBeFinite} = []
            end
            windows = options.AnchorWindows;
            n = size(windows,1);
            if n < 2 || any(windows(:,1)>=windows(:,2)) || any(windows(2:end,1)<=windows(1:end-1,2))
                error('patworks:adaptation:AnchorWindows', ...
                    'Supply at least two disjoint anchor windows in increasing physical order.');
            end
            names = options.AnchorNames;
            if isempty(names), names = "Anchor " + (1:n); end
            if ~isvector(names) || numel(names)~=n || any(ismissing(names) | strlength(strtrim(names))==0) || ...
                    numel(unique(names))~=n
                error('patworks:adaptation:AnchorNames','Supply one distinct name per anchor window.');
            end
            obj.AnchorWindows = windows;
            obj.AnchorNames = reshape(names,1,[]);
            obj.Polarity = perAnchor(options.Polarity,n);
            obj.MinProminence = perAnchor(options.MinProminence,n);
            obj.MaxShift = options.MaxShift;
            obj.Reference = double(options.Reference);
        end

        function [output,details] = register(obj,X,options)
            %REGISTER - Inspect matches and return NaN for unresolved rows
            %   [Z,D] = REGISTER(OBJ,X,Metadata=M) retains the original row
            %   order. CandidatePositions lists peaks meeting MinProminence.
            arguments
                obj
                X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Metadata (1,1) struct = struct()
            end
            X = obj.validateTransformInput(X);
            [output,details] = obj.alignRows(X,options.Metadata,false);
        end

        function names = getFeatureNamesOut(obj,~)
            %getFeatureNamesOut - Return the fitted names on common support
            if ~obj.IsFitted, error('patworks:estimator:NotFitted','Fit the registration first.'); end
            names = obj.Schema.getFeatureNamesOut();
            names = names(obj.Support);
        end

        function metadata = transformMetadata(obj,metadata)
            %transformMetadata - Propagate the supported axis, names and units
            if ~obj.IsFitted, error('patworks:estimator:NotFitted','Fit the registration first.'); end
            metadata = obj.Schema.transformMetadata(metadata);
            metadata.XAxis = obj.OutputAxis;
            metadata.FeatureNames = obj.getFeatureNamesOut();
            if isfield(metadata,'FeatureUnits') && numel(metadata.FeatureUnits)==obj.NumFeaturesIn
                metadata.FeatureUnits = metadata.FeatureUnits(obj.Support);
            end
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj,X,~,metadata)
            [obj.Schema,obj.InputAxis,obj.AxisUnits] = patworks.internal.fitSpectralSchema(X,metadata);
            [axis,obj.Order] = sort(obj.InputAxis);
            obj.Support = obj.InputAxis>=axis(1)+obj.MaxShift & obj.InputAxis<=axis(end)-obj.MaxShift;
            obj.OutputAxis = obj.InputAxis(obj.Support);
            obj.NumFeaturesOut = numel(obj.OutputAxis);
            if obj.NumFeaturesOut < 3
                error('patworks:adaptation:RegistrationSupport', ...
                    'MaxShift must leave at least three common output channels.');
            end
            if isempty(obj.Reference)
                obj.ReferenceSpectrum = mean(X,1);
            elseif isvector(obj.Reference) && numel(obj.Reference)==obj.NumFeaturesIn
                obj.ReferenceSpectrum = reshape(obj.Reference,1,[]);
            else
                error('patworks:adaptation:RegistrationReference','Supply one reference value per channel.');
            end
            reference = obj.ReferenceSpectrum(obj.Order);
            n = size(obj.AnchorWindows,1);
            obj.WindowIndices = cell(1,n);
            obj.ReferencePositions = zeros(1,n);
            for k = 1:n
                window = obj.AnchorWindows(k,:);
                ix = find(axis>=window(1) & axis<=window(2));
                if numel(ix)<3 || window(1)<axis(1) || window(2)>axis(end)
                    error('patworks:adaptation:AnchorWindows', ...
                        'Window "%s" must lie on the axis and contain at least three channels.',obj.AnchorNames(k));
                end
                obj.WindowIndices{k} = ix;
                [locations,plateau] = peaksInWindow(axis(ix),reference(ix),obj.Polarity(k),obj.MinProminence(k));
                [position,status] = matchPeak(locations,plateau,true(size(locations)));
                if status~="matched"
                    error('patworks:adaptation:ReferenceAnchor','Reference anchor "%s" is %s.',obj.AnchorNames(k),status);
                end
                obj.ReferencePositions(k) = position;
            end
        end

        function output = transformCore(obj,X)
            output = obj.transformWithContextCore(X,struct());
        end

        function output = transformWithContextCore(obj,X,metadata)
            output = obj.alignRows(X,metadata,true);
        end
    end

    methods (Access = private)
        function [output,details] = alignRows(obj,X,metadata,strict)
            obj.Schema.transformMetadata(metadata);
            axis = obj.InputAxis(obj.Order);
            nr = size(X,1);
            na = numel(obj.AnchorNames);
            output = NaN(nr,obj.NumFeaturesOut);
            if nargout>1
                positions = NaN(nr,na);
                statuses = strings(nr,na);
                candidates = cell(nr,na);
            end
            % Beyond the outer anchors the displacement stays constant.
            interpolationAxis = min(max(obj.OutputAxis,obj.ReferencePositions(1)),obj.ReferencePositions(end));
            for row = 1:nr
                spectrum = X(row,obj.Order);
                positionsRow = NaN(1,na);
                for k = 1:na
                    ix = obj.WindowIndices{k};
                    [locations,plateau] = peaksInWindow(axis(ix),spectrum(ix),obj.Polarity(k),obj.MinProminence(k));
                    allowed = abs(locations-obj.ReferencePositions(k))<=obj.MaxShift;
                    [positionsRow(k),status] = matchPeak(locations,plateau,allowed);
                    if strict && status~="matched"
                        error('patworks:adaptation:UnresolvedAnchor', ...
                            'Row %d, anchor "%s": %s.',row,obj.AnchorNames(k),status);
                    end
                    if nargout>1
                        statuses(row,k) = status;
                        candidates{row,k} = locations;
                    end
                end
                if nargout>1, positions(row,:) = positionsRow; end
                if any(isnan(positionsRow)), continue; end
                displacement = interp1(obj.ReferencePositions,positionsRow-obj.ReferencePositions, ...
                    interpolationAxis,'linear');
                output(row,:) = interp1(axis,spectrum,obj.OutputAxis+displacement,'linear');
            end
            if nargout>1
                details = struct('AnchorNames',obj.AnchorNames,'ReferencePositions',obj.ReferencePositions, ...
                    'ObservedPositions',positions,'Displacements',positions-obj.ReferencePositions, ...
                    'AnchorStatus',statuses,'CandidatePositions',{candidates}, ...
                    'ValidRows',all(statuses=="matched",2),'OutputAxis',obj.OutputAxis,'XAxisUnits',obj.AxisUnits);
            end
        end
    end
end

function values = perAnchor(values,count)
    if isscalar(values)
        values = repmat(values,1,count);
    elseif isvector(values) && numel(values)==count
        values = reshape(values,1,[]);
    else
        error('patworks:adaptation:AnchorSettings','Supply a scalar or one value per anchor.');
    end
end

function [locations,plateau] = peaksInWindow(axis,spectrum,polarity,minProminence)
    if polarity=="min", spectrum = -spectrum; end
    isPeak = islocalmax(spectrum,'MinProminence',minProminence,'FlatSelection','all');
    isPeak([1 end]) = false;
    ix = find(isPeak);
    locations = axis(ix);
    plateau = spectrum(ix)==spectrum(ix-1) | spectrum(ix)==spectrum(ix+1);
    % Refine sharp maxima using a quadratic through three physical
    % coordinates. The spacings can differ on an irregular grid.
    sharp = ix(~plateau);
    left = axis(sharp)-axis(sharp-1);
    right = axis(sharp+1)-axis(sharp);
    slopeLeft = (spectrum(sharp)-spectrum(sharp-1))./left;
    slopeRight = (spectrum(sharp+1)-spectrum(sharp))./right;
    curvature = (slopeRight-slopeLeft)./(left+right);
    locations(~plateau) = axis(sharp)-(slopeLeft+curvature.*left)./(2*curvature);
end

function [position,status] = matchPeak(locations,plateau,allowed)
    position = NaN;
    if isempty(locations)
        status = "missing";
    elseif ~any(allowed)
        status = "outside-bound";
    elseif nnz(allowed)>1 || any(plateau(allowed))
        status = "ambiguous";
    else
        status = "matched";
        position = locations(allowed);
    end
end
