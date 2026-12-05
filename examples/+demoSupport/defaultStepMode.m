function mode = defaultStepMode
    %defaultStepMode - Pause interactively and narrate in batch
    %   MODE = defaultStepMode returns true for interactive demos and
    %   "echo" when MATLAB was started with -batch.
    %
    %   The environment variable PATWORKS_DEMO_STEPS overrides the session
    %   default: "echo" narrates without pausing and "off" runs silently.
    %   Use it for unattended runs in interactive sessions such as
    %   MATLAB Online (see reportPATworksTests).
    override = lower(strtrim(string(getenv("PATWORKS_DEMO_STEPS"))));
    if override == "echo"
        mode = "echo";
    elseif override == "off"
        mode = false;
    elseif batchStartupOptionUsed
        mode = "echo";
    else
        mode = true;
    end
end
