function reportStep(progressFcn, info)
    %reportStep - Tell the caller of a calculation how far it is
    %   reportStep(FCN, INFO) calls STOP = FCN(INFO) with the scalar struct INFO.
    %   It does nothing when FCN is empty. directSearch calls it after every
    %   round; searchRuns and bestByChance describe the fields for their user.
    %
    %   Errors: patworks:doe:SearchStopped when FCN returns true. There is no
    %   partial result: it would depend on the clock and could not be repeated.
    %   patworks:doe:ProgressFcn when FCN is no function handle or returns a
    %   value that is not one logical value.
    %
    %   See also reportPass, directSearch, searchRuns
    if isempty(progressFcn), return; end
    if ~isa(progressFcn, 'function_handle')
        error('patworks:doe:ProgressFcn', 'ProgressFcn must be a function handle.');
    end
    stop = progressFcn(info);
    if ~islogical(stop) || ~isscalar(stop)
        error('patworks:doe:ProgressFcn', ...
            'ProgressFcn must return true to stop the search or false to go on.');
    end
    if stop
        error('patworks:doe:SearchStopped', ...
            'The calculation was stopped before it was finished; there is no result.');
    end
end
