classdef SpectralRegistration < patworks.Transformer
    %SpectralRegistration - Correct a constant axis shift of each spectrum against a reference
    %   OBJ = patworks.adaptation.SpectralRegistration(MaxShift=S) creates a
    %   registration step. FITTED = fit(OBJ,X,Metadata=M) takes the mean
    %   calibration spectrum as the reference; transform(FITTED,X,Metadata=M)
    %   finds, for each spectrum, the shift within +/-S axis units that best
    %   matches the reference and resamples the spectrum at the shifted axis.
    %   M must hold XAxis and XAxisUnits (a SpectralData with axis units
    %   supplies them). Use it when whole spectra are shifted along the axis
    %   (wavelength calibration drift); use PiecewiseSpectralRegistration when
    %   the shift varies along the axis, and XAxisInterpolator to put two
    %   instruments on a common grid.
    %
    %   Options:
    %       MaxShift       - largest shift searched, in axis units (default 1)
    %       Reference      - reference spectrum, one value per variable (default
    %                        []: the mean calibration spectrum)
    %       SearchPoints   - coarse grid of shifts tried before refinement (default 21)
    %       ShiftTolerance - tolerance of the refined shift, axis units (default 1e-5)
    %
    %   Properties:
    %       ReferenceSpectrum - reference used
    %       InputAxis, OutputAxis, AxisUnits - fitted axis, cropped output axis, units
    %
    %   [Z,D] = register(FITTED,X,Metadata=M) also returns, per spectrum,
    %   D.Shifts (axis units), D.Objective (profile mismatch) and D.AtBoundary
    %   (shift at +/-MaxShift: widen the search), plus D.OutputAxis.
    %
    %   Notes:
    %       The output drops MaxShift axis units at each end, so it has fewer
    %       variables; nothing is extrapolated. A positive shift means the
    %       spectrum is read at axis + shift (its features sat at higher values).
    %       Shifts are found on mean-centred, unit-length profiles; intensities
    %       keep their units. Prediction must use the fitted axis and units.
    %       A constant spectrum raises patworks:adaptation:NoSpectralStructure.
    %
    %   Example:
    %       x = 1000:2:1200;
    %       X = exp(-(x - [1100; 1103; 1097]).^2/200);   % one band, shifted 0, +3, -3 nm
    %       m = struct('XAxis', x, 'XAxisUnits', "nm");
    %       reg = fit(patworks.adaptation.SpectralRegistration(MaxShift=5), X, Metadata=m);
    %       [Z, D] = register(reg, X, Metadata=m);
    %       D.Shifts
    %
    %   See also PiecewiseSpectralRegistration, XAxisInterpolator,
    %   patworks.io.FeatureSchema
    properties (SetAccess=private)
        MaxShift = 1
        Reference = []
        SearchPoints = 21
        ShiftTolerance = 1e-5
        ReferenceSpectrum = []
        InputAxis = []
        OutputAxis = []
        AxisUnits = ""
    end
    properties (Access=private)
        Support = []
        OutputNames = []
        ReferenceProfile = []
    end
    methods
        function obj=SpectralRegistration(options)
            arguments
                options.MaxShift (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1
                options.Reference {mustBeNumeric,mustBeReal,mustBeFinite} = []
                options.SearchPoints (1,1) {mustBeNumeric,mustBeReal,mustBeFinite, ...
                    mustBeInteger,mustBeGreaterThanOrEqual(options.SearchPoints,3)} = 21
                options.ShiftTolerance (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBePositive} = 1e-5
            end
            obj.MaxShift=double(options.MaxShift);
            obj.Reference=double(options.Reference);
            obj.SearchPoints=double(options.SearchPoints);
            obj.ShiftTolerance=double(options.ShiftTolerance);
        end
        function [output,diagnostics]=register(obj,X,options)
            %REGISTER - Return aligned spectra and physical shift diagnostics
            %   [Z,D] = REGISTER(OBJ,X,Metadata=M) uses the fitted reference
            %   without learning from any prediction row or supplied label.
            arguments
                obj
                X {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
            end
            X=obj.validateTransformInput(X);
            [output,diagnostics]=obj.alignRows(X,options.Metadata);
        end
        function metadata=transformMetadata(obj,metadata)
            %transformMetadata - Return cropped coordinates and variable names
            %   M = transformMetadata(OBJ,M) preserves physical axis units.
            arguments
                obj
                metadata (1,1) {mustBeA(metadata,'struct')}
            end
            obj.checkMetadata(metadata);
            metadata.XAxis=obj.OutputAxis;
            metadata.XAxisUnits=obj.AxisUnits;
            metadata.FeatureNames=obj.getFeatureNamesOut();
            if isfield(metadata,'FeatureUnits') && numel(metadata.FeatureUnits)==obj.NumFeaturesIn
                featureUnits=reshape(string(metadata.FeatureUnits),1,[]);
                metadata.FeatureUnits=featureUnits(obj.Support);
            end
        end
        function names=getFeatureNamesOut(obj,~)
            %getFeatureNamesOut - Return labels for retained output channels
            %   NAMES = getFeatureNamesOut(OBJ) follows the original axis.
            if ~obj.IsFitted, error('patworks:estimator:NotFitted','Fit registration first.'); end
            names=obj.OutputNames;
        end
    end
    methods (Access=protected)
        function obj=fitWithContextCore(obj,X,~,metadata)
            [axis,units]=context(metadata,size(X,2));
            obj.InputAxis=axis; obj.AxisUnits=units;
            obj.Support=axis>=min(axis)+obj.MaxShift & axis<=max(axis)-obj.MaxShift;
            if nnz(obj.Support)<3
                error('patworks:adaptation:RegistrationSupport', ...
                    'MaxShift leaves fewer than three supported output channels.');
            end
            obj.OutputAxis=axis(obj.Support);
            obj.NumFeaturesOut=numel(obj.OutputAxis);
            if isempty(obj.Reference)
                obj.ReferenceSpectrum=mean(X,1);
            elseif isvector(obj.Reference) && numel(obj.Reference)==size(X,2)
                obj.ReferenceSpectrum=reshape(obj.Reference,1,[]);
            else
                error('patworks:adaptation:RegistrationReference', ...
                    'Reference must contain one value per calibration channel.');
            end
            obj.ReferenceProfile=unitProfile(obj.ReferenceSpectrum(obj.Support));
            if isfield(metadata,'FeatureNames') && numel(metadata.FeatureNames)==size(X,2)
                names=reshape(string(metadata.FeatureNames),1,[]);
                obj.OutputNames=names(obj.Support);
            else
                obj.OutputNames=compose("x_%g",obj.OutputAxis);
            end
        end
        function output=transformCore(obj,X)
            [output,~]=obj.alignRows(X,struct());
        end
        function output=transformWithContextCore(obj,X,metadata)
            [output,~]=obj.alignRows(X,metadata);
        end
    end
    methods (Access=private)
        function checkMetadata(obj,metadata)
            if ~obj.IsFitted, error('patworks:estimator:NotFitted','Fit registration first.'); end
            [axis,units]=context(metadata,obj.NumFeaturesIn);
            if ~isequal(axis,obj.InputAxis)
                error('patworks:adaptation:RegistrationAxis', ...
                    'Prediction coordinates must equal the fitted axis.');
            end
            if units~=obj.AxisUnits
                error('patworks:adaptation:RegistrationUnits','Prediction axis units changed.');
            end
        end
        function [output,diagnostics]=alignRows(obj,X,metadata)
            obj.checkMetadata(metadata);
            [axis,order]=sort(obj.InputAxis);
            values=X(:,order);
            grid=linspace(-obj.MaxShift,obj.MaxShift,obj.SearchPoints);
            output=zeros(size(X,1),obj.NumFeaturesOut);
            shifts=zeros(size(X,1),1); objectives=shifts;
            optimizer=optimset('Display','off','TolX',obj.ShiftTolerance);
            for row=1:size(X,1)
                unitProfile(values(row,:));
                objective=@(shift) mismatch(obj,axis,values(row,:),shift);
                coarse=arrayfun(objective,grid);
                [~,best]=min(coarse);
                lower=grid(max(1,best-1)); upper=grid(min(numel(grid),best+1));
                [refined,score]=fminbnd(objective,lower,upper,optimizer);
                [objectives(row),choice]=min([coarse(best),score]);
                candidates=[grid(best),refined]; shifts(row)=candidates(choice);
                output(row,:)=interp1(axis,values(row,:),insideAxis(obj.OutputAxis+shifts(row),axis),'linear');
            end
            diagnostics=struct('Shifts',shifts,'Objective',objectives, ...
                'AtBoundary',abs(shifts)>=obj.MaxShift-2*obj.ShiftTolerance, ...
                'XAxisUnits',obj.AxisUnits,'OutputAxis',obj.OutputAxis);
        end
        function score=mismatch(obj,axis,row,shift)
            shifted=interp1(axis,row,insideAxis(obj.OutputAxis+shift,axis),'linear');
            profile=unitProfile(shifted);
            score=sum((profile-obj.ReferenceProfile).^2);
        end
    end
end
function positions=insideAxis(positions,axis)
    % |shift| <= MaxShift keeps the supported channels inside the sorted axis
    % up to rounding ((0.1+4)-4 < 0.1): clamp that last ulp, which interp1
    % would otherwise answer with NaN.
    positions=min(max(positions,axis(1)),axis(end));
end
function [axis,units]=context(metadata,width)
    if ~isfield(metadata,'XAxis') || ~isfield(metadata,'XAxisUnits')
        error('patworks:adaptation:RegistrationAxis', ...
            'Registration requires Metadata.XAxis and XAxisUnits.');
    end
    axis=metadata.XAxis;
    if ~(ischar(metadata.XAxisUnits) || isstring(metadata.XAxisUnits))
        error('patworks:adaptation:RegistrationUnits','Supply a text physical axis unit.');
    end
    units=string(metadata.XAxisUnits);
    if ~isnumeric(axis) || ~isreal(axis) || ~isvector(axis) || ...
            numel(axis)~=width || any(~isfinite(axis)) || ...
            ~(all(diff(axis(:))>0) || all(diff(axis(:))<0))
        error('patworks:adaptation:RegistrationAxis', ...
            'XAxis must be a strictly monotone finite vector matching the spectra.');
    end
    if ~isscalar(units) || ismissing(units) || strlength(units)==0
        error('patworks:adaptation:RegistrationUnits','Supply one nonempty physical axis unit.');
    end
    axis=reshape(double(axis),1,[]);
end
function profile=unitProfile(values)
    profile=values-mean(values);
    magnitude=norm(profile);
    if magnitude==0 || ~isfinite(magnitude)
        error('patworks:adaptation:NoSpectralStructure', ...
            'A constant or nonfinite profile cannot define a spectral shift.');
    end
    profile=profile/magnitude;
end
