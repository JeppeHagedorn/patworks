function out = wrapOutput(Y, source, metadataOut)
    %wrapOutput - Return SpectralData when the output columns are spectral
    %   OUT = wrapOutput(Y,SOURCE,M) returns Y unchanged when SOURCE is empty
    %   or the transformed metadata M carries no axis of matching width
    %   (projections, scores). Otherwise it returns SOURCE with Y as its
    %   spectra and M.XAxis as its axis.
    %
    %   See also patworks.internal.unwrapData, patworks.SpectralData/withX
    out = Y;
    if isempty(source) || ~isnumeric(Y) || size(Y, 1) ~= source.NumSamples
        return
    end
    axis = [];
    if isstruct(metadataOut) && isfield(metadataOut, 'XAxis')
        axis = metadataOut.XAxis;
    end
    if numel(axis) == size(Y, 2) && size(Y, 2) > 0
        out = source.withX(Y, axis);
    end
end
