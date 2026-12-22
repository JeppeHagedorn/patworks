function method = defaultLimitMethod()
    %defaultLimitMethod - T² and Q limit rule of exportModel and exportBundle
    %   METHOD = defaultLimitMethod() is the default of their LimitMethod
    %   option. It is set here only; the help and the guides state it.
    %
    %   See also patworks.io.exportModel, patworks.io.exportBundle
    method = "parametric";
end
