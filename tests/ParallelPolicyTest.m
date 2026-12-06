classdef ParallelPolicyTest < matlab.unittest.TestCase
    methods (Test)
        function serialScopeDisablesNestedAutomaticAndForcedRequests(testCase)
            testCase.verifyFalse(patworks.internal.serialExecutionScope());
            cleanup=patworks.internal.serialExecutionScope(1); %#ok<NASGU>
            testCase.verifyTrue(patworks.internal.serialExecutionScope());
            plan=patworks.internal.parallelPlan(4,NJobs=2,WorkEstimate=1e9);
            testCase.verifyEqual(plan.Method,"serial");
            testCase.verifyEqual(plan.Reason,"serial-scope");
            clear cleanup
            testCase.verifyFalse(patworks.internal.serialExecutionScope());
        end
        function serialScopeUnwindsAfterFailure(testCase)
            testCase.verifyError(@failingScope,'patworks:test:ScopedFailure');
            testCase.verifyFalse(patworks.internal.serialExecutionScope());
        end
        function explicitSerialNeverSchedulesParallelWork(testCase)
            plan=patworks.internal.parallelPlan(4,NJobs=1,WorkEstimate=1e9);
            actual=patworks.internal.executeTasks(@(index) index^2,plan);
            testCase.verifyEqual(plan.Method,"serial");
            testCase.verifyEqual(plan.Backend,"for");
            testCase.verifyEqual(cell2mat(actual),[1;4;9;16]);
        end
        function oneTaskDoesNotStartAPool(testCase)
            plan=patworks.internal.parallelPlan(1);
            testCase.verifyEqual(plan.Method,"serial");
            testCase.verifyEqual(plan.Concurrency,1);
        end
        function invalidRequestsRejectRatherThanCoerce(testCase)
            invalid={0,NaN,Inf,1.2,1+1i,[1 2],true,"yes",["auto","auto"]};
            for index=1:numel(invalid)
                testCase.verifyError(@() patworks.internal.parallelPlan( ...
                    3,NJobs=invalid{index}), 'patworks:parallel:InvalidNJobs');
            end
        end
        function integerOptionsPreserveFloatingWorkEstimates(testCase)
            plan=patworks.internal.parallelPlan(uint8(3),NJobs=uint8(1), ...
                WorkEstimate=uint32(3000000));
            testCase.verifyEqual(plan.TaskCount,3);
            testCase.verifyEqual(plan.WorkEstimate,3000000);
            testCase.verifyClass(plan.Concurrency,'double');
        end
        function defaultAutoChecksAvailabilityForSmallJobs(testCase)
            plan=patworks.internal.parallelPlan(3,WorkEstimate=100);
            testCase.verifyTrue(plan.AvailabilityChecked);
            available=exist('gcp','file')==2 && license('test','Distrib_Computing_Toolbox');
            if available
                testCase.verifyEqual(plan.Method,"parallel");
                testCase.verifyEqual(plan.Backend,"parfor");
            else
                testCase.verifyEqual(plan.Method,"serial");
                testCase.verifyEqual(plan.Reason,"parallel-unavailable");
                testCase.verifyError(@() patworks.internal.parallelPlan( ...
                    3,NJobs=2,WorkEstimate=1e8),'patworks:parallel:ParallelUnavailable');
            end
        end
        function workerLimitsDistinguishThreadBudgetAndProcessCapacity(testCase)
            threadBudget = patworks.internal.parallelWorkerLimit();
            testCase.verifyEqual(patworks.internal.parallelWorkerLimit("threads"), threadBudget);
            testCase.verifyGreaterThanOrEqual(threadBudget, 1);
            testCase.verifyLessThanOrEqual(threadBudget, 6);
            processCap = patworks.internal.parallelWorkerLimit("processes");
            testCase.verifyGreaterThanOrEqual(processCap, threadBudget);
        end
        function poolConstantWrapsSerialAndThreadPlansWithoutOverhead(testCase)
            payload = struct('A', magic(4), 'Label', "cal");
            serialPlan = struct('Method', "serial", 'PoolType', "");
            serialHolder = patworks.internal.poolConstant(payload, serialPlan);
            testCase.verifyClass(serialHolder, 'struct');
            testCase.verifyEqual(serialHolder.Value, payload);

            threadPlan = struct('Method', "parallel", 'PoolType', "parallel.ThreadPool");
            threadHolder = patworks.internal.poolConstant(payload, threadPlan);
            testCase.verifyClass(threadHolder, 'struct');
            testCase.verifyEqual(threadHolder.Value, payload);
        end
    end
    methods (Test,TestTags={'PCT','Parallel'})
        function allSchedulersUseFullOpenPoolCapacity(testCase)
            pool = requirePool(testCase);
            taskCount = max(12, pool.NumWorkers);
            expectedAuto = min(taskCount, pool.NumWorkers);
            expectedExplicit = min([taskCount, 20, pool.NumWorkers]);
            automatic = patworks.internal.parallelPlan(taskCount, NJobs="auto", WorkEstimate=1e8);
            explicit = patworks.internal.parallelPlan(taskCount, NJobs=20);
            [candidatePool, concurrency] = patworks.modelSelection.internal.candidatePool(taskCount, -1);
            testCase.verifyEqual(automatic.AutoWorkerLimit, patworks.internal.parallelWorkerLimit("threads"));
            testCase.verifyEqual(automatic.Concurrency, expectedAuto);
            testCase.verifyEqual(explicit.Concurrency, expectedExplicit);
            testCase.verifyEqual(concurrency, min(taskCount, pool.NumWorkers));
            testCase.verifyEqual(candidatePool, pool);
            blocks = patworks.internal.parallelRows(taskCount, 20, @(first,last) [first last]);
            chunk = ceil(taskCount / expectedExplicit);
            first = (1:chunk:taskCount).';
            testCase.verifyEqual(blocks, [first, min(taskCount, first + chunk - 1)], ...
                'Row normalization should scale across the full active pool concurrency.');
        end
        function priorityTaskOrderPreservesOutputPositionsAndInputErrorOrder(testCase)
            requirePool(testCase);
            plan = patworks.internal.parallelPlan(6, NJobs=4);
            priorityOrder = [6, 4, 2, 5, 3, 1];
            values = patworks.internal.executeTasks(@(idx) idx * 10, plan, priorityOrder);
            testCase.verifyEqual(cell2mat(values), (10:10:60).');

            plan3 = patworks.internal.parallelPlan(3, NJobs=2);
            testCase.verifyError(@() patworks.internal.executeTasks( ...
                @orderedFailure, plan3, [2, 3, 1]), 'patworks:test:FirstTask');
        end
        function forcedParforRetainsOrderAndExistingPool(testCase)
            pool=requirePool(testCase);
            plan=patworks.internal.parallelPlan(4,NJobs=2);
            values=patworks.internal.executeTasks(@(index) 10-index,plan);
            testCase.verifyEqual(cell2mat(values),[9;8;7;6]);
            testCase.verifyEqual(plan.Backend,"parfor");
            testCase.verifyEqual(gcp('nocreate'),pool);
        end
        function innerRequestRunsSeriallyOnAWorker(testCase)
            requirePool(testCase);
            outer=patworks.internal.parallelPlan(2,NJobs=2);
            values=patworks.internal.executeTasks(@(~) ...
                patworks.internal.parallelPlan(4,NJobs=2,WorkEstimate=1e9),outer);
            for index=1:numel(values)
                testCase.verifyEqual(values{index}.Method,"serial");
                testCase.verifyEqual(values{index}.Reason,"inside-worker");
            end
        end
        function errorsAreReportedInInputOrder(testCase)
            requirePool(testCase);
            plan=patworks.internal.parallelPlan(3,NJobs=2);
            testCase.verifyError(@() patworks.internal.executeTasks( ...
                @orderedFailure,plan),'patworks:test:FirstTask');
        end
    end
end
function failingScope()
    cleanup=patworks.internal.serialExecutionScope([]); %#ok<NASGU>
    error('patworks:test:ScopedFailure','Expected failure inside serial scope.');
end
function value=orderedFailure(index)
    if index==1
        pause(.05);
        error('patworks:test:FirstTask','First input task fails.');
    elseif index==2
        error('patworks:test:SecondTask','Second input task fails.');
    end
    value=index;
end
function pool=requirePool(testCase)
    testCase.assumeTrue(exist('gcp','file')==2 && ...
        license('test','Distrib_Computing_Toolbox'),'Requires PCT.');
    pool=gcp('nocreate');
    if isempty(pool)
        pool=parpool('Threads',patworks.internal.parallelWorkerLimit());
        testCase.addTeardown(@() delete(pool));
    end
end
