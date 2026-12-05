classdef PiecewiseSpectralRegistration < patworks.Transformer
    %PiecewiseSpectralRegistration - Align local peaks on a physical axis
    %   OBJ = PiecewiseSpectralRegistration(AnchorWindows=W,MaxShift=S)
    %   uses one peak in each of two or more ordered, disjoint windows.
    %   Each row of W holds the lower and upper physical coordinates.
    %   FIT learns reference peak positions on the mean calibration
    %   spectrum or on an explicit Reference. Supply Metadata.XAxis and
    %   Metadata.XAxisUnits at fit and prediction.
    %
    %   AnchorNames labels the windows. Polarity accepts "max" or "min"
    %   for each window. MinProminence is in spectral intensity units.
    %   Scalar settings apply to every anchor.
    %
    %   [Z,D] = REGISTER(FITTED,X,Metadata=M) returns the aligned spectra,
    %   matched positions, physical displacements and per-anchor status.
    %   A failed row is NaN and D.ValidRows identifies successful rows.
    %   TRANSFORM raises an error if any anchor cannot be identified.
    %
    %   See also SpectralRegistration, patworks.plotting.plotSpectralRegistration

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
            if ~obj.IsFitted, error('patworks:NotFitted','Fit the registration first.'); end
            names = obj.Schema.getFeatureNamesOut();
            names = names(obj.Support);
        end

        function metadata = transformMetadata(obj,metadata)
            %transformMetadata - Propagate the supported axis, names and units
            if ~obj.IsFitted, error('patworks:NotFitted','Fit the registration first.'); end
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
