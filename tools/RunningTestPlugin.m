classdef RunningTestPlugin < matlab.unittest.plugins.TestRunnerPlugin
    %RunningTestPlugin - Name the test that is running in a file
    %   runner.addPlugin(RunningTestPlugin(FILE)) writes the name and the
    %   start time (UTC) of every test to FILE before it runs, over the one
    %   before. The file then names the test in which MATLAB hung or
    %   crashed, which the text output cannot: it prints a line only when a
    %   row of dots is full. ciValidate deletes the file when all tests ran.
    %
    %   See also ciValidate, matlab.unittest.plugins.TestRunnerPlugin

    properties (SetAccess = immutable)
        File (1,1) string   % Where the name of the running test goes
    end

    methods
        function plugin = RunningTestPlugin(file)
            arguments
                file (1,1) string
            end
            plugin.File = file;
        end
    end

    methods (Access = protected)
        function runTest(plugin, pluginData)
            id = fopen(plugin.File, 'w');
            if id >= 0      % never fail a test for this note
                started = string(datetime('now', TimeZone='UTC', Format='yyyy-MM-dd HH:mm:ss'));
                fprintf(id, '%s\nstarted %s UTC\n', pluginData.Name, started);
                fclose(id);
            end
            patworks.app.internal.tracePoint(['TEST ', char(pluginData.Name)]);
            runTest@matlab.unittest.plugins.TestRunnerPlugin(plugin, pluginData);
        end
    end
end
