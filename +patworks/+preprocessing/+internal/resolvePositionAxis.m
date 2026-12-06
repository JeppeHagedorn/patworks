function [coordinates, useAxis] = resolvePositionAxis(units, userAxis, metadata, nFeatures, mismatchID)
    %resolvePositionAxis - Axis and position units of a step at fit time
    %   [COORDS,USEAXIS] = resolvePositionAxis(UNITS,XAXIS,M,P,ID) decides
    %   how a step that takes spectral positions (Start, End, Point) reads
    %   them when it is fitted on P variables with metadata M.
    %
    %   COORDS is XAXIS when the user gave it (error ID when it does not hold
    %   P values). Otherwise, when the positions are axis values, it is
    %   M.XAxis if that holds one finite real value per variable (from
    %   SpectralData or a Pipeline); else empty. USEAXIS is true when the
    %   positions are axis values:
    %       "index" - never (1-based variable indices; M.XAxis is not read)
    %       "axis"  - always; error patworks:preprocessing:NoAxis when there
    %                 is no axis with one value per variable
    %       "auto"  - when an axis is available
    %
    %   See also patworks.preprocessing.RangeSelector,
    %   patworks.preprocessing.BandNormalizer
    arguments
        units (1,1) string
        userAxis double
        metadata (1,1) struct
        nFeatures (1,1) double
        mismatchID (1,1) string
    end
    if ~isempty(userAxis)
        if numel(userAxis) ~= nFeatures
            error(mismatchID, ...
                'XAxis must contain one value per spectral variable (%d).', nFeatures);
        end
        coordinates = reshape(double(userAxis), 1, []);
    elseif units == "index"
        coordinates = zeros(1, 0);
    else
        coordinates = dataAxis(metadata, nFeatures);
    end
    switch units
        case "index"
            useAxis = false;
        case "axis"
            if isempty(coordinates)
                error('patworks:preprocessing:NoAxis', ...
                    ['Units="axis" needs an axis with one value per variable (%d): ' ...
                    'give XAxis, or fit on SpectralData or with Metadata.XAxis.'], nFeatures);
            end
            useAxis = true;
        otherwise
            useAxis = ~isempty(coordinates);
            if useAxis && isempty(userAxis) && isequal(coordinates, 1:nFeatures)
                % SpectralData without a real axis carries 1:p. There axis
                % values and indices coincide, so keep index rules (negative
                % End counts from the end, values past the end are clipped).
                useAxis = false;
                coordinates = zeros(1, 0);
            end
    end
end

function coordinates = dataAxis(metadata, nFeatures)
    coordinates = zeros(1, 0);
    if ~isfield(metadata, 'XAxis')
        return
    end
    value = metadata.XAxis;
    if isnumeric(value) && isreal(value) && isvector(value) && ...
            numel(value) == nFeatures && all(isfinite(value))
        coordinates = reshape(double(value), 1, []);
    end
end
