function [schema, preparedTable] = deduceSparkSchema(T)
    %deduceSparkSchema - Deduce a table's Spark DDL schema
    %   SCHEMA = deduceSparkSchema(T) returns a DDL string for table T.
    %   Cell variables hold arrays, except cells of character vectors
    %   (strings) and dictionaries (maps). Empty arrays retain their type.
    %   Heterogeneous values and cells without a known element type require
    %   an explicit schema.
    %
    %   [SCHEMA,T] = deduceSparkSchema(T) also prepares array values for
    %   pandas conversion so that singleton arrays remain arrays.
    %
    %   See also matlab.sparkutils.table2dataset, table

    % Copyright 2026 The MathWorks, Inc.

    arguments (Input)
        T table
    end
    arguments (Output)
        schema (1,1) string
        preparedTable table
    end

    preparedTable = T;
    numCols = width(T);
    if numCols == 0
        schema = "";
        return;
    end
    schemaElems = strings(1, numCols);
    colNames = string(T.Properties.VariableNames);
    for k = 1:numCols
        colName = colNames(k);
        column = T.(colName);
        try
            [ddl, column] = getDDLType(column, class(column), nargout > 1);
        catch exception
            context = MException('sparkapi:deduceSparkSchema:ColumnType', ...
                'Cannot deduce a Spark schema for column "%s": %s', ...
                colName, exception.message);
            context = addCause(context, exception);
            throwAsCaller(context);
        end
        schemaElems(k) = quoteName(colName) + " " + ddl;
        if nargout > 1
            preparedTable.(colName) = column;
        end
    end
    schema = join(schemaElems, ", ");
end

