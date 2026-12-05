function [values,multivariate] = diagnosticTarget(data,target)
    %diagnosticTarget - Select a one-based target from diagnostic values
    arguments
        data {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
        target (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger} = 1
    end
    if ~ismatrix(data)
        error('patworks:plotting:InvalidData','Diagnostic values must be vectors or matrices.');
    end
    multivariate = ~isvector(data);
    if ~multivariate
        values = double(data(:));
        return
    end
    index = target;
    if index<0
        index = size(data,2)+index+1;
    end
    if index<1 || index>size(data,2)
        error('patworks:plotting:InvalidTarget','TargetIndex is outside the response matrix.');
    end
    values = double(data(:,index));
end
