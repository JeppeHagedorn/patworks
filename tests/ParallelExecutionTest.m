classdef ParallelExecutionTest < matlab.unittest.TestCase
    %ParallelExecutionTest - Verify explicit row execution options

    properties (TestParameter)
        transformerName = {'AirPLS','ArPLS','AsLS','WhittakerFilter', ...
            'WhittakerFilterSparse', ...
            'MedianFilter','RubberbandBaseline','XAxisInterpolator', ...
            'RNV'}
    end
    methods (Test)
        function emptyJobsMatchesExplicitSerialExecution(testCase, transformerName)
            [X,metadata] = ParallelExecutionTest.spectra();
            emptyJobs = ParallelExecutionTest.makeTransformer(transformerName,[]);
            serial = ParallelExecutionTest.makeTransformer(transformerName,1);

            expected = serial.fitTransform(X,Metadata=metadata);
            actual = emptyJobs.fitTransform(X,Metadata=metadata);

            testCase.verifyEqual(actual,expected,AbsTol=1e-11,RelTol=1e-11);
            testCase.verifyEmpty(emptyJobs.NJobs);
        end

        function acceptsNegativeWorkerCountsWithoutStartingPool(testCase, transformerName)
            transformer = ParallelExecutionTest.makeTransformer(transformerName,-1);

            testCase.verifyEqual(transformer.NJobs,-1);
            testCase.verifyFalse(transformer.IsFitted);
        end

        function rejectsZeroWorkerCount(testCase, transformerName)
            testCase.verifyError(@() ParallelExecutionTest.makeTransformer( ...
                transformerName,0),'patworks:parallel:InvalidNJobs');
        end

        function rejectsInvalidWorkerTypesAndShapes(testCase)
            testCase.verifyError(@() patworks.preprocessing.RNV( ...
                NJobs=1.5),'patworks:parallel:InvalidNJobs');
            testCase.verifyError(@() patworks.preprocessing.RNV( ...
                NJobs=NaN),'patworks:parallel:InvalidNJobs');
            testCase.verifyError(@() patworks.preprocessing.RNV( ...
                NJobs=1+1i),'patworks:parallel:InvalidNJobs');
            testCase.verifyError(@() patworks.preprocessing.RNV( ...
                NJobs=[1 2]),'patworks:parallel:InvalidNJobs');
            testCase.verifyError(@() patworks.preprocessing.RNV( ...
                NJobs="2"),'patworks:parallel:InvalidNJobs');
        end
    end

    methods (Test, TestTags = {'Parallel','PCT'})
        function parallelRowsMatchSerialAndKeepAnExistingPool(testCase, transformerName)
            pool = testCase.requirePool();
            [X,metadata] = ParallelExecutionTest.spectra();
            serial = ParallelExecutionTest.makeTransformer(transformerName,1);
            parallel = ParallelExecutionTest.makeTransformer(transformerName,2);

            expected = serial.fitTransform(X,Metadata=metadata);
            actual = parallel.fitTransform(X,Metadata=metadata);

            testCase.verifyEqual(actual,expected,AbsTol=1e-11,RelTol=1e-11);
            testCase.verifyEqual(gcp('nocreate'),pool);
        end

        function robustZeroSpreadRaisesOneClientWarning(testCase)
            testCase.requirePool();
            transformer = fit(patworks.preprocessing.RNV(NJobs=6),ones(8,20));

            testCase.verifyWarning(@() transformer.transform(ones(8,20)), ...
                'patworks:preprocessing:ZeroRobustSpread');
        end
    end

    methods (Access = private)
        function pool = requirePool(testCase)
            testCase.assumeTrue(exist('gcp','file') == 2 && ...
                license('test','Distrib_Computing_Toolbox'), ...
                'Parallel execution requires Parallel Computing Toolbox.');
            pool = gcp('nocreate');
            if isempty(pool)
                pool = parpool('Threads',patworks.internal.parallelWorkerLimit());
                testCase.addTeardown(@() delete(pool));
            end
        end
    end

    methods (Static, Access = private)
        function transformer = makeTransformer(name, jobs)
            switch name
                case 'AirPLS'
                    transformer = patworks.preprocessing.AirPLS( ...
                        NJobs=jobs,MaxIterations=12,MaxIterationsAfterWarmStart=12);
                case 'ArPLS'
                    transformer = patworks.preprocessing.ArPLS( ...
                        NJobs=jobs,MaxIterations=12,MaxIterationsAfterWarmStart=12);
                case 'AsLS'
                    transformer = patworks.preprocessing.AsLS( ...
                        NJobs=jobs,MaxIterations=12,MaxIterationsAfterWarmStart=12);
                case 'WhittakerFilter'
                    transformer = patworks.preprocessing.WhittakerFilter(NJobs=jobs);
                case 'WhittakerFilterSparse'
                    transformer = patworks.preprocessing.WhittakerFilter( ...
                        NJobs=jobs,Solver='sparse');
                case 'MedianFilter'
                    transformer = patworks.preprocessing.MedianFilter(NJobs=jobs);
                case 'RubberbandBaseline'
                    transformer = patworks.preprocessing.RubberbandBaseline(NJobs=jobs);
                case 'XAxisInterpolator'
                    transformer = patworks.adaptation.XAxisInterpolator( ...
                        NJobs=jobs,CommonXAxis=linspace(0.05,0.95,31),Method='linear');
                case 'RNV'
                    transformer = patworks.preprocessing.RNV(NJobs=jobs);
            end
        end

        function [X,metadata] = spectra()
            coordinate = linspace(0,1,41);
            row = (1:12).';
            X = 2+coordinate.^2+row/100+ ...
                (1+row/50).*exp(-((coordinate-0.4)/0.12).^2)+ ...
                0.03*sin((5+row).*coordinate*2*pi);
            metadata = struct('XAxis',coordinate+row/10000);
        end
    end
end