function [ddl, column] = getDDLType(column, colType, prepareValues)
    arguments (Input)
        column % The data of that table column
        colType (1,1) string
        prepareValues (1,1) logical = false
    end

    if ~ismatrix(column)
        error('sparkapi:deduceSparkSchema:Dimensions', ...
            'Arrays with more than two dimensions require an explicit schema.');
    end

    if colType == "table"
        if prepareValues
            [fields, column] = matlab.sparkutils.internal.deduceSparkSchema(column);
            column = table2struct(column);
        else
            fields = matlab.sparkutils.internal.deduceSparkSchema(column);
        end
        ddl = "STRUCT<" + fields + ">";
        return;
    end

    if colType ~= "char" && size(column, 2) ~= 1
        rows = mat2cell(column, ones(size(column, 1), 1), size(column, 2));
        [ddl, column] = getValueType(rows, true, prepareValues);
        return;
    end

    switch colType
        case "char"
            ddl = "STRING";
            if prepareValues
                column = cellstr(column);
            end
        case "cell"
            [ddl, column] = getValueType(column, true, prepareValues);
        case "struct"
            names = string(fieldnames(column));
            fields = strings(1, numel(names));
            for k = 1:numel(names)
                name = names(k);
                [fieldType, values] = getValueType({column.(name)}', false, prepareValues);
                fields(k) = quoteName(name) + ": " + fieldType;
                if prepareValues
                    for r = 1:numel(column)
                        column(r).(name) = values{r};
                    end
                end
            end
            ddl = "STRUCT<" + join(fields, ", ") + ">";
        case "uint8"
            % The schema package treats uint8 vectors as binary data.
            type = compiler.build.spark.schema.BinaryType();
            ddl = upper(type.pythonSchemaType());
            if prepareValues
                column = cellfun(@toBytes, num2cell(column), UniformOutput=false);
            end
        otherwise
            if isnumeric(column) && ~isreal(column)
                error('sparkapi:deduceSparkSchema:Complex', ...
                    'Spark has no complex numeric type. Supply an explicit schema and convert the values.');
            end
            if colType == "datetime"
                % Display format must not discard the time of day.
                colType = "timestamp";
            end
            type = compiler.build.spark.schema.DataType.matlabClassToSchema_col(column, colType);
            ddl = upper(type.pythonSchemaType());
    end
end

function [ddl, values] = getValueType(values, forceArray, prepareValues)
    % Infer from all rows, preserving typed empties and ignoring bare [].
    types = string(cellfun(@class, values, UniformOutput=false));
    unspecified = cellfun(@(v) isa(v, 'double') && isequal(size(v), [0 0]), values);
    knownTypes = unique(types(~unspecified));
    if isempty(knownTypes)
        error('sparkapi:deduceSparkSchema:UnknownType', ...
            'Empty cells have no element type. Use typed empty arrays or supply schema explicitly.');
    end
    if numel(knownTypes) ~= 1
        error('sparkapi:deduceSparkSchema:MixedTypes', ...
            'Values have incompatible MATLAB types (%s). Supply schema explicitly and convert the values.', ...
            join(knownTypes, ', '));
    end
    colType = knownTypes(1);
    knownValues = values(~unspecified);

    if colType == "char"
        if any(cellfun(@(v) ~isrow(v) && ~isempty(v), knownValues))
            error('sparkapi:deduceSparkSchema:CharMatrix', ...
                'Character matrices inside cells require an explicit schema.');
        end
        ddl = "STRING";
        if prepareValues
            values(unspecified) = {''};
        end
        return;
    end

    if any(cellfun(@(v) ~isvector(v) && ~isempty(v), knownValues))
        error('sparkapi:deduceSparkSchema:Dimensions', ...
            'Array values must be vectors. Matrices inside cells require an explicit schema.');
    end

    if colType == "uint8"
        ddl = "BINARY";
        if prepareValues
            values = cellfun(@toBytes, values, UniformOutput=false);
        end
        return;
    end

    if colType == "dictionary"
        [ddl, values] = getDictionaryType(values, prepareValues);
        return;
    end

    lengths = cellfun(@numel, values);
    isArray = forceArray || any(lengths ~= 1);
    parts = cellfun(@(v) v(:), knownValues, UniformOutput=false);
    try
        elements = vertcat(parts{:});
    catch exception
        error('sparkapi:deduceSparkSchema:IncompatibleValues', ...
            'Values cannot share a Spark type: %s', exception.message);
    end

    if colType == "cell"
        [elementType, elements] = getValueType(elements, false, prepareValues);
    else
        [elementType, elements] = getDDLType(elements, colType, prepareValues);
        if prepareValues && ~iscell(elements)
            elements = num2cell(elements);
        end
    end

    ddl = elementType;
    if isArray
        ddl = "ARRAY<" + elementType + ">";
    end
    if prepareValues
        offset = 0;
        for k = 1:numel(values)
            rowElements = reshape(elements(offset + (1:lengths(k))), 1, []);
            if isArray
                values{k} = rowElements;
            else
                values{k} = rowElements{1};
            end
            offset = offset + lengths(k);
        end
    end
end

function [ddl, maps] = getDictionaryType(maps, prepareValues)
    % Collect entries across all rows without indexing dictionaries as arrays.
    keysPerRow = repmat({cell(0, 1)}, numel(maps), 1);
    valuesPerRow = keysPerRow;
    entryCounts = zeros(numel(maps), 1);
    arrayValues = false;
    for k = 1:numel(maps)
        if ~isa(maps{k}, 'dictionary') || numEntries(maps{k}) == 0
            continue;
        end
        mapKeys = keys(maps{k});
        mapValues = values(maps{k});
        entryCounts(k) = numel(mapKeys);
        if iscell(mapKeys)
            keysPerRow{k} = mapKeys(:);
        else
            keysPerRow{k} = num2cell(mapKeys(:));
        end
        if iscell(mapValues)
            valuesPerRow{k} = mapValues(:);
            arrayValues = true;
        else
            valuesPerRow{k} = num2cell(mapValues(:));
        end
    end

    [keyType, mapKeys] = getValueType(vertcat(keysPerRow{:}), false, prepareValues);
    [valueType, mapValues] = getValueType(vertcat(valuesPerRow{:}), arrayValues, prepareValues);
    ddl = "MAP<" + keyType + "," + valueType + ">";

    if prepareValues
        offset = 0;
        for k = 1:numel(maps)
            entries = offset + (1:entryCounts(k));
            % Cell values preserve empty and singleton arrays through pandas.
            maps{k} = dictionary(mapKeys(entries), mapValues(entries));
            offset = offset + entryCounts(k);
        end
    end
end

function name = quoteName(name)
    name = "`" + replace(name, "`", "``") + "`";
end

function bytes = toBytes(value)
    bytes = py.bytes(py.list(num2cell(reshape(value, 1, []))));
end
