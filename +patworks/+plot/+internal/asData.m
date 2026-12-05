function d = asData(input, axis)
    %asData - Accept SpectralData or a numeric matrix (with an optional axis)
    arguments
        input
        axis = []
    end
    if isa(input, 'patworks.SpectralData')
        d = input;
    elseif isnumeric(input) && ismatrix(input)
        d = patworks.SpectralData(input, Axis=axis);
    else
        error('patworks:plot:Data', 'Supply a patworks.SpectralData or a numeric matrix.');
    end
end
