classdef testTable2Dataset < matlab.unittest.TestCase
    % TESTSPARKUTILITY Unit tests for the Spark Dataset abstraction

    % Copyright 2020-2026, MathWorks Inc.

    properties
        sparkSession;
        isDatabricks;
        TUniform
        TNonuniform
    end

    methods (TestClassSetup)
        function testSetup(testCase)
            disp('Running: testTable2Dataset');

            testCase.assumeTrue(matlab.sparkutils.internal.hasSparkEnvironment(), ...
                'Ensure Spark Session is available');

            % Create a Spark configuration and shared Spark session

            import matlab.spark.sql.*

            testCase.isDatabricks = isDatabricksEnvironment;

            appName = 'Table2DatasetUnitTests';
            if testCase.isDatabricks
                spark = getDatabricksSession();
            else
                spark = getDefaultSparkSession(appName=appName);
            end
            testCase.sparkSession = spark;

            S = struct('Name', {"A", "B"}, 'C', {1:3,4:6});
            testCase.TUniform = struct2table(S);

            S = struct('Name', {"A", "B"}, 'C', {1:3,4:7});
            testCase.TNonuniform = struct2table(S);


            if testCase.isDatabricks
                inputLocation = '/test/unit-test-data/outages.csv';
            else
                inputLocation = addFileProtocol(which('outages.csv'));
            end

        end
    end

    methods (TestClassTeardown)
        function testTearDown(testCase) %#ok<MANU>

        end
    end

    methods (Test)
        function testDeducedArrayValues(testCase)
            labels = {strings(0, 1); "one"; ["two", "three"]};
            ids = {int64.empty(0, 1); int64(7); int64([8, 9])};
            T = table(int64((1:3)'), labels, ids, VariableNames={'id','labels','ids'});
            ds = matlab.sparkutils.table2dataset(T, testCase.sparkSession, deduceSchema=true);
            rows = cell(ds.toPy.orderBy('id').collect());

            testCase.verifyEqual(string(ds.toPy.schema.simpleString()), ...
                "struct<id:bigint,labels:array<string>,ids:array<bigint>>");
            testCase.verifyEqual(numel(rows), 3);
            testCase.verifyEmpty(cell(py.getattr(rows{1}, 'labels')));
            testCase.verifyEmpty(cell(py.getattr(rows{1}, 'ids')));
            testCase.verifyEqual(string(py.getattr(rows{2}, 'labels')), "one");
            testCase.verifyEqual(int64(py.getattr(rows{2}, 'ids')), int64(7));
            testCase.verifyEqual(string(py.getattr(rows{3}, 'labels')), ["two", "three"]);
            testCase.verifyEqual(int64(py.getattr(rows{3}, 'ids')), int64([8, 9]));
        end

        function testDeducedNestedValues(testCase)
            info = struct('Name', {'one'; 'two'}, 'labels', {"x"; ["y", "z"]});
            T = table(int64([1; 2]), info, VariableNames={'id','info'});
            ds = matlab.sparkutils.table2dataset(T, testCase.sparkSession, deduceSchema=true);
            rows = cell(ds.toPy.orderBy('id').collect());

            testCase.verifyEqual(string(ds.toPy.schema.simpleString()), ...
                "struct<id:bigint,info:struct<Name:string,labels:array<string>>>");
            firstInfo = py.getattr(rows{1}, 'info');
            secondInfo = py.getattr(rows{2}, 'info');
            testCase.verifyEqual(string(py.getattr(firstInfo, 'labels')), "x");
            testCase.verifyEqual(string(py.getattr(secondInfo, 'labels')), ["y", "z"]);
        end

        function testExplicitSchema(testCase)
            T = table(int64([1; 2]), ["one"; "two"], VariableNames={'id','name'});
            ds = matlab.sparkutils.table2dataset(T, testCase.sparkSession, ...
                schema="id BIGINT, name STRING");
            testCase.verifyEqual(int64(ds.count()), int64(2));
            testCase.verifyEqual(string(ds.toPy.schema.simpleString()), ...
                "struct<id:bigint,name:string>");
        end

        function testDeducedMapValues(testCase)
            lookup = {dictionary("empty", {int64.empty(0, 1)}); ...
                dictionary(["one", "many"], {int64(7), int64([8, 9])}); ...
                dictionary("one", int64(10))};
            flags = {dictionary(int32(1), true); dictionary(int32(2), false); ...
                dictionary(int32(3), true)};
            T = table(int64((1:3)'), lookup, flags, VariableNames={'id','lookup','flags'});

            ds = matlab.sparkutils.table2dataset(T, testCase.sparkSession, deduceSchema=true);
            rows = cell(ds.toPy.orderBy('id').collect());

            testCase.verifyEqual(string(ds.toPy.schema.simpleString()), ...
                "struct<id:bigint,lookup:map<string,array<bigint>>,flags:map<int,boolean>>");
            testCase.verifyEqual(numel(rows), 3);
            firstMap = py.getattr(rows{1}, 'lookup');
            secondMap = py.getattr(rows{2}, 'lookup');
            thirdMap = py.getattr(rows{3}, 'lookup');
            secondFlags = py.getattr(rows{2}, 'flags');
            testCase.verifyEmpty(cell(firstMap.get('empty')));
            testCase.verifyEqual(int64(secondMap.get('one')), int64(7));
            testCase.verifyEqual(int64(secondMap.get('many')), int64([8, 9]));
            testCase.verifyEqual(int64(thirdMap.get('one')), int64(10));
            testCase.verifyFalse(logical(secondFlags.get(int32(2))));
        end

        function testDeducedCompoundValues(testCase)
            T = table(int64([1; 2]), [1 2; 3 4], {uint8([0 255]); uint8(65)}, ...
                ['ab'; 'cd'], {{{1, 2}, {3}}; {{4}, {5, 6}}}, ...
                table(int64([1; 2]), VariableNames={'key'}), ...
                VariableNames={'id','matrix','binary','text','arrays','nested'});
            ds = matlab.sparkutils.table2dataset(T, testCase.sparkSession, deduceSchema=true);
            rows = cell(ds.toPy.orderBy('id').collect());

            testCase.verifyEqual(string(ds.toPy.schema.simpleString()), ...
                "struct<id:bigint,matrix:array<double>,binary:binary,text:string," + ...
                "arrays:array<array<double>>,nested:struct<key:bigint>>");
            testCase.verifyEqual(double(py.getattr(rows{1}, 'matrix')), [1 2]);
            testCase.verifyEqual(uint8(py.getattr(rows{1}, 'binary')), uint8([0 255]));
            testCase.verifyEqual(string(py.getattr(rows{2}, 'text')), "cd");
            firstArrays = cell(py.getattr(rows{1}, 'arrays'));
            testCase.verifyEqual(double(firstArrays{1}), [1 2]);
            testCase.verifyEqual(double(firstArrays{2}), 3);
            secondNested = py.getattr(rows{2}, 'nested');
            testCase.verifyEqual(int64(py.getattr(secondNested, 'key')), int64(2));
        end

        function testConvertUniformArray(testCase)
            T = testCase.TUniform;
            spark = testCase.sparkSession;
            DS = matlab.sparkutils.table2dataset(T, spark);
            dsTYPE = 'matlab.pyspark.sql.dataframe.Dataframe';
            testCase.verifyClass(DS, dsTYPE);
            testCase.verifyEqual(int64(DS.count), int64(height(T)));
            % TODO: Test number of columns later, when arrays aren't split
            % up
            
        end

        function testConvertNonuniformArray(testCase)
            % TODO: This array cannot be converted with our Spark. In a notebook, the
            % corresponding code works
            % import pandas as pd
            % data = {
            %     'Name': ['A', 'B'],
            %     'C': [[1.0, 2.0, 3.0], [4.0, 5.0, 6.0, 7.0]]
            % }
            % pdf = pd.DataFrame(data = data)
            % DF = spark.createDataFrame(pdf)
            % DF.show(10, False)
            % T = testCase.TNonuniform;
            % spark = testCase.sparkSession;
            % DS = matlab.sparkutils.table2dataset(T, spark);
            % testCase.verifyClass(DS, 'matlab.spark.sql.Dataset');
            % testCase.verifyEqual(DS.count, height(T));
            % testCase.verifyEqual(length(DS.columns), width(T));
        end
    end
end

