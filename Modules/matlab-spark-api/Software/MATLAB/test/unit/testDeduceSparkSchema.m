classdef testDeduceSparkSchema < matlab.unittest.TestCase
    %testDeduceSparkSchema - Test schema deduction without a Spark session

    % Copyright 2026 The MathWorks, Inc.

    properties (TestParameter)
        primitive = struct( ...
            'double', struct('value', [1; 2], 'ddl', "DOUBLE"), ...
            'single', struct('value', single([1; 2]), 'ddl', "FLOAT"), ...
            'int8', struct('value', int8([1; 2]), 'ddl', "BYTE"), ...
            'int16', struct('value', int16([1; 2]), 'ddl', "SHORT"), ...
            'int32', struct('value', int32([1; 2]), 'ddl', "INTEGER"), ...
            'int64', struct('value', int64([1; 2]), 'ddl', "BIGINT"), ...
            'uint8', struct('value', uint8([1; 2]), 'ddl', "BINARY"), ...
            'logical', struct('value', [true; false], 'ddl', "BOOLEAN"), ...
            'string', struct('value', ["one"; "two"], 'ddl', "STRING"), ...
            'datetime', struct('value', datetime(2026, 1, [1; 2]), 'ddl', "TIMESTAMP"), ...
            'duration', struct('value', seconds([1; 2]), 'ddl', "INTERVAL DAY TO SECOND"))

        arrayPrimitive = struct( ...
            'single', struct('value', single([1; 2]), 'ddl', "FLOAT"), ...
            'int8', struct('value', int8([1; 2]), 'ddl', "BYTE"), ...
            'int16', struct('value', int16([1; 2]), 'ddl', "SHORT"), ...
            'int32', struct('value', int32([1; 2]), 'ddl', "INTEGER"), ...
            'logical', struct('value', [true; false], 'ddl', "BOOLEAN"), ...
            'datetime', struct('value', datetime(2026, 1, [1; 2]), 'ddl', "TIMESTAMP"), ...
            'duration', struct('value', seconds([1; 2]), 'ddl', "INTERVAL DAY TO SECOND"))

        mapTypes = struct( ...
            'stringToInteger', struct('keys', ["one"; "two"], ...
                'values', int64([1; 2]), 'ddl', "MAP<STRING,BIGINT>"), ...
            'integerToString', struct('keys', int32([1; 2]), ...
                'values', ["one"; "two"], 'ddl', "MAP<INTEGER,STRING>"), ...
            'doubleToSingle', struct('keys', [1; 2], ...
                'values', single([3; 4]), 'ddl', "MAP<DOUBLE,FLOAT>"), ...
            'stringToLogical', struct('keys', ["one"; "two"], ...
                'values', [true; false], 'ddl', "MAP<STRING,BOOLEAN>"))
    end

    methods (Test)
        function primitiveColumn(testCase, primitive)
            T = table(primitive.value, VariableNames={'value'});
            actual = matlab.sparkutils.internal.deduceSparkSchema(T);
            testCase.verifyEqual(actual, "`value` " + primitive.ddl);
        end

        function primitiveArrayColumn(testCase, arrayPrimitive)
            value = arrayPrimitive.value;
            values = {value([]); value(1); reshape(value, 1, []); value};
            T = table(values);

            actual = matlab.sparkutils.internal.deduceSparkSchema(T);

            testCase.verifyEqual(actual, "`values` ARRAY<" + arrayPrimitive.ddl + ">");
        end

        function dictionaryColumn(testCase, mapTypes)
            first = dictionary(mapTypes.keys, mapTypes.values);
            second = dictionary(flipud(mapTypes.keys), flipud(mapTypes.values));
            % MATLAB requires table variables containing dictionaries to be cells.
            lookup = {first; second};
            T = table(lookup);

            actual = matlab.sparkutils.internal.deduceSparkSchema(T);

            testCase.verifyEqual(actual, "`lookup` " + mapTypes.ddl);
        end

        function dictionaryWithNumericArrays(testCase)
            value = dictionary(["single", "multiple"], {int64(1), int64([2, 3])});
            lookup = {value};
            T = table(lookup);

            actual = matlab.sparkutils.internal.deduceSparkSchema(T);

            testCase.verifyEqual(actual, "`lookup` MAP<STRING,ARRAY<BIGINT>>");
        end

        function dictionaryWithStringArrays(testCase)
            keys = ["empty", "single", "row", "column"];
            values = {strings(0, 1), "one", ["two", "three"], ["four"; "five"]};
            lookup = {dictionary(keys, values)};
            T = table(lookup);

            actual = matlab.sparkutils.internal.deduceSparkSchema(T);

            testCase.verifyEqual(actual, "`lookup` MAP<STRING,ARRAY<STRING>>");
        end

        function dictionaryArrayValuesInLaterRow(testCase)
            first = dictionary("one", int64(1));
            later = dictionary("many", {int64([2, 3])});
            T = table({first; later}, VariableNames={'lookup'});

            actual = matlab.sparkutils.internal.deduceSparkSchema(T);
            [preparedSchema, prepared] = matlab.sparkutils.internal.deduceSparkSchema(T);
            reversed = matlab.sparkutils.internal.deduceSparkSchema(flipud(T));

            testCase.verifyEqual(actual, "`lookup` MAP<STRING,ARRAY<BIGINT>>");
            testCase.verifyEqual(preparedSchema, actual);
            testCase.verifyEqual(reversed, actual);
            testCase.verifyEqual(values(prepared.lookup{1}), {{int64(1)}});
            testCase.verifyEqual(values(prepared.lookup{2}), {{int64(2), int64(3)}});
            testCase.verifyEqual(T.lookup, {first; later});
        end

        function variableLengthStrings(testCase)
            labels = {strings(0, 1); "one"; ["two", "three"]; ["four"; "five"]};
            T = table(int64((1:4)'), labels, VariableNames={'id','labels'});
            actual = matlab.sparkutils.internal.deduceSparkSchema(T);
            testCase.verifyEqual(actual, "`id` BIGINT, `labels` ARRAY<STRING>");
        end

        function singletonAndEmptyArrays(testCase)
            ids = {int64.empty(0, 1); int64(42)};
            actual = matlab.sparkutils.internal.deduceSparkSchema(table(ids));
            testCase.verifyEqual(actual, "`ids` ARRAY<BIGINT>");
        end

        function allSingletonArrays(testCase)
            labels = {"one"; "two"};
            actual = matlab.sparkutils.internal.deduceSparkSchema(table(labels));
            testCase.verifyEqual(actual, "`labels` ARRAY<STRING>");
        end

        function firstValueDoesNotDetermineType(testCase)
            labels = {[]; "one"; ["two", "three"]};
            actual = matlab.sparkutils.internal.deduceSparkSchema(table(labels));
            reversed = matlab.sparkutils.internal.deduceSparkSchema(table(flipud(labels), VariableNames={'labels'}));
            testCase.verifyEqual(actual, "`labels` ARRAY<STRING>");
            testCase.verifyEqual(reversed, actual);
        end

        function typedEmptyArrays(testCase)
            labels = {strings(0, 1); strings(1, 0)};
            actual = matlab.sparkutils.internal.deduceSparkSchema(table(labels));
            testCase.verifyEqual(actual, "`labels` ARRAY<STRING>");
        end

        function cellstrColumn(testCase)
            names = {'one'; ''; 'two'};
            actual = matlab.sparkutils.internal.deduceSparkSchema(table(names));
            testCase.verifyEqual(actual, "`names` STRING");
        end

        function escapedIdentifiers(testCase)
            T = table(int64(1), "text", VariableNames={'select', 'a`b.c'});
            actual = matlab.sparkutils.internal.deduceSparkSchema(T);
            testCase.verifyEqual(actual, "`select` BIGINT, `a``b.c` STRING");
        end

        function nestedStructs(testCase)
            info = struct('Name', {'one'; 'two'}, 'labels', {"x"; ["y", "z"]});
            actual = matlab.sparkutils.internal.deduceSparkSchema(table(info));
            testCase.verifyEqual(actual, "`info` STRUCT<`Name`: STRING, `labels`: ARRAY<STRING>>");
        end

        function structsWithinStructs(testCase)
            first = struct('metadata', struct('owner', struct('name', "Ada", 'active', true)));
            second = struct('metadata', struct('owner', struct('name', "Grace", 'active', false)));
            T = table([first; second], VariableNames={'info'});

            actual = matlab.sparkutils.internal.deduceSparkSchema(T);

            testCase.verifyEqual(actual, ...
                "`info` STRUCT<`metadata`: STRUCT<`owner`: STRUCT<`name`: STRING, `active`: BOOLEAN>>>");
        end

        function laterStructArrayElementContainsArray(testCase)
            first = struct('metadata', struct('labels', "one"));
            later = struct('metadata', struct('labels', ["two", "three"]));
            items = {first; [first, later]};
            T = table(items);

            actual = matlab.sparkutils.internal.deduceSparkSchema(T);
            reversed = matlab.sparkutils.internal.deduceSparkSchema(flipud(T));

            testCase.verifyEqual(actual, ...
                "`items` ARRAY<STRUCT<`metadata`: STRUCT<`labels`: ARRAY<STRING>>>>");
            testCase.verifyEqual(reversed, actual);
        end

        function structArrayWithinStruct(testCase)
            part = struct('id', int32(1), 'name', "one");
            otherPart = struct('id', int32(2), 'name', "two");
            first = struct('parts', part);
            second = struct('parts', [part, otherPart]);
            T = table([first; second], VariableNames={'info'});

            actual = matlab.sparkutils.internal.deduceSparkSchema(T);

            testCase.verifyEqual(actual, ...
                "`info` STRUCT<`parts`: ARRAY<STRUCT<`id`: INTEGER, `name`: STRING>>>");
        end

        function escapedNestedFieldNames(testCase)
            nested = table(int64(1), VariableNames={'a`b.c'});
            info = table(nested, VariableNames={'outer field'});
            T = table(info);

            actual = matlab.sparkutils.internal.deduceSparkSchema(T);

            testCase.verifyEqual(actual, "`info` STRUCT<`outer field` STRUCT<`a``b.c` BIGINT>>");
        end

        function nestedCellArrays(testCase)
            values = {{{1, 2}, {3}}; {{4}, {5, 6}}};
            actual = matlab.sparkutils.internal.deduceSparkSchema(table(values));
            testCase.verifyEqual(actual, "`values` ARRAY<ARRAY<DOUBLE>>");
        end

        function nestedTable(testCase)
            inner = table(int64([1; 2]), ["a"; "b"], VariableNames={'id','name'});
            actual = matlab.sparkutils.internal.deduceSparkSchema(table(inner));
            testCase.verifyEqual(actual, "`inner` STRUCT<`id` BIGINT, `name` STRING>");
        end

        function structArrayColumn(testCase)
            item = struct('name', "a", 'id', int64(1));
            items = {repmat(item, 0, 1); item; [item, item]};
            actual = matlab.sparkutils.internal.deduceSparkSchema(table(items));
            testCase.verifyEqual(actual, "`items` ARRAY<STRUCT<`name`: STRING, `id`: BIGINT>>");
        end

        function matrixVariable(testCase)
            values = [1 2; 3 4];
            actual = matlab.sparkutils.internal.deduceSparkSchema(table(values));
            testCase.verifyEqual(actual, "`values` ARRAY<DOUBLE>");
        end

        function datetimeFormatDoesNotLoseTime(testCase)
            time = datetime(2026, 1, 1, 12, 30, 0, Format='yyyy-MM-dd');
            actual = matlab.sparkutils.internal.deduceSparkSchema(table(time));
            testCase.verifyEqual(actual, "`time` TIMESTAMP");
        end

        function emptyTypedTable(testCase)
            T = table(int64.empty(0, 1), strings(0, 1), VariableNames={'id','name'});
            actual = matlab.sparkutils.internal.deduceSparkSchema(T);
            testCase.verifyEqual(actual, "`id` BIGINT, `name` STRING");
        end

        function emptyTable(testCase)
            actual = matlab.sparkutils.internal.deduceSparkSchema(table());
            testCase.verifyEqual(actual, "");
        end

        function mixedValuesGiveColumnContext(testCase)
            labels = {"one"; int64(2)};
            testCase.verifyError(@() matlab.sparkutils.internal.deduceSparkSchema(table(labels)), ...
                'sparkapi:deduceSparkSchema:ColumnType');
        end

        function unknownEmptyCellType(testCase)
            values = cell(2, 1);
            testCase.verifyError(@() matlab.sparkutils.internal.deduceSparkSchema(table(values)), ...
                'sparkapi:deduceSparkSchema:ColumnType');
        end

        function inputTableIsUnchanged(testCase)
            labels = {strings(0, 1); "one"; ["two", "three"]};
            T = table(labels);
            [~, prepared] = matlab.sparkutils.internal.deduceSparkSchema(T);
            testCase.verifyEqual(T.labels, labels);
            testCase.verifyEqual(prepared.labels, {cell(1, 0); {"one"}; {"two", "three"}});
        end
    end
end
