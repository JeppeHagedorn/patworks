function [indices,kernel,edges,ends] = exportWindow(item,width)
    % One array of padding indices, one local stencil, and optional
    % polynomial endpoint stencils. Zero in the index map denotes zero pad.
    % ENDS are the output channels a derivative sets to exactly zero.
    edges = [];
    ends = [];
    mode = item.PaddingMode;
    switch string(class(item))
        case "patworks.preprocessing.SavGol"
            if item.Dimension~=2
                error('patworks:io:UnsupportedExport', ...
                    'SavGol across samples needs neighbouring rows. Use Dimension=2 for spectra.');
            end
            w = item.Window;
            left = floor((w-1)/2);
            if mode=="interp" && width<w
                if item.Derivative>0
                    error('patworks:io:UnsupportedExport','The derivative window exceeds the input width.');
                end
                mode = "nearest";
            end
            % Probe the native linear operation on a local basis, independent
            % of spectrum length. No calibration rows or fitting are involved.
            h = floor(w/2);
            response = patworks.preprocessing.internal.savitzkyGolayCore( ...
                eye(w+2),w,item.PolyOrder,item.Derivative,mode,item.Derivative==0);
            start = h+1-left;
            kernel = response(start:start+w-1,h+1).';
            if mode=="interp"
                edges = [response(1:w,1:h),response(end-w+1:end,end-h+1:end)];
                mode = "nearest";
            end
        case "patworks.preprocessing.MeanFilter"
            kernel = ones(1,item.Window)/item.Window;
            left = floor(item.Window/2);
        case "patworks.preprocessing.NorrisWilliamsDerivative"
            kernel = fliplr(item.Kernel);
            left = floor((numel(kernel)-1)/2);
        case "patworks.preprocessing.SIMCADerivative"
            if mode~="crop"
                error('patworks:io:UnsupportedExport','SIMCADerivative requires crop padding for finite output.');
            end
            kernel = item.FilterCoefficients;
            indices = 1:width;
            return
        otherwise
            error('patworks:io:UnsupportedExport','Unknown spectral filter.');
    end
    right = numel(kernel)-left-1;
    indices = patworks.preprocessing.internal.padRows(1:width,left,right,mode);
    ends = patworks.preprocessing.internal.derivativeZeros(kernel,mode,width);
end
