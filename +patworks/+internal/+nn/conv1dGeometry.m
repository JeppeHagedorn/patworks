function [outputLength, padLeft, padRight] = conv1dGeometry(inputLength, kernelSize, stride, dilation, padding)
    %conv1dGeometry - Output length and zero padding of a 1-D convolution
    %   [LOUT,PL,PR] = conv1dGeometry(L,K,STRIDE,DILATION,PADDING) for
    %   PADDING "same" pads so that LOUT = ceil(L/STRIDE), the odd extra
    %   zero on the right (as TensorFlow and Deep Learning Toolbox); for
    %   "valid" there is no padding and LOUT = floor((L-E)/STRIDE)+1 with
    %   the dilated kernel extent E = (K-1)*DILATION+1. LOUT < 1 means the
    %   input is too short.
    extent = (kernelSize - 1) * dilation + 1;
    if padding == "same"
        outputLength = ceil(inputLength / stride);
        total = max((outputLength - 1) * stride + extent - inputLength, 0);
        padLeft = floor(total / 2);
        padRight = total - padLeft;
    else
        outputLength = floor((inputLength - extent) / stride) + 1;
        padLeft = 0;
        padRight = 0;
    end
end
