function checkInterrupt(interrupt,done,total)
    %checkInterrupt - Stop a long assessment when its interrupt hook asks
    %   checkInterrupt(INTERRUPT,DONE,TOTAL) does nothing when INTERRUPT is
    %   empty. Otherwise it calls INTERRUPT(DONE,TOTAL) and raises
    %   patworks:validation:Interrupted when that returns true, so the
    %   caller returns no partial result. It reads no random numbers and
    %   changes no value, so a hook that never stops changes nothing.
    %
    %   See also patworks.validation.assessMethodPerformance
    if isempty(interrupt)
        return
    end
    stop = interrupt(done,total);
    if ~(islogical(stop) || isnumeric(stop)) || ~isscalar(stop)
        error('patworks:validation:InterruptFcn', ...
            'InterruptFcn must return true (stop) or false (go on).');
    end
    if stop
        error('patworks:validation:Interrupted', ...
            'The assessment was interrupted (InterruptFcn returned true); no result was made.');
    end
end
